//! `ClientOptions::upgrade_headers` against an in-process WebSocket server that records the headers
//! of each upgrade request: the provider's headers on the first connect and fresh ones on each
//! reconnect, no header without a provider, and a failing provider failing the connect attempt.

mod common;

use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use common::make_backend;
use futures_util::{SinkExt, StreamExt};
use livestore_sync::ConnectError;
use livestore_sync_cf::make_ws_sync;
use livestore_sync_cf::transport::{
    self, ClientOptions, PING_FRAME, SocketErrorKind, SyncError, upgrade_headers,
};
use tokio::net::TcpListener;
use tokio::sync::mpsc;
use tokio::time::timeout;
use tokio_tungstenite::tungstenite::Message;
use tokio_tungstenite::tungstenite::handshake::server::{Request, Response};

const T: Duration = Duration::from_secs(10);

type Headers = Vec<(String, String)>;

#[tokio::test]
async fn sends_the_providers_headers_on_the_first_connect_and_fresh_ones_on_each_reconnect() {
    let server = Server::start().await;
    let calls = Arc::new(AtomicUsize::new(0));
    let c = calls.clone();
    let options = ClientOptions {
        upgrade_headers: Some(upgrade_headers(move || {
            let n = c.fetch_add(1, Ordering::SeqCst) + 1;
            async move { Ok(vec![("authorization".into(), format!("Bearer token-{n}"))]) }
        })),
        ..ClientOptions::default()
    };
    let backend = make_backend(&make_ws_sync(&server.url, options), "headers", None).await;
    let mut connected = backend.is_connected();

    timeout(T, backend.connect()).await.unwrap().unwrap();
    server.drop_connections();
    timeout(T, connected.wait_for(|c| !*c))
        .await
        .unwrap()
        .unwrap();
    timeout(T, backend.connect()).await.unwrap().unwrap();

    let upgrades = server.upgrades();
    let auth: Vec<_> = upgrades
        .iter()
        .map(|h| header(h, "authorization"))
        .collect();
    assert_eq!(auth, [Some("Bearer token-1"), Some("Bearer token-2")]);
    assert_eq!(calls.load(Ordering::SeqCst), 2);
}

#[tokio::test]
async fn adds_no_header_without_a_provider() {
    let server = Server::start().await;
    // What the client sent before the option existed: tungstenite's request for the URL alone.
    let url = format!("{}/?storeId=plain&transport=ws", server.url);
    let (plain, _) = timeout(T, tokio_tungstenite::connect_async(url))
        .await
        .unwrap()
        .unwrap();
    drop(plain);
    let client = timeout(
        T,
        transport::connect_with(&server.url, "plain", None, ClientOptions::default()),
    )
    .await
    .unwrap()
    .unwrap();
    client.close();

    let upgrades: Vec<Headers> = server.upgrades().iter().map(without_key).collect();
    assert_eq!(upgrades.len(), 2);
    assert_eq!(upgrades[1], upgrades[0]);
}

#[tokio::test]
async fn a_failing_provider_fails_the_connect_attempt_as_offline() {
    let server = Server::start().await;
    let options = ClientOptions {
        upgrade_headers: Some(upgrade_headers(|| async {
            Err("token refresh failed".into())
        })),
        ..ClientOptions::default()
    };

    let Err(e) = transport::connect_with(&server.url, "failing", None, options.clone()).await
    else {
        panic!("connected without headers");
    };
    assert_eq!(
        e,
        SyncError::socket(
            SocketErrorKind::Open,
            "upgrade headers: token refresh failed"
        )
    );
    let backend = make_backend(&make_ws_sync(&server.url, options), "failing", None).await;
    let r = timeout(T, backend.connect()).await.unwrap();
    assert!(matches!(r, Err(ConnectError::IsOffline(_))), "{r:?}");
    assert!(server.upgrades().is_empty(), "an upgrade request was sent");
}

#[tokio::test]
async fn an_invalid_header_fails_the_connect_attempt_without_showing_its_value() {
    let server = Server::start().await;
    let options = ClientOptions {
        upgrade_headers: Some(upgrade_headers(|| async {
            Ok(vec![("authorization".into(), "Bearer secret\n".into())])
        })),
        ..ClientOptions::default()
    };

    let Err(SyncError::Socket(e)) =
        transport::connect_with(&server.url, "invalid", None, options).await
    else {
        panic!("not a socket error");
    };
    assert_eq!(e.kind, SocketErrorKind::Open);
    assert!(e.message.contains("authorization"), "{}", e.message);
    assert!(!e.message.contains("secret"), "{}", e.message);
    assert!(server.upgrades().is_empty(), "an upgrade request was sent");
}

// ---------- helpers ----------

fn header<'a>(headers: &'a Headers, name: &str) -> Option<&'a str> {
    headers
        .iter()
        .find(|(n, _)| n == name)
        .map(|(_, v)| v.as_str())
}

/// The headers without `sec-websocket-key`, which is random per request.
fn without_key(headers: &Headers) -> Headers {
    headers
        .iter()
        .filter(|(n, _)| n != "sec-websocket-key")
        .cloned()
        .collect()
}

/// Records each upgrade request's headers, answers pings, and drops connections on demand.
#[derive(Clone)]
struct Server {
    url: String,
    upgrades: Arc<Mutex<Vec<Headers>>>,
    conns: Arc<Mutex<Vec<mpsc::UnboundedSender<String>>>>,
}

impl Server {
    async fn start() -> Server {
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let server = Server {
            url: format!("ws://{}", listener.local_addr().unwrap()),
            upgrades: Arc::default(),
            conns: Arc::default(),
        };
        let s = server.clone();
        tokio::spawn(async move {
            while let Ok((tcp, _)) = listener.accept().await {
                tokio::spawn(s.clone().serve(tcp));
            }
        });
        server
    }

    fn upgrades(&self) -> Vec<Headers> {
        self.upgrades.lock().unwrap().clone()
    }

    /// Closes every open connection from the server side.
    fn drop_connections(&self) {
        for c in self.conns.lock().unwrap().drain(..) {
            let _ = c.send(String::new());
        }
    }

    async fn serve(self, tcp: tokio::net::TcpStream) {
        let upgrades = self.upgrades.clone();
        #[expect(
            clippy::result_large_err,
            reason = "tungstenite's handshake callback returns its error response by value"
        )]
        let record = move |req: &Request, resp: Response| {
            let headers = req
                .headers()
                .iter()
                .map(|(n, v)| (n.as_str().to_owned(), v.to_str().unwrap().to_owned()))
                .collect();
            upgrades.lock().unwrap().push(headers);
            Ok(resp)
        };
        let Ok(ws) = tokio_tungstenite::accept_hdr_async(tcp, record).await else {
            return;
        };
        let (mut sink, mut source) = ws.split();
        let (tx, mut rx) = mpsc::unbounded_channel::<String>();
        self.conns.lock().unwrap().push(tx.clone());
        tokio::spawn(async move {
            while let Some(frame) = rx.recv().await {
                if frame.is_empty() || sink.send(Message::text(frame)).await.is_err() {
                    break;
                }
            }
            let _ = sink.close().await;
        });
        while let Some(Ok(msg)) = source.next().await {
            if matches!(&msg, Message::Text(t) if t.as_str() == PING_FRAME) {
                let _ = tx.send(r#"{"_tag":"Pong"}"#.into());
            }
        }
    }
}

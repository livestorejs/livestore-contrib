//! The WebSocket client opens its store's query on the URL's own path, as the TypeScript
//! client does, so a sync route mounted below the origin is reached.

use std::sync::{Arc, Mutex};

use futures_util::StreamExt;
use livestore_sync_cf::transport::{ClientOptions, connect_with};
use tokio::net::TcpListener;
use tokio_tungstenite::tungstenite::handshake::server::{Request, Response};

#[tokio::test]
async fn a_url_with_a_path_upgrades_on_that_path() {
    let (origin, seen) = serve().await;
    let _client = connect_with(
        &format!("{origin}/sync"),
        "s1",
        None,
        ClientOptions::default(),
    )
    .await
    .expect("the upgrade opens");
    assert_eq!(
        seen.lock().unwrap().as_slice(),
        ["/sync?storeId=s1&transport=ws"]
    );
}

#[tokio::test]
async fn a_bare_origin_upgrades_on_the_root_path() {
    let (origin, seen) = serve().await;
    let _client = connect_with(&origin, "s1", None, ClientOptions::default())
        .await
        .expect("the upgrade opens");
    assert_eq!(
        seen.lock().unwrap().as_slice(),
        ["/?storeId=s1&transport=ws"]
    );
}

/// A WebSocket server on a free port that records the path and query of each upgrade and
/// keeps each socket open until the client goes.
async fn serve() -> (String, Arc<Mutex<Vec<String>>>) {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let origin = format!("ws://{}", listener.local_addr().unwrap());
    let seen = Arc::new(Mutex::new(Vec::new()));
    let record = Arc::clone(&seen);
    tokio::spawn(async move {
        while let Ok((tcp, _)) = listener.accept().await {
            let record = Arc::clone(&record);
            tokio::spawn(async move {
                #[expect(
                    clippy::result_large_err,
                    reason = "tungstenite's handshake callback returns its error response by value"
                )]
                let callback = |request: &Request, response: Response| {
                    let target = request.uri().path_and_query().map(ToString::to_string);
                    record.lock().unwrap().push(target.unwrap_or_default());
                    Ok(response)
                };
                if let Ok(mut ws) = tokio_tungstenite::accept_hdr_async(tcp, callback).await {
                    while ws.next().await.is_some() {}
                }
            });
        }
    });
    (origin, seen)
}

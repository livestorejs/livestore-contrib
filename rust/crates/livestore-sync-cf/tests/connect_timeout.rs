//! `ClientOptions::connect_timeout` bounds the socket's open: a server that takes the
//! connection and never answers the upgrade fails the connect as a socket that cannot open.

use std::time::Duration;

use livestore_sync_cf::transport::{ClientOptions, SocketErrorKind, SyncError, connect_with};
use tokio::net::TcpListener;

#[tokio::test(start_paused = true)]
async fn a_server_that_never_answers_fails_the_connect_at_the_limit() {
    let origin = silent_server().await;
    let options = ClientOptions {
        connect_timeout: Some(Duration::from_secs(30)),
        ..ClientOptions::default()
    };
    let Err(SyncError::Socket(error)) = connect_with(&origin, "s1", None, options).await else {
        panic!("the connect did not fail as a socket that cannot open");
    };
    assert_eq!(error.kind, SocketErrorKind::Open);
    assert!(
        error.message.contains("did not open within 30s"),
        "{}",
        error.message
    );
}

#[tokio::test(start_paused = true)]
async fn with_no_limit_the_connect_waits() {
    let origin = silent_server().await;
    let connect = connect_with(&origin, "s1", None, ClientOptions::default());
    assert!(
        tokio::time::timeout(Duration::from_secs(3600), connect)
            .await
            .is_err(),
        "the connect ended without a limit"
    );
}

// On real time: a paused clock moves on while the real handshake waits on its socket.
#[tokio::test]
async fn a_server_that_answers_opens_within_the_limit() {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let origin = format!("ws://{}", listener.local_addr().unwrap());
    tokio::spawn(async move {
        while let Ok((tcp, _)) = listener.accept().await {
            tokio::spawn(async move {
                if let Ok(ws) = tokio_tungstenite::accept_async(tcp).await {
                    std::future::pending::<()>().await;
                    drop(ws);
                }
            });
        }
    });
    let options = ClientOptions {
        connect_timeout: Some(Duration::from_secs(30)),
        ..ClientOptions::default()
    };
    connect_with(&origin, "s1", None, options)
        .await
        .expect("the socket opens");
}

/// A server on a free port that takes each TCP connection, holds it, and never answers.
async fn silent_server() -> String {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let origin = format!("ws://{}", listener.local_addr().unwrap());
    tokio::spawn(async move {
        let mut held = Vec::new();
        while let Ok((tcp, _)) = listener.accept().await {
            held.push(tcp);
        }
    });
    origin
}

use std::collections::HashMap;
use std::sync::Arc;
use std::time::Duration;

use anyhow::Result;
use futures_util::{SinkExt, StreamExt};
use tokio::sync::mpsc;
use tokio_tungstenite::connect_async;
use tokio_tungstenite::tungstenite::Message;
use tracing::{debug, info, warn};

use crate::protocol::WireMessage;

/// Routes outbound signaling replies over whichever transport (LAN or Worker)
/// a peer last arrived on, so LAN works with zero internet while Worker handles
/// remote cellular connections — using the exact same host identity!
pub struct SignalingRouter {
    senders: Vec<mpsc::UnboundedSender<WireMessage>>,
    peer_routes: std::sync::Mutex<HashMap<String, usize>>,
}

impl SignalingRouter {
    pub fn send(&self, msg: WireMessage) -> Result<()> {
        let idx = match &msg {
            WireMessage::Relay { to, .. } => self
                .peer_routes
                .lock()
                .unwrap()
                .get(to)
                .copied()
                .unwrap_or(0),
            _ => 0,
        };
        if let Some(tx) = self.senders.get(idx) {
            tx.send(msg)
                .map_err(|_| anyhow::anyhow!("signaling channel {idx} closed"))
        } else {
            Err(anyhow::anyhow!("no signaling channels configured"))
        }
    }

    fn record_peer(&self, peer_id: &str, idx: usize) {
        self.peer_routes
            .lock()
            .unwrap()
            .insert(peer_id.to_string(), idx);
    }
}

/// Spawns resilient WebSocket loops for ALL configured signaling URLs simultaneously
/// (e.g. local LAN `ws://127.0.0.1:8787/ws` + internet `wss://...workers.dev/ws`).
pub fn spawn_multi_signaling(
    signaling_urls: Vec<String>,
    host_id: String,
) -> (Arc<SignalingRouter>, mpsc::UnboundedReceiver<(usize, WireMessage)>) {
    let (in_tx, in_rx) = mpsc::unbounded_channel::<(usize, WireMessage)>();
    let mut senders = Vec::new();

    for (idx, url) in signaling_urls.into_iter().enumerate() {
        let (out_tx, mut out_rx) = mpsc::unbounded_channel::<WireMessage>();
        senders.push(out_tx);
        let in_tx = in_tx.clone();
        let host_id = host_id.clone();

        tokio::spawn(async move {
            let mut backoff = Duration::from_secs(1);

            loop {
                let ws_url = build_ws_url(&url, &host_id, "host");
                info!("Connecting to signaling[{idx}]: {ws_url}");

                match connect_async(&ws_url).await {
                    Ok((ws_stream, _)) => {
                        info!("Connected to signaling[{idx}] (room={host_id})");
                        backoff = Duration::from_secs(1);

                        let (mut write, mut read) = ws_stream.split();
                        let mut ping_interval = tokio::time::interval(Duration::from_secs(15));
                        ping_interval.tick().await;

                        loop {
                            tokio::select! {
                                Some(out_msg) = out_rx.recv() => {
                                    match serde_json::to_string(&out_msg) {
                                        Ok(json) => {
                                            if let Err(err) = write.send(Message::Text(json)).await {
                                                warn!("signaling[{idx}] send failed: {err}");
                                                break;
                                            }
                                        }
                                        Err(err) => warn!("failed serializing wire message: {err}"),
                                    }
                                }
                                _ = ping_interval.tick() => {
                                    let ping = WireMessage::Ping {
                                        ts: crate::config::now_unix_ms(),
                                    };
                                    if let Ok(json) = serde_json::to_string(&ping) {
                                        if write.send(Message::Text(json)).await.is_err() {
                                            break;
                                        }
                                    }
                                }
                                incoming = read.next() => {
                                    match incoming {
                                        Some(Ok(Message::Text(text))) => {
                                            match serde_json::from_str::<WireMessage>(&text) {
                                                Ok(msg) => {
                                                    if in_tx.send((idx, msg)).is_err() {
                                                        return;
                                                    }
                                                }
                                                Err(err) => debug!("ignored signaling frame: {err} raw={text}"),
                                            }
                                        }
                                        Some(Ok(Message::Close(_))) | None => {
                                            warn!("signaling[{idx}] closed; reconnecting...");
                                            break;
                                        }
                                        Some(Ok(_)) => {}
                                        Some(Err(err)) => {
                                            warn!("signaling[{idx}] read error: {err}");
                                            break;
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Err(err) => {
                        warn!("signaling[{idx}] connect failed: {err}. Retrying in {:?}...", backoff);
                    }
                }

                tokio::time::sleep(backoff).await;
                backoff = (backoff * 2).min(Duration::from_secs(15));
            }
        });
    }

    let router = Arc::new(SignalingRouter {
        senders,
        peer_routes: std::sync::Mutex::new(HashMap::new()),
    });
    (router, in_rx)
}

impl SignalingRouter {
    pub fn note_incoming(&self, idx: usize, msg: &WireMessage) {
        match msg {
            WireMessage::Relay { from, .. } => self.record_peer(from, idx),
            WireMessage::PeerJoined { peer_id, .. } => self.record_peer(peer_id, idx),
            _ => {}
        }
    }
}

fn build_ws_url(base: &str, host_id: &str, peer_id: &str) -> String {
    let sep = if base.contains('?') { '&' } else { '?' };
    format!("{base}{sep}host_id={host_id}&peer_id={peer_id}")
}

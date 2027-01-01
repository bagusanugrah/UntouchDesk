use serde::{Deserialize, Serialize};

/// Payload encoded inside the QR code displayed by the laptop host.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct QrPairingPayload {
    pub v: u32,
    pub sig: String,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub sig_urls: Vec<String>,
    pub host_id: String,
    pub host_name: String,
    pub host_x25519_pub: String,
    pub host_ed25519_pub: String,
    pub pair_token: String,
    pub exp: u64,
}

/// Wire message to/from the signaling server (WebSocket JSON).
#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(tag = "type", rename_all = "snake_case")]
pub enum WireMessage {
    Register {
        host_id: String,
        peer_id: String,
    },
    Joined {
        #[serde(default)]
        v: u32,
        host_id: String,
        peer_id: String,
        #[serde(default)]
        peers: Vec<String>,
    },
    PeerJoined {
        host_id: String,
        peer_id: String,
    },
    PeerLeft {
        host_id: String,
        peer_id: String,
    },
    PeerOffline {
        host_id: String,
        peer_id: String,
    },
    Replaced {
        #[serde(default)]
        reason: String,
    },
    Ping {
        #[serde(default)]
        ts: u64,
    },
    Pong {
        #[serde(default)]
        ts: u64,
    },
    Relay {
        v: u32,
        host_id: String,
        #[serde(default)]
        from: String,
        to: String,
        eph_pub: String,
        nonce: String,
        ciphertext: String,
        #[serde(skip_serializing_if = "Option::is_none")]
        kind: Option<String>,
    },
    Error {
        message: String,
    },
}

/// E2E-encrypted signaling messages carried inside `WireMessage::Relay`.
#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(tag = "t", rename_all = "snake_case")]
pub enum SignalPayload {
    PairRequest {
        pair_token: String,
        device_id: String,
        device_name: String,
        device_x25519_pub: String,
        device_ed25519_pub: String,
    },
    PairAck {
        ok: bool,
        #[serde(skip_serializing_if = "Option::is_none")]
        error: Option<String>,
        host_id: String,
        host_name: String,
        session_id: String,
        ice_servers: Vec<IceServerDto>,
    },
    AuthHello {
        device_id: String,
        ts: u64,
        client_nonce: String,
        sig: String,
        #[serde(default)]
        fresh: bool,
    },
    AuthOk {
        session_id: String,
        host_name: String,
        ice_servers: Vec<IceServerDto>,
    },
    AuthDenied {
        reason: String,
    },
    RtcOffer {
        session_id: String,
        sdp: String,
        #[serde(default)]
        ice_restart: bool,
    },
    RtcAnswer {
        session_id: String,
        sdp: String,
    },
    IceCandidate {
        session_id: String,
        candidate: String,
        #[serde(skip_serializing_if = "Option::is_none")]
        sdp_mid: Option<String>,
        #[serde(skip_serializing_if = "Option::is_none")]
        sdp_mline_index: Option<u16>,
    },
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct IceServerDto {
    pub urls: Vec<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub username: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub credential: Option<String>,
}

/// Control messages carried over WebRTC DataChannels (`ctrl-fast` & `ctrl-reliable`).
#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(tag = "t", rename_all = "snake_case")]
pub enum ControlMessage {
    MmRel {
        dx: f64,
        dy: f64,
    },
    MmAbs {
        x: f64,
        y: f64,
    },
    Scr {
        dx: f64,
        dy: f64,
    },
    Mb {
        btn: String,
        down: bool,
    },
    Key {
        code: String,
        down: bool,
        #[serde(default)]
        mods: Vec<String>,
    },
    Text {
        s: String,
    },
    View {
        zoom: f64,
        vw: f64,
        vh: f64,
        #[serde(default = "default_dpr")]
        dpr: f64,
    },
    Clip {
        text: String,
    },
    Pwr {
        act: String,
        #[serde(default)]
        val: Option<i32>,
    },
    Ping {
        ts: u64,
    },
    Pong {
        ts: u64,
    },
    HostInfo {
        w: u32,
        h: u32,
        os: String,
        codec: String,
        path: String,
        #[serde(default)]
        zoom_boost: bool,
        #[serde(default)]
        volume: Option<i32>,
        #[serde(default)]
        muted: bool,
    },
}

fn default_dpr() -> f64 {
    1.0
}

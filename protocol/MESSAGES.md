# Spesifikasi Pesan Protokol (v1)

Dokumen ini mendefinisikan kontrak pesan antara `host-rust`, `signaling-server`, dan `client-flutter`.

---

## 1. Payload QR Pairing (Sekali Pakai)

Format string di QR Code (URI ringkas atau JSON base64url):

```json
{
  "v": 1,
  "sig": "wss://signal.example.com/ws",
  "host_id": "b7f9...host_id",
  "host_pub": "<base64url Ed25519/X25519 public key>",
  "pair_token": "<base64url 32-byte one-time token>",
  "exp": 1766380000
}
```

- `pair_token` hanya berlaku **1 kali** dan otomatis hangus setelah `exp` (default 120 detik).
- Setelah pairing sukses, `device_id` dan kunci publik perangkat disimpan sebagai *trusted device*.

---

## 2. Envelope Signaling Server (WebSocket JSON)

Signaling server hanya meneruskan pesan berdasarkan `room` (`host_id`) dan `to`/`from`, tanpa bisa membaca `payload` yang sudah terenkripsi E2E.

```json
{
  "type": "relay",
  "v": 1,
  "host_id": "b7f9...host_id",
  "from": "dev_abc123",
  "to": "host",
  "nonce": "<base64url 12-byte>",
  "ciphertext": "<base64url E2E encrypted JSON>"
}
```

### Isi `plaintext` di dalam `ciphertext`
- `pair_request` `{ pair_token, device_id, device_name, device_pub }`
- `pair_ack` `{ ok, host_name, session_id }`
- `auth_hello` `{ device_id, client_nonce, sig }` *(dipakai saat reconnect / ganti WiFi tanpa QR)*
- `auth_challenge` `{ server_nonce }`
- `auth_ok` `{ session_id, ice_servers[] }`
- `rtc_offer` `{ session_id, sdp, ice_restart: bool }`
- `rtc_answer` `{ session_id, sdp }`
- `ice_candidate` `{ session_id, candidate, sdp_mid, sdp_mline_index }`

---

## 3. WebRTC DataChannel (Kontrol & Sinkronisasi)

Gunakan **2 channel** agar trafik kursor yang sangat cepat tidak saling memblokir dengan pesan penting:

| Channel | Mode | Fungsi |
| :--- | :--- | :--- |
| `ctrl-fast` | `ordered: false, maxRetransmits: 0` | Pergerakan mouse relatif/absolut, scroll halus, ping/heartbeat |
| `ctrl-reliable` | `ordered: true` | Klik, keyboard, shortcut, clipboard, viewport zoom hint, power actions |

### Contoh Pesan `ctrl-fast`
- **Mouse Move Relatif (Trackpad Mode):**
  `{ "t": "mm_rel", "dx": 4.5, "dy": -2.0 }`
- **Mouse Move Absolut (Touch Mode — sudah lewat inverse zoom matrix):**
  `{ "t": "mm_abs", "x": 0.421, "y": 0.683 }` *(ternormalisasi `0.0..=1.0`)*
- **Scroll:**
  `{ "t": "scr", "dx": 0.0, "dy": -3.0 }`
- **Heartbeat:**
  `{ "t": "ping", "ts": 1766380123456 }` / `{ "t": "pong", "ts": 1766380123456 }`

### Contoh Pesan `ctrl-reliable`
- **Mouse Button:**
  `{ "t": "mb", "btn": "left|right|middle", "down": true }`
- **Key Event:**
  `{ "t": "key", "code": "KeyC", "down": true, "mods": ["ctrl"] }`
- **Text Input (ketik teks dari keyboard HP / Unicode):**
  `{ "t": "text", "s": "Halo dunia!" }`
- **Viewport / Zoom Hint (bantu host optimasi ketajaman bitrate saat zoom dalam):**
  `{ "t": "view", "zoom": 2.5, "vw": 1080, "vh": 2400, "dpr": 2.75 }`
- **Clipboard Sync:**
  `{ "t": "clip", "text": "..." }`
- **Power Action:**
  `{ "t": "pwr", "act": "lock|sleep|restart|shutdown|brightness", "val": 0 }`
- **Session Info (Host → Client):**
  `{ "t": "host_info", "w": 1920, "h": 1080, "os": "linux", "codec": "h264", "path": "host|srflx|relay" }`

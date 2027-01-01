# Arsitektur Teknis — UntouchDesk

Dokumen ini menjadi acuan tunggal sebelum kita mulai menulis kode untuk `host-rust`, `signaling-server`, dan `client-flutter`.

---

## 1. Tujuan & Prinsip Desain

1. **Laptop sebagai Host Utama:** Laptop (Linux & Windows) melakukan screen capture, encoding video/audio, menerima input kontrol, mengelola daftar perangkat tepercaya, dan menampilkan QR pairing.
2. **Satset & Anti Ngelag:** Video real-time memakai **WebRTC (UDP)** dengan codec **H.264** hardware-accelerated (fallback `OpenH264`) dan input kontrol melalui **WebRTC DataChannel** (low-latency).
3. **Koneksi Lintas Internet Tanpa Port Forwarding:** Menggunakan **STUN** untuk UDP hole punching P2P dan **TURN** sebagai relay cadangan agar tetap tembus meski berada di balik CGNAT ISP Indonesia atau NAT ketat jaringan seluler.
4. **Roaming Anti-Putus (Seamless Network Switch):** Ketika HP atau laptop tiba-tiba berganti WiFi atau pindah ke 4G/5G, sesi **tidak dibuang dan tidak perlu scan QR ulang** — perangkat otomatis reconnect ke signaling server menggunakan kunci privat permanen dan menjalankan **`ICE Restart`** untuk mencari jalur terbaik baru.
5. **Nyaman di Semua Ukuran Layar Android + Fitur Zoom:** Dilengkapi zoom halus (`1.0x`–`5.0x`), pan, double-tap zoom, cursor-follow mode, pemetaan koordinat sentuh yang presisi, serta UI adaptif untuk HP kecil, layar panjang, foldable, hingga tablet.

---

## 2. Diagram Arsitektur Sistem

```mermaid
flowchart LR
    subgraph Laptop["Laptop Host (Rust: Linux & Windows)"]
        Cap["Screen & Audio Capture\n(PipeWire / DXGI)"]
        Enc["Video/Audio Encoder\n(VAAPI / AMF / NVENC / QSV / OpenH264 + Opus)"]
        Inp["Input Injector\n(RemoteDesktop Portal / uinput / SendInput)"]
        Key["Device Keystore\n(Ed25519 + X25519)"]
        WRH["WebRTC Host Engine\n(Media + DataChannel + ICE)"]
        Cap --> Enc --> WRH
        WRH --> Inp
        Key --- WRH
    end

    subgraph Net["Infrastruktur Jaringan Ringan"]
        Sig["Signaling Server\n(WebSocket — Cloudflare Workers)"]
        STUN["STUN Server\n(Gratis: Cloudflare / Google)"]
        TURN["TURN Relay\n(Fallback NAT Ketat)"]
    end

    subgraph Phone["Android Client (Flutter)"]
        QR["QR Scanner\n(mobile_scanner)"]
        PKey["Android Keystore\n(Persistent Device Key)"]
        WRC["WebRTC Client\n(MediaCodec HW Decode)"]
        Zoom["Responsive Viewport\n(Zoom 1x-5x + Pan + Inverse Matrix)"]
        UI["Adaptive Controls\n(Trackpad / Touch / Shortcut Bar)"]
        QR --> PKey
        PKey --- WRC
        WRC --> Zoom --> UI
    end

    Laptop -. "1. Pairing Token & E2E Envelope" .-> Sig
    Phone -. "1. Pairing Token & E2E Envelope" .-> Sig
    Laptop -. "2. NAT Discovery" .-> STUN
    Phone -. "2. NAT Discovery" .-> STUN
    WRH <== "3. WebRTC UDP: LAN / P2P / TURN (Video + Audio + Input)" ==> WRC
    WRH -. "Fallback" .- TURN -. "Fallback" .- WRC
```

---

## 3. Keamanan & Persistent Pairing (Kode Privat dari QR)

### A. Pairing Pertama Kali (Scan QR)
QR Code yang ditampilkan laptop berisi payload JSON ringkas (atau URL skema khusus `remotepc://pair?...`):
- `v`: versi protokol (`1`)
- `sig`: URL signaling server (`wss://...`)
- `host_id`: ID publik tetap milik laptop
- `host_pub`: kunci publik `X25519` / `Ed25519` laptop
- `pair_token`: token acak 256-bit **sekali pakai** (kadaluarsa 120 detik)

### B. Setelah Pairing Berhasil
1. HP membuat pasangan kunci perangkat (`device_id`, `device_pub`, `device_priv`) dan menyimpannya di **Android Keystore** (`flutter_secure_storage`).
2. HP mengirim `pair_token` + `device_pub` yang dienkripsi ke `host_pub` melalui signaling server.
3. Laptop memverifikasi `pair_token` (lalu langsung menghanguskannya agar QR bekas tidak bisa dipakai ulang) dan menyimpan `device_id` + `device_pub` di daftar **Trusted Devices** (bisa di-*revoke* kapan saja).
4. Kedua perangkat sekarang memiliki **shared secret permanen** hasil ECDH (`X25519`) + tanda tangan identitas (`Ed25519`).

### C. Keuntungan untuk Roaming & Privasi
- **Reconnect tanpa QR ulang:** Saat IP berubah atau app dibuka lagi, HP cukup membuktikan identitas dengan **challenge-response signature** memakai kunci privatnya.
- **Zero-trust Signaling:** Semua pesan SDP Offer/Answer dan ICE Candidate dienkripsi *end-to-end* (`ChaCha20-Poly1305` / `X25519`), sehingga **signaling server tidak bisa membaca atau memodifikasi sesi**.
- **Anti-MITM WebRTC:** Fingerprint DTLS diverifikasi terhadap pesan yang sudah ditandatangani kunci perangkat.

---

## 4. Roaming Tanpa Putus, `ICE Restart`, & Pemilihan Jalur Terbaik

### A. Alur Saat Ganti WiFi / Pindah ke Data Seluler

```mermaid
sequenceDiagram
    participant P as HP Android
    participant S as Signaling Server
    participant L as Laptop Host

    Note over P,L: Sesi aktif (LAN atau P2P)
    P--xL: HP pindah WiFi A → WiFi B / 4G (IP berubah)
    P->>P: Deteksi network change / ICE disconnected
    P->>P: Tampilkan badge "Menyambung ulang..." (layar tetap di posisi terakhir)
    P->>S: Reconnect WebSocket + auth challenge (kunci privat)
    L->>S: Pastikan WebSocket signaling tetap siaga (auto-backoff)
    P->>L: Kirim E2E Offer dengan iceRestart=true + kandidat IP baru
    L->>P: Balas E2E Answer + kandidat IP terbaru
    Note over P,L: ICE uji semua jalur: LAN -> P2P STUN -> TURN
    P<=>L: Jalur terbaik aktif! Video/Audio/Input lanjut (~1–3 detik)
```

### B. Prioritas Pemilihan Jalur (Otomatis)
WebRTC ICE menguji kandidat secara paralel dan memilih prioritas/latency terbaik:
1. **`host` (LAN Direct)** — jika laptop & HP satu jaringan lokal (~2–5 ms).
2. **`srflx` (P2P Internet via STUN)** — jika beda jaringan & NAT berhasil ditembus.
3. **`relay` (TURN Relay)** — fallback otomatis jika salah satu jaringan memakai Symmetric NAT super ketat.

### C. Mekanisme Stabilitas Tambahan
- **Fast Heartbeat:** Ping lewat DataChannel setiap 1 detik; jika 3 detik tanpa balasan (atau event OS network change terdeteksi di Flutter via `connectivity_plus`), langsung picu `ICE Restart` tanpa menunggu timeout default 30 detik.
- **Background Path Upgrade:** Jika sesi sempat pulih lewat `relay` (TURN) demi kecepatan reconnect, sistem dapat melakukan `ICE Restart` ulang berkala ketika jaringan sudah stabil untuk mencoba naik kembali ke `host` / `srflx`.
- **Adaptive Bitrate:** Menurunkan bitrate & target FPS video saat packet loss / RTT melonjak agar **input mouse & keyboard tetap responsif**, lalu menaikkan kualitas kembali saat sinyal membaik.
- **Last-Frame Freeze (UI):** Saat transisi 1–3 detik, frame video terakhir tetap ditahan (tidak layar hitam) dengan overlay status kecil.

---

## 5. Arsitektur Laptop Host (`host-rust`)

Dipisah menjadi **core lintas platform** dan **adapter spesifik OS** lewat Rust `trait` agar Windows dan Linux berbagi 100% logika pairing, signaling, keamanan, WebRTC session, dan protokol input.

```text
host-rust/
├── Cargo.toml
└── src/
    ├── main.rs               # Entry point, CLI & QR display
    ├── config.rs             # Trusted devices, signaling URL, encoder prefs
    ├── crypto.rs             # Ed25519 / X25519 / ChaCha20-Poly1305 pairing & envelope
    ├── signaling.rs          # WebSocket client + auto-reconnect + backoff
    ├── session.rs            # State machine sesi, heartbeat, ICE restart, adaptive quality
    ├── protocol.rs           # Codec pesan kontrol (DataChannel)
    ├── media/
    │   ├── mod.rs            # Trait MediaBackend (capture, encode, webrtc track)
    │   ├── linux_gst.rs      # Fedora/Linux: PipeWire + VAAPI/OpenH264 + Opus + webrtcbin
    │   └── windows.rs        # Windows (Fase 5): DXGI + AMF/NVENC/QSV + WASAPI
    └── platform/
        ├── mod.rs            # Trait InputInjector & PowerController & ClipboardBridge
        ├── linux_wayland.rs  # xdg-desktop-portal (ScreenCast + RemoteDesktop) / uinput
        ├── linux_x11.rs      # Opsional fallback X11
        └── windows.rs        # SendInput, power actions, clipboard
```

### Catatan Khusus Fedora 45 (GNOME Wayland + AMD Radeon Vega)
- **Capture Layar:** Wajib lewat **`xdg-desktop-portal` ScreenCast + `PipeWire`** (crate `ashpd`). Token *restore* portal disimpan supaya tidak terus-menerus muncul popup izin layar setiap kali host dijalankan.
- **Input Kontrol:** Memakai **`xdg-desktop-portal` RemoteDesktop** (terintegrasi native di GNOME Wayland tanpa butuh `sudo`/udev manual). Alternatif cadangan: `/dev/uinput`.
- **Video Encoding:**
  - Utama (Target HW): **VAAPI H.264** via `/dev/dri/renderD128` (AMD Vega) agar CPU tetap adem di 60 FPS.
  - Fallback siap pakai sekarang: **`openh264enc`** (sudah terpasang di GStreamer 1.28.9 laptop ini) sehingga MVP langsung jalan sebelum driver/plugin VAAPI GStreamer ditambahkan.
- **Audio Capture:** `pulsesrc` / PipeWire monitor sink → `opusenc` → WebRTC audio track.

---

## 6. Desain Fitur Zoom & UI Responsif untuk Semua Device Android (`client-flutter`)

Karena layar HP kecil, fitur **Zoom + Navigasi Presisi** menjadi fitur kelas satu, bukan tempelan.

### A. Spesifikasi Fitur Zoom Halus (`1.0x` – `5.0x`)
Dikelola oleh widget viewport khusus berbasis **`Matrix4` transform** (60 FPS di GPU Android) + **state kamera terkoordinasi**:

| Fitur | Perilaku |
| :--- | :--- |
| **Pinch-to-Zoom** | Cubit 2 jari untuk zoom halus dari `Fit (1.0x)` sampai `5.0x` tepat berpusat pada titik di antara kedua jari (focal point). |
| **Double-Tap Smart Zoom** | Tap 2x di area tertentu → animasi smooth zoom ke `2.5x` tepat di objek/teks tersebut. Tap 2x lagi → kembali ke `Fit`. |
| **Zoom Control Pill** | Tombol cepat compact (bisa di-collapse/minimize biar layar lega): `Fit` · `1x` · `2x` · `3x` · `+` / `−`. |
| **Pan Saat Zoom** | Mode **Touch**: geser 2 jari untuk pan layar (1 jari untuk tap/drag objek). Mode **Trackpad**: 1 jari gerakin kursor; **Cursor-Follow Auto-Pan** otomatis menggeser viewport dengan *soft deadzone* agar kursor tidak pernah keluar layar. |
| **Mini-Map Indicator** | Saat `zoom > 1.2x`, tampil kotak kecil transparan di sudut layar yang menunjukkan posisi area yang sedang dilihat relatif terhadap seluruh layar laptop (tap mini-map untuk lompat cepat). |
| **Mapping Koordinat Presisi** | Semua tap/click/drag pada Mode Touch dikonversi melalui **invers matriks viewport**: `screen_pt` → `viewportMatrix.inverted()` → `video_content_rect` → koordinat ternormalisasi `(x, y)` dalam rentang `[0.0, 1.0]` sehingga klik tombol kecil saat zoom `4x` di pojok layar tetap tepat sasaran. |
| **Ketajaman Saat Zoom** | Host mengirim resolusi native/1080p dengan bitrate adaptif (bukan diperkecil ke resolusi HP), dan saat HP mengirim hint `viewport_zoom > 1.5x`, host menaikkan target bitrate sementara (jika jaringan kuat) agar teks kecil tetap tajam & tidak buram akibat kompresi. |

### B. Strategi Responsif untuk Semua Ukuran Device Android
Semua komponen UI dihitung dinamis dari `LayoutBuilder`, `MediaQuery`, dan `SafeArea` (bukan ukuran piksel tetap):

1. **Aspect Ratio & Scaling:**
   - Default tampilan video: **`contain`** (utuh tanpa terpotong/gepeng) untuk semua rasio layar (`16:9`, `19.5:9`, `20:9`, `21:9`, `4:3`, foldable).
   - Opsi mode **`Fill`** (zoom awal memenuhi layar, lalu tinggal pan) bagi yang ingin tampilan penuh di HP ultrawide.
   - Menghormati **`SafeArea` / notch / punch-hole / gesture bar** di semua orientasi (`portrait` & `landscape`).
2. **Breakpoint Adaptif (Material 3 Window Size Classes):**
   - **Compact (`width < 600dp` — HP Portrait):** Toolbar kontrol bawah ringkas & scrollable horizontal; tombol `Zoom`, `Trackpad/Touch`, `Keyboard`, `Shortcut` tampil 1 baris di atas area ibu jari; tombol menu daya/kualitas masuk ke drawer/sheet ringkas.
   - **Medium (`600dp ≤ width < 840dp` — HP Landscape / Foldable):** Video maksimal full-bleed dengan floating translucent control pill di tepi kiri/kanan (bisa di-drag / auto-hide saat tidak disentuh).
   - **Expanded (`width ≥ 840dp` — Tablet Android):** Layar laptop tampil hampir full-screen; dock kontrol shortcut ramping opsional di sisi samping atau bawah dengan ikon & teks jelas.
3. **Ergonomi Sentuh ("Rebahan Friendly"):**
   - Ukuran minimal area sentuh setiap tombol virtual: **48 × 48 dp**.
   - Auto-hide HUD setelah beberapa detik tidak disentuh + 1 tombol kecil untuk memunculkan kembali.
   - Mendukung **rotasi otomatis** (atau tombol kunci orientasi Landscape/Portrait manual agar tidak berputar sendiri saat miring di kasur!).
   - Mendukung `ResizeObserver` / `viewInsets.bottom` agar saat **keyboard Android terbuka**, viewport otomatis menyesuaikan dan fokus **mengikuti kursor** ke area teks yang sedang diketik (tidak tertutup keyboard).

---

## 7. Signaling Server (`signaling-server`)

- **Peran:** Relay WebSocket super ringan per `host_id` room. **Tidak menyimpan data sensitif dan tidak melewatkan video/audio.**
- **Stack:** **Cloudflare Workers + Durable Objects** (deployment internet gratis & global edge latency rendah) + mode dev lokal untuk pengujian LAN cepat.
- **Keamanan:** Semua payload SDP/ICE/auth sudah terenkripsi E2E oleh Rust & Flutter sebelum dikirim ke signaling server.

---

## 8. Roadmap Pembangunan Bertahap

- **Fase 0 — Setup Environment:**
  - Install Rust toolchain (`rustup`).
  - Install paket `-devel` Fedora (`gstreamer1-devel`, `gstreamer1-plugins-base-devel`, `gstreamer1-plugins-bad-free-devel`, `openssl-devel`, dan driver/plugin VAAPI untuk AMD Vega bila diperlukan).
- **Fase 1 — Signaling Server & Pairing Crypto:**
  - Buat `signaling-server` (dev lokal + siap deploy Cloudflare Workers).
  - Implementasi skema QR pairing + `Ed25519` / `X25519` / E2E envelope di Rust & Flutter.
- **Fase 2 — Host Rust MVP (Linux GNOME Wayland):**
  - Capture layar via `xdg-desktop-portal` + `PipeWire`.
  - Encode H.264 (`openh264enc` dulu untuk verifikasi cepat → naik ke VAAPI hardware encode).
  - Streaming WebRTC + DataChannel kontrol mouse/keyboard via `RemoteDesktop` portal.
- **Fase 3 — Client Flutter MVP + Zoom + Responsif:**
  - Scan QR (`mobile_scanner`) + simpan kunci di `flutter_secure_storage`.
  - Viewer WebRTC dengan **Zoom `1x`–`5x`, double-tap, pan, cursor-follow, mini-map, inverse matrix click mapping**.
  - UI adaptif semua ukuran device Android (`compact` / `medium` / `expanded`) + kunci orientasi + keyboard-safe viewport.
- **Fase 4 — Roaming & Best-Path Production:**
  - Fast heartbeat, auto `ICE Restart`, deteksi ganti jaringan (`connectivity_plus`), background path upgrade, adaptive bitrate, dan konfigurasi TURN fallback.
- **Fase 5 — Fitur Rebahan Lengkap & Host Windows:**
  - Audio Opus 2 arah / laptop→HP, clipboard sync, power actions (Lock, Sleep, Brightness 0%), revoke device, dan implementasi backend Windows (`DXGI` + `AMF/NVENC/QSV` + `SendInput`).

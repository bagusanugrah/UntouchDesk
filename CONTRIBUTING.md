# Contributing to UntouchDesk

Thank you for helping make **UntouchDesk** better! UntouchDesk is free and open-source software licensed under the **GNU General Public License v3.0 (GPL-3.0)** — see [LICENSE](LICENSE) for full terms.

## Help Wanted: Network Path Selection

The main reason UntouchDesk was opened up to the community is to solve **connection path selection** reliably across real-world networks:

- **Same-LAN vs Internet detection:** Android can tell Wi-Fi from cellular, but not reliably whether the phone and PC are on the same LAN.
- **Android Hotspot / Tethering:** When the PC connects to the phone's hotspot and starts in **LAN** mode, hotspot interfaces (`ap0`/`swlan0`) are sometimes hidden from WebRTC `host` candidates or local port `8787` is blocked — causing fallback to `P2P`/`srflx` or the Internet signaling relay on both Windows and Linux.
- **Multi-distro Linux testing:** Wayland GNOME (Fedora/Ubuntu 24.04+) is tested; feedback and fixes for Ubuntu 22.04 / Debian 12 / Linux Mint (glibc compatibility, `xdotool` checks in `AppImage`), XFCE, Cinnamon, KDE Plasma, and Arch-based distros are very welcome.

Relevant files if you want to dive in:

| Area | File(s) |
| :--- | :--- |
| Android signaling, fallback, ICE restart | `client-flutter/lib/services/remote_session.dart` |
| Host WebRTC peer, ICE, RTCP PLI | `host-rust/src/session.rs` |
| Host multi-URL signaling client | `host-rust/src/signaling.rs` |
| Host connection modes, LAN IP discovery, Tailscale | `host-desktop-flutter/lib/services/host_manager.dart` |
| Local & Cloudflare Worker signaling servers | `signaling-server/server.mjs`, `signaling-server/worker.js` |
| Windows DXGI + OpenH264 capture/encoder | `host-rust/src/media/windows_dxgi.rs` |
| Linux capture/input (Wayland/X11) | `host-rust/src/media/`, `host-rust/src/platform/` |

## Repository Structure

```text
UntouchDesk/
├── host-rust/              # PC backend engine (Rust, WebRTC, DXGI/OpenH264 on Windows, PipeWire/X11 on Linux)
├── host-desktop-flutter/   # PC desktop GUI (Flutter for Linux & Windows)
├── client-flutter/         # Android client app (Flutter, 100% free — no ads, no billing)
├── signaling-server/       # Local Node.js WebSocket server + Cloudflare Worker (Durable Objects)
├── packaging/              # Linux (.deb, .rpm, .AppImage) and Windows (Inno Setup) packaging scripts
├── protocol/               # Pairing & signaling protocol notes (MESSAGES.md)
├── tools/applog-reader/    # Diagnostic .applog decryptor/viewer source (private key excluded)
└── ARCHITECTURE.md         # Architecture & crypto overview (in Indonesian)
```

## Prerequisites

- **Rust** (`rustup`, stable toolchain)
- **Flutter** (stable channel, with Linux/Windows desktop and/or Android SDK enabled depending on what you work on)
- **Node.js** (`22+` recommended, for `signaling-server`)
- **Linux desktop build deps** (for `host-desktop-flutter`):
  - Ubuntu/Debian: `clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev`
  - Fedora: `clang cmake ninja-build pkgconf-pkg-config gtk3-devel xz-devel`
- **Windows installer build** (optional): [Inno Setup 6](https://jrsoftware.org/isinfo.php)

## Build & Run

### 1. Signaling Server (`signaling-server/`)

```bash
cd signaling-server
npm install --no-audit --no-fund --omit=dev
node server.mjs
```

To self-host your own Internet signaling relay instead of the default worker URL, deploy `worker.js` to Cloudflare Workers with Wrangler:

```bash
cd signaling-server
npx wrangler deploy
```

Then set your own `wss://<your-worker>.workers.dev/ws` URL inside **UntouchDesk Host** settings (or update `defaultWorkerUrl` in `host-desktop-flutter/lib/services/host_manager.dart`).

### 2. PC Backend Engine (`host-rust/`)

```bash
cd host-rust
cargo test
cargo build --release
```

### 3. PC Desktop GUI (`host-desktop-flutter/`)

Linux:

```bash
cd host-desktop-flutter
flutter pub get
flutter test
flutter build linux --release --dart-define=APP_VERSION="1.0.26"
```

Windows (PowerShell):

```powershell
cd host-desktop-flutter
flutter pub get
flutter test
flutter build windows --release --dart-define=APP_VERSION="1.0.26"
```

### 4. Android Client (`client-flutter/`)

```bash
cd client-flutter
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

### 5. Diagnostic Logs (`.applog`) for Forks

The original developer's private decryption key is intentionally excluded from this repository. If you fork UntouchDesk and want to decrypt `.applog` diagnostic exports with your own key pair:

```bash
cd tools/applog-reader
cargo build --release
./target/release/applog-decrypt keygen
```

This prints a `PRIVATE_KEY_PATH` (saved locally, keep it secret!) and a `PUBLIC_KEY`. Replace `_developerPublicKeyB64` in `host-desktop-flutter/lib/services/applog_crypto.dart` with your own `PUBLIC_KEY`, then decrypt logs via:

```bash
./target/release/applog-decrypt decrypt <file.applog> [private_key_path]
```

### 6. Building PC Installers (Optional)

- **`.deb` & `.AppImage` (Ubuntu 24.04+):** `bash packaging/linux/build-deb.sh <version>` and `bash packaging/linux/build-appimage.sh <version>`
- **`.rpm` (Fedora):** `rpmbuild -bb --define "pkg_version <version>" packaging/linux/untouchdesk.spec` (see `.github/workflows/release.yml` for the exact source staging steps)
- **`.exe` (Windows):** `ISCC.exe "/DMyAppVersion=<version>" packaging\windows\untouchdesk.iss`

## Submitting a Pull Request

1. **Fork** this repository and create a new branch from `main` (e.g. `fix/lan-hotspot-detection`).
2. **Keep changes focused** — one fix or feature per PR makes review much easier.
3. **Run checks** for every component you modify:
   - `host-rust`: `cargo test`
   - `host-desktop-flutter` / `client-flutter`: `flutter analyze && flutter test`
4. **Test on real hardware** when possible, and note your OS, distro/desktop session (Wayland/X11), Windows version, Android version, and network topology (same Wi-Fi, hotspot, cellular, Tailscale) in the PR description.
5. **Never commit secrets or private keys** (`.key`, `.pem`, `.env`, `.jks`, `.keystore`).
6. Open a Pull Request explaining **what** changed, **why**, and **how you tested it**.

By contributing to UntouchDesk, you agree that your contributions will be licensed under the **GNU General Public License v3.0 (GPL-3.0)**.

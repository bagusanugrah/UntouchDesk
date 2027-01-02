<p align="center">
  <img src="assets/untouchdesk-ud-512.png" alt="UntouchDesk Logo" width="128" height="128" />
</p>

<h1 align="center">UntouchDesk</h1>

<p align="center">
  <strong>Control your PC from your Android phone with low latency, one-time QR pairing, and a minimal monochrome UI.</strong>
</p>

<p align="center">
  <strong>English</strong> &nbsp;|&nbsp; <a href="README.id.md">Bahasa Indonesia</a>
</p>

<p align="center">
  <a href="https://github.com/bagusanugrah/UntouchDesk/releases/latest">
    <img src="https://img.shields.io/badge/Download%20for%20PC-v1.0.26-000000?style=for-the-badge&logo=github" alt="Download for PC" />
  </a>
  <img src="https://img.shields.io/badge/Platform-Windows%20%7C%20Linux%20%7C%20Android-1A1A1A?style=for-the-badge" alt="Platform" />
  <img src="https://img.shields.io/badge/Connection-LAN%20%7C%20Internet%20%7C%20Tailscale-1A1A1A?style=for-the-badge" alt="Connection" />
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-GPL--3.0-1A1A1A?style=for-the-badge" alt="License: GPL-3.0" />
  </a>
</p>

<p align="center">
  <sub>New to GitHub? Click <strong>Download for PC</strong> above, scroll to <strong>Assets</strong>, and pick the installer for your PC (<code>.exe</code> for Windows, <code>.deb</code> for Ubuntu/Mint, <code>.rpm</code> for Fedora, or <code>.AppImage</code> for other Linux).</sub>
</p>

<p align="center">
  <a href="https://anugrah-dev.web.id/support" target="_blank" rel="noopener noreferrer">
    <img src="https://anugrah-dev.web.id/f/514e60be" alt="Support UntouchDesk" width="260" />
  </a>
</p>

---

> **UntouchDesk is 100% free and open source under the [GNU GPL-3.0 License](LICENSE)** — no ads and no in-app purchases.
> Full source code for the PC host (`host-rust/`, `host-desktop-flutter/`), Android client (`client-flutter/`), and signaling server (`signaling-server/`) lives in this repository. Prebuilt PC installers remain available under **[Releases](https://github.com/bagusanugrah/UntouchDesk/releases/latest)**.

## Key Features

- **Zero Terminal Hassle**: `UntouchDesk Host` comes with a clean black-and-white desktop interface — just click **Start Server** and scan the QR code from your Android phone.
- **One-Time QR Pairing**: Pair once and your phone and PC stay connected as trusted devices. No need to re-scan when switching networks.
- **Three Connection Modes (LAN WiFi, Internet & Tailscale)**: Prioritizes fast local **LAN WiFi** (works even without internet data) when on the same network, supports **Internet** mode when you are away, and includes an optional **Tailscale** mode for smoother direct connections when regular mobile/internet networks feel slow.
- **Seamless Network Switching**: Switching WiFi or mobile data keeps your connection alive without needing to pair again.
- **Responsive Touch Control, Precision Dot & Zoom Modes**: Touch the PC screen area and the cursor moves right under your finger at every zoom level (`1x`–`5x`). Switch between **Fit** and **Fill** views with a handy zoom **mini-map**, long-press & drag to select text just like on a phone, and safely ignore accidental touches in the black margins. The touch indicator ring can also be toggled on or off in Settings.
- **Live Direct Keyboard, Sticky Shortcuts & `PrtSc`**: Tap the keyboard icon in the dock to type straight into your PC in real time — every letter, Backspace, Enter, and emoji applies instantly. Modifier keys (`Ctrl`, `Alt`, `Shift`, `Win`) stay held until you tap them off for smooth `Alt+Tab` switching and multi-key shortcuts, plus a dedicated **`PrtSc`** button.
- **PC Volume & Power Controls**: Adjust your PC's sound with a live **Volume Slider & Mute** button right in the dock. Open the Power menu to **Dim PC Screen (`0%`)**, **Restore Brightness (`60%`)**, **Lock Screen**, **Sleep**, **Restart**, or **Shut Down** your PC (with confirmation dialogs for Restart and Shut Down).
- **Dedicated Scroll Pad**: Open the translucent **Scroll Pad** in the center of the screen for smooth vertical and horizontal scrolling without accidental clicks or cursor jumps.
- **Auto-Rotation & Adaptive Dock**: Tilting your phone automatically switches between Portrait and full-screen Landscape. The dock stays pinned in Portrait and auto-hides in Landscape (swipe up from the bottom edge to bring it back), featuring a prominent **Enter** button next to `Ctrl`, a **Right-Click** button, and large arrow & backspace icons.
- **Themes & Languages**: Clean monochrome **System**, **Dark**, and **Light** themes with **English (US)** (default) and **Bahasa Indonesia** support on both PC and Android.
- **Video Quality Presets & Automatic GPU Boost**: Choose **Saver**, **Balanced**, **Sharp**, or **Custom** quality presets right inside `UntouchDesk Host` (saved automatically). Automatically prioritizes your PC's GPU (**NVIDIA**, **AMD**, or **Intel**) for smoother performance with safe fallback when unavailable.
- **Smooth Loading Screen**: Shows a clean loading indicator while connecting so you always know when your PC screen is preparing to appear.
- **Auto-Minimize**: The `UntouchDesk Host` window automatically hides once your phone connects.
- **Fast & Lightweight**: Designed for smooth, low-latency everyday control with minimal resource usage.

---

## Download PC Installers (`UntouchDesk Host`)

<p>
  <a href="https://github.com/bagusanugrah/UntouchDesk/releases/latest">
    <img src="https://img.shields.io/badge/Download%20for%20PC-Latest%20Release%20(v1.0.26)-000000?style=for-the-badge&logo=github" alt="Download for PC" />
  </a>
</p>

All official installers are available on the **[Releases page](https://github.com/bagusanugrah/UntouchDesk/releases/latest)** — or click directly for your PC below:

| OS / Distribution | Format | Direct Download (`v1.0.26`) |
| :--- | :--- | :--- |
| **Windows 10 / 11 (64-bit)** | `.exe` | [Download for Windows](https://github.com/bagusanugrah/UntouchDesk/releases/download/v1.0.26/UntouchDesk-Host-1.0.26-Setup-x64.exe) |
| **Fedora, RHEL, Rocky, AlmaLinux, openSUSE** | `.rpm` | [Download `.rpm`](https://github.com/bagusanugrah/UntouchDesk/releases/download/v1.0.26/UntouchDesk-Host-1.0.26-x86_64.rpm) |
| **Ubuntu, Debian, Linux Mint, Pop!_OS** | `.deb` | [Download `.deb`](https://github.com/bagusanugrah/UntouchDesk/releases/download/v1.0.26/UntouchDesk-Host-1.0.26-x86_64.deb) |
| **Arch, Manjaro, EndeavourOS, NixOS, other Linux** | `.AppImage` | [Download `.AppImage`](https://github.com/bagusanugrah/UntouchDesk/releases/download/v1.0.26/UntouchDesk-Host-1.0.26-x86_64.AppImage) |

> **Android App:** Not distributed as an `.apk` in this repository — it will be released via the **Google Play Store**.

---

## Compatible Operating Systems

### PC (`UntouchDesk Host`)
- **Linux (64-bit / x86_64)**
  - Fedora, RHEL, Rocky Linux, AlmaLinux, openSUSE (`.rpm`)
  - Ubuntu 22.04+, Debian 12+, Linux Mint, Pop!_OS (`.deb`)
  - Arch Linux, Manjaro, EndeavourOS, NixOS, and other 64-bit Linux distributions (`.AppImage`)
  - Works on both **Wayland** and **X11** desktop sessions.
- **Windows (64-bit / x64)**
  - Windows 10 (64-bit)
  - Windows 11 (64-bit)

### Mobile (`UntouchDesk`)
- **Android 7.0 (Nougat)** or newer.
- Adapts across Android smartphones and tablets of all screen sizes.

---

## Minimum Requirements

### PC Host
| Component | Minimum | Recommended |
| :--- | :--- | :--- |
| **Architecture** | 64-bit (x86_64) | 64-bit (x86_64) |
| **CPU** | Dual-core 64-bit | Quad-core or higher |
| **RAM** | 4 GB | 8 GB or more |
| **Storage** | 150 MB free space | 500 MB free space |
| **Network** | Local WiFi / LAN or Internet | 5 GHz WiFi / wired LAN for lowest latency |

> Required system components are handled automatically during installation (or on first launch for `.AppImage`).

### Android Phone / Tablet
| Component | Minimum | Recommended |
| :--- | :--- | :--- |
| **OS** | Android 7.0 | Android 10+ |
| **RAM** | 2 GB | 4 GB or more |
| **Storage** | 120 MB free space | 250 MB free space |
| **Camera** | Required for initial QR pairing | Rear camera with autofocus |
| **Network** | WiFi / 4G / 5G | 5 GHz WiFi or stable 4G+/5G |

---

## Installation

### 1. Fedora / RHEL / openSUSE (`.rpm`)
```bash
sudo dnf install ./UntouchDesk-Host-<version>-x86_64.rpm
```
*(On openSUSE: `sudo zypper install ./UntouchDesk-Host-<version>-x86_64.rpm`)*  
All required system components are installed automatically when prompted for permission.

### 2. Ubuntu / Debian / Linux Mint / Pop!_OS (`.deb`)
```bash
sudo apt install ./UntouchDesk-Host-<version>-x86_64.deb
```
Installing with `apt` (or double-clicking via your Software Center) automatically sets up everything needed.

### 3. Other Linux Distros (`.AppImage`)
```bash
chmod +x UntouchDesk-Host-<version>-x86_64.AppImage
./UntouchDesk-Host-<version>-x86_64.AppImage
```
> On first launch, the `.AppImage` automatically checks your PC and offers a one-click setup prompt if any required system component is missing (just enter your system password when asked).  
> If your distro has trouble launching AppImages directly, try adding `--appimage-extract-and-run`.

### 4. Windows 10 / 11 (`.exe`)
1. Download `UntouchDesk-Host-<version>-Setup-x64.exe` from the Releases page.
2. Run the installer and approve the Administrator prompt.
3. Wait for setup to automatically install everything needed.
4. Optionally create a Desktop shortcut, then open **UntouchDesk Host** from the Start Menu.

---

## Quick Start

1. Open **UntouchDesk Host** on your PC.
2. Choose your connection mode: **LAN WiFi** (default — fastest, works without internet when on the same WiFi), **Internet**, or **Tailscale**.
3. Click **Start Server** — on Linux, approve the screen-sharing & remote control permission dialog the first time it appears.
4. A **QR code** appears on the right side of the window.
5. Open **UntouchDesk** on your Android phone and scan the QR code.
6. Once connected, the host window automatically minimizes and your PC screen appears on your phone.

### Using Tailscale Mode (Optional — Recommended if Internet Mode Feels Slow)
If your regular internet or mobile network feels sluggish, **Tailscale** mode offers a fast, private connection similar to LAN even across different networks:
1. Open **UntouchDesk Host** on your PC, select **Tailscale**, and click **Start Server**.
2. The app handles setup automatically:
   - If Tailscale is **not installed yet**, the official download page opens automatically in your browser.
   - If Tailscale is **not logged in yet**, your browser opens automatically to the Tailscale login page — just sign in and **UntouchDesk Host** continues starting on its own.
   - You can also check your live login status (or **Logout**) right inside the app under the **Tailscale** option.
3. On your **Android phone**, install **Tailscale** from Google Play Store, sign in with the **same account**, and switch it **ON**.
4. Scan the QR code (or reconnect if already paired).

### Android Controls & Gestures
- **1-Finger Drag (inside PC screen)**: Moves the cursor directly under your finger at all zoom levels (`1x`–`5x`). Black areas outside the PC screen are safely ignored.
- **Quick Tap**: Left-click.
- **Double-Tap**: Double-click.
- **Hold (~0.4s) & Drag**: Select text (highlights immediately) or drag-and-drop.
- **2-Finger Pinch / Drag**: Zoom in/out (`1x`–`5x`) and pan, or toggle **Fit** / **Fill** from the zoom bar.
- **2-Finger Tap / `Right-Click` Button**: Right-click.
- **Volume Button (Dock)**: Tap the speaker icon to open a live `0–100%` volume slider with one-tap mute/unmute.
- **Scroll Pad (Dock)**: Opens a semi-transparent centered box strictly for smooth vertical & horizontal scrolling (no clicks).
- **Direct Keyboard (Dock)**: Type straight into any active field on your PC in real time (supports Backspace, Enter, emoji, `PrtSc`, and sticky `Ctrl`/`Alt`/`Shift`/`Win` shortcuts — tap a modifier again to release it).
- **Power Menu (Dock)**: Dim PC screen (`0%`), restore brightness (`60%`), **Lock Screen**, **Sleep**, **Restart**, or **Shut Down** your PC.
- **Auto-Rotate & Dock**: Tilt your phone to switch automatically between Portrait and full-screen Landscape. In Landscape, the dock auto-hides after 4 seconds — swipe up from the bottom edge to bring it back.

---

## Security & Privacy

- **End-to-End Protected**: Pairing and remote sessions are encrypted end-to-end between your phone and PC.
- **Protected Pairing QR**: QR codes can only be read by the official **UntouchDesk** Android app — standard QR scanners cannot view your connection details.
- **Camera Safety Guard**: Your PC's camera is never used as a fallback if screen sharing stops after locking or sleeping your PC.
- **Trusted Devices Only**: Only devices that have completed your one-time QR pairing can connect to your PC.
- **Local Pairing Data**: Trusted device settings are stored locally on your own devices.

---

## Troubleshooting

- **Black screen or permission denied on Linux**
  Approve the system *Remote Desktop / Screen Sharing* permission dialog on first launch. Once granted, your choice is remembered automatically.
- **Session stops after Lock Screen or Sleep**
  For security, desktop environments pause screen sharing when your PC is locked or asleep. Restart **UntouchDesk Host** after waking/unlocking to resume. If you want a dark screen while keeping your session active, use **Dim PC Screen (`0%`)** in the Power menu instead.
- **Internet mode cannot connect on certain mobile networks**
  Some mobile carriers restrict certain connections. Try switching to **LAN WiFi** when both devices share the same WiFi, or enable **Private DNS** in your Android Settings (e.g., `1dot1dot1dot1.cloudflare-dns.com`).
- **AppImage does not open**
  Make sure it has execute permission (`chmod +x UntouchDesk-Host-*.AppImage`), or launch it with:
  ```bash
  ./UntouchDesk-Host-<version>-x86_64.AppImage --appimage-extract-and-run
  ```
- **Windows SmartScreen warning**
  Early builds may show a SmartScreen prompt. Click **More info → Run anyway** only if downloaded directly from this repository's official Releases page.

---

## Contributing

UntouchDesk is open source so anyone can inspect, improve, and fix it — **especially network path selection** (reliably keeping **LAN** on the same Wi-Fi and Android hotspot/tethering instead of falling back to `P2P`/Internet).

See **[CONTRIBUTING.md](CONTRIBUTING.md)** for the full guide, project structure, and build steps.

### Quick Start for Contributors

1. **Fork & clone** this repository, then create a feature branch:
   ```bash
   git clone https://github.com/<your-username>/UntouchDesk.git
   cd UntouchDesk
   git checkout -b fix/my-improvement
   ```
2. **Build & test the component you want to work on:**
   - **PC Backend (`host-rust/`):** `cd host-rust && cargo test && cargo build --release`
   - **PC Desktop GUI (`host-desktop-flutter/`):** `cd host-desktop-flutter && flutter pub get && flutter test && flutter build linux --release` *(or `windows`)*
   - **Android App (`client-flutter/`):** `cd client-flutter && flutter pub get && flutter analyze && flutter test && flutter build apk --release`
   - **Signaling Server (`signaling-server/`):** `cd signaling-server && npm install --omit=dev && node server.mjs`
3. **Key files for the path-selection issue:**
   - `client-flutter/lib/services/remote_session.dart` — signaling URL fallback, network switch handling, heartbeat/ICE restart
   - `host-rust/src/signaling.rs` & `host-rust/src/session.rs` — host signaling, WebRTC peer connection, ICE candidates, RTCP PLI
   - `host-desktop-flutter/lib/services/host_manager.dart` — connection modes, local IP discovery, Tailscale detection
   - `signaling-server/server.mjs` & `signaling-server/worker.js` — local and Cloudflare Worker signaling servers
4. **Open a Pull Request** describing what changed, why, and which OS/network setups you tested.

---

## License

Licensed under the **[GNU General Public License v3.0 (GPL-3.0)](LICENSE)**.

---

<p align="center">
  Built by <strong>Bagus Anugrah</strong> &bull;
  <a href="CONTRIBUTING.md">Contributing</a> &bull;
  <a href="LICENSE">GPL-3.0 License</a> &bull;
  <a href="https://github.com/bagusanugrah/UntouchDesk/releases">Releases</a>
</p>

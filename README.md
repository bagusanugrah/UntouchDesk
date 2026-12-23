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
    <img src="https://img.shields.io/badge/Releases-Download%20Installer-000000?style=for-the-badge&logo=github" alt="Download Installer" />
  </a>
  <img src="https://img.shields.io/badge/Platform-Linux%20%7C%20Windows%20%7C%20Android-1A1A1A?style=for-the-badge" alt="Platform" />
  <img src="https://img.shields.io/badge/Engine-Rust%20%2B%20WebRTC-1A1A1A?style=for-the-badge" alt="Engine" />
</p>

---

> This repository is dedicated to **PC installer distribution (`UntouchDesk Host`)** and user documentation.
> The **UntouchDesk** Android app will be published separately on the **Google Play Store**.

## Key Features

- **Zero Terminal Hassle**: `UntouchDesk Host` comes with a clean black-and-white desktop interface — just click **Start Server** and scan the QR code from your Android phone.
- **One-Time QR Pairing**: Once paired, your phone and PC recognize each other via a persistent cryptographic identity (`Ed25519` + `X25519` + `ChaCha20-Poly1305`). No need to re-scan when switching networks.
- **Dual Connection Path (LAN WiFi + Internet)**: Prioritizes local **LAN WiFi** (zero internet data needed) when on the same network, with automatic fallback to **Internet** when on different networks.
- **Seamless Roaming**: Switching WiFi or mobile data automatically refreshes the connection without breaking your pairing session.
- **Responsive Touch Control & 1x–5x Zoom**: Touch the phone screen and the cursor snaps directly under your finger at every zoom level (`1x`–`5x`), with tap for left-click, double-tap for double-click, press-and-hold for drag-and-drop, and two-finger gestures for pinch-zoom, pan, and right-click.
- **Zoom Mini-map**: Makes navigating zoomed-in areas of your PC screen effortless.
- **Auto-Minimize**: The `UntouchDesk Host` window automatically hides once your phone connects.
- **Fast & Lightweight**: Powered by a **Rust** host engine and **WebRTC** (direct peer-to-peer whenever the network allows).

---

## Download PC Installers (`UntouchDesk Host`)

All official installers are available on the **[GitHub Releases](https://github.com/bagusanugrah/UntouchDesk/releases)** page.

| OS / Distribution | Format | File Name |
| :--- | :--- | :--- |
| **Fedora, RHEL, Rocky, AlmaLinux, openSUSE** | `.rpm` | `UntouchDesk-Host-<version>-x86_64.rpm` |
| **Ubuntu, Debian, Linux Mint, Pop!_OS** | `.deb` | `UntouchDesk-Host-<version>-x86_64.deb` |
| **Arch, Manjaro, EndeavourOS, NixOS, other Linux** | `.AppImage` | `UntouchDesk-Host-<version>-x86_64.AppImage` |
| **Windows 10 / 11 (64-bit)** | `.exe` | `UntouchDesk-Host-<version>-Setup-x64.exe` |

> **Android App:** Not distributed as an `.apk` in this repository — it will be released via the **Google Play Store**.

---

## Compatible Operating Systems

### PC (`UntouchDesk Host`)
- **Linux (x86_64 / 64-bit)**
  - Fedora (Workstation / GNOME Wayland & X11)
  - RHEL, Rocky Linux, AlmaLinux, openSUSE (via `.rpm`)
  - Ubuntu 22.04+, Debian 12+, Linux Mint, Pop!_OS (via `.deb`)
  - Arch Linux, Manjaro, EndeavourOS, NixOS, and other glibc-based x86_64 distros (via `.AppImage`)
  - Session support: **Wayland** (via `xdg-desktop-portal` / PipeWire) and **X11**.
- **Windows (x64 / 64-bit)**
  - Windows 10 (64-bit)
  - Windows 11 (64-bit)

### Mobile (`UntouchDesk`)
- **Android 7.0 (Nougat, API 24)** or newer.
- Adapts across Android smartphones and tablets of all screen sizes.

---

## Minimum Requirements

### PC Host
| Component | Minimum | Recommended |
| :--- | :--- | :--- |
| **Architecture** | x86_64 (64-bit) | x86_64 (64-bit) |
| **CPU** | Dual-core 64-bit | Quad-core or higher |
| **RAM** | 4 GB | 8 GB or more |
| **Storage** | 150 MB free space | 500 MB free space |
| **GPU** | Standard display adapter | Hardware encoding support (e.g., VA-API on Linux) |
| **Network** | Local WiFi / LAN or Internet | 5 GHz WiFi / wired LAN for lowest latency |
| **Runtime Dependencies (Linux)** | `gtk3`, `gstreamer1`, `gstreamer1-plugins-base`, `gstreamer1-plugins-good`, `gstreamer1-plugins-bad`, `pipewire-gstreamer`, `nodejs` | Auto-installed by `.deb`/`.rpm` package manager and `.AppImage` launcher |

### Android Phone / Tablet
| Component | Minimum | Recommended |
| :--- | :--- | :--- |
| **OS** | Android 7.0 (API 24) | Android 10+ |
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
Your package manager automatically installs required dependencies after asking for permission/password.

### 2. Ubuntu / Debian / Linux Mint / Pop!_OS (`.deb`)
```bash
sudo apt install ./UntouchDesk-Host-<version>-x86_64.deb
```
`apt install` (or double-clicking via your Software Center) automatically downloads and installs all required runtime dependencies.

### 3. Other Linux Distros (`.AppImage`)
```bash
chmod +x UntouchDesk-Host-<version>-x86_64.AppImage
./UntouchDesk-Host-<version>-x86_64.AppImage
```
> **Automatic dependency setup:** On first launch, the `.AppImage` checks for required runtime components (`gtk3`, `gstreamer1`, `pipewire-gstreamer`, `nodejs`). If anything is missing, a dialog prompts you to install them automatically via `pkexec` (just enter your system password).  
> On some distributions, running AppImages requires **FUSE 2** (`libfuse2` / `fuse2`), or you can run with `--appimage-extract-and-run`.

### 4. Windows 10 / 11 (`.exe`)
1. Download `UntouchDesk-Host-<version>-Setup-x64.exe` from the Releases page.
2. Run the installer and click **Yes** on the Administrator permission prompt (UAC).
3. The installer automatically checks and installs missing dependencies (`VC++ Redistributable x64`, `Node.js LTS`, and `FFmpeg`) via `winget`.
4. Optionally create a Desktop shortcut, then launch **UntouchDesk Host** from the Start Menu.

---

## Quick Start

1. Open **UntouchDesk Host** on your PC.
2. Choose your connection mode: **LAN WiFi** (same local network, zero internet data) or **Internet**.
3. Click **Start Server** — on Linux Wayland, approve the system screen-sharing & remote input prompt on first run.
4. A **QR code** appears on the right side of the window.
5. Open **UntouchDesk** on your Android phone and scan the QR code.
6. Once connected, the host window can auto-minimize and your PC screen streams directly to your phone.

### Android Touch Gestures
- **1-Finger Drag**: Moves the cursor directly beneath your finger (works at all zoom levels `1x`–`5x`).
- **Quick Tap**: Left-click.
- **Double-Tap**: Double-click.
- **Hold (~0.4s) & Drag**: Drag-and-drop.
- **2-Finger Pinch / Drag**: Zoom in/out (`1x`–`5x`) and pan.
- **2-Finger Tap**: Right-click.

---

## Security & Privacy

- **End-to-End Encryption**: Signaling and connection negotiation are protected with public-key cryptography (**Ed25519** identity signatures, **X25519** key exchange, and **ChaCha20-Poly1305** payload encryption).
- **Encrypted WebRTC Media**: Video stream and control channels are protected by standard WebRTC encryption (DTLS/SRTP).
- **Private Signaling Endpoints**: Signaling server addresses are never exposed in the app UI or user logs.
- **Local Trusted Device Store**: Pairing state is stored locally on each device (`~/.config/remote-pc/host_state.json` on Linux and `%APPDATA%\remote-pc\host_state.json` on Windows).

---

## Troubleshooting

- **Black screen or denied permission on Linux Wayland (GNOME)**
  Make sure `xdg-desktop-portal` and `xdg-desktop-portal-gnome` are active. Approve the *Remote Desktop / Screen Sharing* prompt on first launch; permissions are saved automatically via a restore token.
- **Internet mode fails on certain mobile carriers**
  Some cellular carriers intercept TLS certificates on signaling domains. You can:
  - Switch to **LAN WiFi** mode when your phone and PC share the same WiFi network.
  - Or enable **Private DNS** in Android Settings (e.g., `1dot1dot1dot1.cloudflare-dns.com`).
- **AppImage fails to launch**
  Ensure it is executable (`chmod +x UntouchDesk-Host-*.AppImage`). If you hit a FUSE error, install `libfuse2` or run:
  ```bash
  ./UntouchDesk-Host-<version>-x86_64.AppImage --appimage-extract-and-run
  ```
- **Windows SmartScreen warning**
  Early development builds may not yet be code-signed. Click **More info → Run anyway** only when downloaded directly from this repository's official Releases page.

---

<p align="center">
  Built by <strong>Bagus Anugrah</strong> &bull;
  <a href="https://github.com/bagusanugrah/UntouchDesk/releases">Releases</a>
</p>

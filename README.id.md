<p align="center">
  <img src="assets/untouchdesk-ud-512.png" alt="UntouchDesk Logo" width="128" height="128" />
</p>

<h1 align="center">UntouchDesk</h1>

<p align="center">
  <strong>Kendalikan PC dari HP Android dengan latensi rendah, pairing QR sekali saja, dan tema hitam-putih minimalis.</strong>
</p>

<p align="center">
  <a href="README.md">English</a> &nbsp;|&nbsp; <strong>Bahasa Indonesia</strong>
</p>

<p align="center">
  <a href="https://github.com/bagusanugrah/UntouchDesk/releases/latest">
    <img src="https://img.shields.io/badge/Releases-Download%20Installer-000000?style=for-the-badge&logo=github" alt="Download Installer" />
  </a>
  <img src="https://img.shields.io/badge/Platform-Linux%20%7C%20Windows%20%7C%20Android-1A1A1A?style=for-the-badge" alt="Platform" />
  <img src="https://img.shields.io/badge/Engine-Rust%20%2B%20WebRTC-1A1A1A?style=for-the-badge" alt="Engine" />
</p>

---

> Repositori ini khusus untuk **distribusi installer PC (`UntouchDesk Host`)** dan dokumentasi pengguna.
> Aplikasi Android **UntouchDesk** akan dipublikasikan secara terpisah melalui **Google Play Store**.

## Fitur Utama

- **Tanpa Ribet Terminal**: Aplikasi desktop `UntouchDesk Host` hadir dengan antarmuka grafis hitam-putih yang simpel — tinggal klik **Mulai Server**, lalu scan QR dari HP Android.
- **Pairing QR Sekali Saja**: Setelah dipasangkan, HP dan PC saling mengenali melalui identitas kriptografi permanen (`Ed25519` + `X25519` + `ChaCha20-Poly1305`). Tidak perlu scan ulang saat berpindah jaringan.
- **Jalur Ganda Otomatis (LAN WiFi + Internet)**: Prioritas koneksi lokal **LAN WiFi** tanpa kuota/internet bila satu jaringan, dengan perpindahan otomatis ke jalur **Internet** saat berada di luar jaringan yang sama.
- **Roaming Mulus**: Saat PC atau HP berganti WiFi/jaringan seluler, koneksi diperbarui otomatis tanpa memutus sesi pairing.
- **Kontrol Sentuh Responsif & Zoom 1x–5x**: Sentuh layar HP dan kursor langsung bergerak tepat di bawah jari di semua level zoom (`1x`–`5x`), lengkap dengan tap klik kiri, double-tap klik ganda, tahan untuk drag-and-drop, serta gestur dua jari untuk zoom, pan, dan klik kanan.
- **Mini-map Saat Zoom**: Memudahkan navigasi area layar PC saat diperbesar.
- **Auto-Minimize**: Jendela `UntouchDesk Host` otomatis bersembunyi begitu HP berhasil terhubung.
- **Ringan & Cepat**: Mesin host ditulis dalam **Rust** dengan protokol **WebRTC** (peer-to-peer bila jaringan memungkinkan).

---

## Unduh Installer PC (`UntouchDesk Host`)

Semua paket installer resmi tersedia di halaman **[GitHub Releases](https://github.com/bagusanugrah/UntouchDesk/releases)**.

| Sistem Operasi / Distro | Format File | Nama File |
| :--- | :--- | :--- |
| **Fedora, RHEL, Rocky, AlmaLinux, openSUSE** | `.rpm` | `UntouchDesk-Host-<versi>-x86_64.rpm` |
| **Ubuntu, Debian, Linux Mint, Pop!_OS** | `.deb` | `UntouchDesk-Host-<versi>-x86_64.deb` |
| **Arch, Manjaro, EndeavourOS, NixOS, Linux lainnya** | `.AppImage` | `UntouchDesk-Host-<versi>-x86_64.AppImage` |
| **Windows 10 / 11 (64-bit)** | `.exe` | `UntouchDesk-Host-<versi>-Setup-x64.exe` |

> **Aplikasi Android:** Tidak disediakan dalam bentuk `.apk` di repositori ini karena akan dirilis melalui **Google Play Store**.

---

## Sistem Operasi yang Kompatibel

### PC (`UntouchDesk Host`)
- **Linux (x86_64 / 64-bit)**
  - Fedora (Workstation / GNOME Wayland & X11)
  - RHEL, Rocky Linux, AlmaLinux, openSUSE (via `.rpm`)
  - Ubuntu 22.04+, Debian 12+, Linux Mint, Pop!_OS (via `.deb`)
  - Arch Linux, Manjaro, EndeavourOS, NixOS, dan distro berbasis glibc x86_64 lainnya (via `.AppImage`)
  - Dukungan sesi: **Wayland** (melalui `xdg-desktop-portal` / PipeWire) dan **X11**.
- **Windows (x64 / 64-bit)**
  - Windows 10 (64-bit)
  - Windows 11 (64-bit)

### Perangkat Mobile (`UntouchDesk`)
- **Android 7.0 (Nougat, API 24)** atau lebih baru.
- Mendukung berbagai ukuran layar smartphone maupun tablet Android.

---

## Kebutuhan Minimum (Minimum Requirements)

### PC Host
| Komponen | Minimum | Rekomendasi |
| :--- | :--- | :--- |
| **Arsitektur** | x86_64 (64-bit) | x86_64 (64-bit) |
| **CPU** | Dual-core 64-bit | Quad-core atau lebih tinggi |
| **RAM** | 4 GB | 8 GB atau lebih |
| **Penyimpanan** | 150 MB ruang kosong | 500 MB ruang kosong |
| **GPU** | Dukungan grafis standar | Mendukung encoding hardware (mis. VA-API di Linux) |
| **Jaringan** | WiFi / LAN lokal atau Internet | WiFi 5 GHz / LAN untuk latensi terendah |
| **Dependensi Runtime (Linux)** | `gtk3`, `gstreamer1`, `gstreamer1-plugins-base`, `gstreamer1-plugins-good`, `gstreamer1-plugins-bad`, `pipewire-gstreamer`, `nodejs` | Otomatis dipasang oleh package manager `.deb`/`.rpm` dan launcher `.AppImage` |

### HP / Tablet Android
| Komponen | Minimum | Rekomendasi |
| :--- | :--- | :--- |
| **Sistem Operasi** | Android 7.0 (API 24) | Android 10+ |
| **RAM** | 2 GB | 4 GB atau lebih |
| **Penyimpanan** | 120 MB ruang kosong | 250 MB ruang kosong |
| **Kamera** | Diperlukan saat scan QR pertama | Kamera belakang dengan autofokus |
| **Jaringan** | WiFi / 4G / 5G | WiFi 5 GHz atau 4G+/5G stabil |

---

## Cara Instalasi

### 1. Fedora / RHEL / openSUSE (`.rpm`)
```bash
sudo dnf install ./UntouchDesk-Host-<versi>-x86_64.rpm
```
*(Untuk openSUSE: `sudo zypper install ./UntouchDesk-Host-<versi>-x86_64.rpm`)*  
Package manager otomatis memasang dependensi yang diperlukan setelah meminta izin/password.

### 2. Ubuntu / Debian / Linux Mint / Pop!_OS (`.deb`)
```bash
sudo apt install ./UntouchDesk-Host-<versi>-x86_64.deb
```
Perintah `apt install` (atau klik ganda lewat Software Center) akan otomatis mengunduh dan memasang seluruh dependensi runtime yang dibutuhkan.

### 3. Distro Linux Lainnya (`.AppImage`)
```bash
chmod +x UntouchDesk-Host-<versi>-x86_64.AppImage
./UntouchDesk-Host-<versi>-x86_64.AppImage
```
> **Otomatis cek & install dependensi:** Saat dibuka pertama kali, `.AppImage` otomatis memeriksa dependensi runtime (`gtk3`, `gstreamer1`, `pipewire-gstreamer`, `nodejs`). Jika ada yang belum terpasang, akan muncul dialog konfirmasi untuk memasangnya otomatis melalui `pkexec` (cukup masukkan password sistem).  
> Pada beberapa distro, menjalankan AppImage membutuhkan **FUSE 2** (`libfuse2` / `fuse2`), atau jalankan dengan opsi `--appimage-extract-and-run`.

### 4. Windows 10 / 11 (`.exe`)
1. Unduh `UntouchDesk-Host-<versi>-Setup-x64.exe` dari halaman Releases.
2. Jalankan file installer dan klik **Yes** pada popup izin Administrator (UAC).
3. Installer akan otomatis memeriksa dan memasang dependensi yang belum tersedia (`VC++ Redistributable x64`, `Node.js LTS`, dan `FFmpeg`) melalui `winget`.
4. Centang opsi shortcut Desktop jika diinginkan, lalu buka **UntouchDesk Host** dari Start Menu.

---

## Panduan Mulai Cepat

1. Buka **UntouchDesk Host** di PC.
2. Pilih mode jalur koneksi: **LAN WiFi** (satu jaringan lokal, tidak butuh kuota) atau **Internet**.
3. Klik **Mulai Server** — pada Linux Wayland pertama kali, setujui dialog izin berbagi layar & kontrol input yang muncul dari sistem.
4. Kode **QR** akan tampil di sebelah kanan jendela.
5. Buka aplikasi **UntouchDesk** di HP Android, lalu scan kode QR tersebut.
6. Setelah terhubung, jendela host di PC dapat otomatis diminimalkan dan layar PC langsung tampil di HP.

### Ringkasan Gestur di HP Android
- **1 Jari Geser**: Memindahkan kursor langsung di bawah jari (aktif di semua level zoom `1x`–`5x`).
- **Ketuk Cepat (Tap)**: Klik kiri.
- **Ketuk Dua Kali (Double-Tap)**: Klik ganda (double-click).
- **Tahan ~0,4 Detik lalu Geser**: Drag-and-drop.
- **2 Jari Cubit / Geser**: Zoom in/out (`1x`–`5x`) dan pan layar.
- **2 Jari Ketuk**: Klik kanan.

---

## Keamanan & Privasi

- **Enkripsi End-to-End**: Pesan signaling dan negosiasi koneksi diamankan dengan kriptografi kunci publik (**Ed25519** untuk tanda tangan identitas, **X25519** untuk pertukaran kunci, dan **ChaCha20-Poly1305** untuk enkripsi payload).
- **Media Terenkripsi WebRTC**: Aliran video layar dan channel input dilindungi oleh enkripsi standar WebRTC (DTLS/SRTP).
- **Server Signaling Privat**: Alamat endpoint signaling tidak ditampilkan secara terbuka di antarmuka aplikasi maupun log pengguna.
- **Kontrol Perangkat Tepercaya**: Pairing disimpan lokal di masing-masing perangkat (`~/.config/remote-pc/host_state.json` di Linux dan `%APPDATA%\remote-pc\host_state.json` di Windows).

---

## Pemecahan Masalah (Troubleshooting)

- **Layar hitam atau izin ditolak di Linux Wayland (GNOME)**
  Pastikan `xdg-desktop-portal` dan `xdg-desktop-portal-gnome` aktif. Saat pertama kali klik **Mulai Server**, setujui izin *Remote Desktop / Screen Sharing* di dialog sistem. Setelah disetujui, izin akan disimpan otomatis lewat *restore token*.
- **Koneksi jalur Internet gagal di jaringan seluler tertentu**
  Beberapa operator seluler menginterupsi sertifikat TLS pada domain signaling. Solusinya:
  - Gunakan mode **LAN WiFi** jika HP dan PC berada di WiFi yang sama.
  - Atau aktifkan **Private DNS** di Pengaturan Android (misalnya `1dot1dot1dot1.cloudflare-dns.com`).
- **AppImage tidak bisa dibuka**
  Pastikan izin eksekusi sudah diberikan (`chmod +x UntouchDesk-Host-*.AppImage`). Jika muncul error FUSE, pasang `libfuse2` atau jalankan:
  ```bash
  ./UntouchDesk-Host-<versi>-x86_64.AppImage --appimage-extract-and-run
  ```
- **Windows SmartScreen menampilkan peringatan**
  Karena rilis awal mungkin belum ditandatangani dengan sertifikat *code signing* berbayar, klik **More info → Run anyway** hanya jika file diunduh langsung dari halaman Releases resmi repositori ini.

---

<p align="center">
  Dibuat oleh <strong>Bagus Anugrah</strong> &bull;
  <a href="https://github.com/bagusanugrah/UntouchDesk/releases">Releases</a>
</p>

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
    <img src="https://img.shields.io/badge/Download%20for%20PC-v1.0.26-000000?style=for-the-badge&logo=github" alt="Download for PC" />
  </a>
  <img src="https://img.shields.io/badge/Platform-Windows%20%7C%20Linux%20%7C%20Android-1A1A1A?style=for-the-badge" alt="Platform" />
  <img src="https://img.shields.io/badge/Koneksi-LAN%20%7C%20Internet%20%7C%20Tailscale-1A1A1A?style=for-the-badge" alt="Connection" />
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-GPL--3.0-1A1A1A?style=for-the-badge" alt="License: GPL-3.0" />
  </a>
</p>

<p align="center">
  <sub>Baru pertama kali buka GitHub? Klik tombol <strong>Download for PC</strong> di atas, gulir ke bagian <strong>Assets</strong>, lalu pilih installer sesuai PC kamu (<code>.exe</code> untuk Windows, <code>.deb</code> untuk Ubuntu/Mint, <code>.rpm</code> untuk Fedora, atau <code>.AppImage</code> untuk Linux lainnya).</sub>
</p>

<p align="center">
  <a href="https://anugrah-dev.web.id/support" target="_blank" rel="noopener noreferrer">
    <img src="https://anugrah-dev.web.id/f/514e60be" alt="Dukung UntouchDesk" width="260" />
  </a>
</p>

---

> **UntouchDesk 100% gratis dan open-source di bawah lisensi [GNU GPL-3.0](LICENSE)** — tanpa iklan dan tanpa pembelian dalam aplikasi.
> Seluruh source code untuk host PC (`host-rust/`, `host-desktop-flutter/`), aplikasi Android (`client-flutter/`), dan signaling server (`signaling-server/`) tersedia di repositori ini. Installer PC siap pakai tetap tersedia di halaman **[Releases](https://github.com/bagusanugrah/UntouchDesk/releases/latest)**.

## Fitur Utama

- **Tanpa Ribet Terminal**: Aplikasi desktop `UntouchDesk Host` hadir dengan antarmuka grafis hitam-putih yang simpel — tinggal klik **Mulai Server**, lalu scan QR dari HP Android.
- **Pairing QR Sekali Saja**: Cukup scan sekali, dan HP serta PC tetap saling mengenali sebagai perangkat tepercaya tanpa perlu scan ulang saat pindah jaringan.
- **Tiga Mode Koneksi (LAN WiFi, Internet & Tailscale)**: Mengutamakan **LAN WiFi** yang cepat dan bisa dipakai tanpa kuota internet saat satu jaringan, mendukung mode **Internet** saat berada di luar jaringan yang sama, serta menyediakan mode **Tailscale** opsional untuk koneksi jauh yang lebih lancar saat jaringan internet biasa terasa lambat.
- **Pindah Jaringan Mulus**: Saat PC atau HP ganti WiFi atau data seluler, koneksi tetap terjaga tanpa perlu pairing ulang.
- **Kontrol Sentuh Presisi, Indikator Sentuhan & Mode Zoom**: Sentuh area layar PC dan kursor langsung bergerak tepat di bawah jari di semua level zoom (`1x`–`5x`). Pilih tampilan **Pas** atau **Penuh** lengkap dengan **mini-map**, tekan lama & geser untuk menyorot teks seperti di HP, dan sentuhan di area hitam di luar layar otomatis diabaikan. Efek titik sentuhan juga bisa dinyalakan/dimatikan di Pengaturan.
- **Keyboard Langsung, Shortcut Tahan & `PrtSc`**: Tap ikon keyboard di dock untuk langsung mengetik ke PC secara real-time — setiap huruf, Backspace, Enter, dan emoji langsung berefek. Tombol `Ctrl`, `Alt`, `Shift`, dan `Win` tetap tertahan sampai ditap lagi untuk memudahkan `Alt+Tab` dan shortcut kombinasi, ditambah tombol **`PrtSc`**.
- **Kontrol Volume & Power PC**: Atur suara PC lewat **Slider Volume & Mute** langsung dari dock. Buka menu Power untuk **Layar PC Gelap (`0%`)**, **Normalin Brightness (`60%`)**, **Lock Screen**, **Sleep**, **Restart**, atau **Matikan PC** (dengan popup konfirmasi untuk Restart & Matikan PC).
- **Scroll Pad Khusus**: Buka kotak **Scroll Pad** semi-transparan di tengah layar untuk scroll vertikal & horizontal dengan halus tanpa takut kepencet klik.
- **Rotasi Otomatis & Dock Adaptif**: Memiringkan HP otomatis beralih antara Portrait dan Landscape layar penuh. Dock selalu tampil di Portrait dan otomatis sembunyi di Landscape (geser ke atas dari tepi bawah untuk memunculkannya), lengkap dengan tombol **Enter** jelas di kiri `Ctrl`, tombol **Klik Kanan**, serta ikon panah & backspace berukuran besar.
- **Tema & Bahasa**: Tema hitam-putih minimalis (**Sistem**, **Gelap**, **Terang**) serta pilihan bahasa **English (US)** (default) dan **Bahasa Indonesia** di PC maupun Android.
- **Preset Kualitas Gambar & Akselerasi GPU Otomatis**: Pilih preset **Hemat**, **Seimbang**, **Tajam**, atau **Kustom** langsung di `UntouchDesk Host` (tersimpan otomatis). Otomatis memprioritaskan GPU (**NVIDIA**, **AMD**, atau **Intel**) agar lebih ringan dengan fallback aman jika belum tersedia.
- **Indikator Loading Halus**: Menampilkan animasi loading saat menghubungkan supaya jelas ketika layar PC sedang dimuat.
- **Auto-Minimize**: Jendela `UntouchDesk Host` otomatis bersembunyi begitu HP berhasil terhubung.
- **Ringan & Cepat**: Dirancang untuk kendali harian yang responsif dengan penggunaan resource minimal.

---

## Unduh Installer PC (`UntouchDesk Host`)

<p>
  <a href="https://github.com/bagusanugrah/UntouchDesk/releases/latest">
    <img src="https://img.shields.io/badge/Download%20for%20PC-Rilis%20Terbaru%20(v1.0.26)-000000?style=for-the-badge&logo=github" alt="Download for PC" />
  </a>
</p>

Semua paket installer resmi tersedia di halaman **[Releases](https://github.com/bagusanugrah/UntouchDesk/releases/latest)** — atau klik langsung sesuai PC kamu di bawah:

| Sistem Operasi / Distro | Format File | Unduh Langsung (`v1.0.26`) |
| :--- | :--- | :--- |
| **Windows 10 / 11 (64-bit)** | `.exe` | [Download untuk Windows](https://github.com/bagusanugrah/UntouchDesk/releases/download/v1.0.26/UntouchDesk-Host-1.0.26-Setup-x64.exe) |
| **Fedora, RHEL, Rocky, AlmaLinux, openSUSE** | `.rpm` | [Download `.rpm`](https://github.com/bagusanugrah/UntouchDesk/releases/download/v1.0.26/UntouchDesk-Host-1.0.26-x86_64.rpm) |
| **Ubuntu, Debian, Linux Mint, Pop!_OS** | `.deb` | [Download `.deb`](https://github.com/bagusanugrah/UntouchDesk/releases/download/v1.0.26/UntouchDesk-Host-1.0.26-x86_64.deb) |
| **Arch, Manjaro, EndeavourOS, NixOS, Linux lainnya** | `.AppImage` | [Download `.AppImage`](https://github.com/bagusanugrah/UntouchDesk/releases/download/v1.0.26/UntouchDesk-Host-1.0.26-x86_64.AppImage) |

> **Aplikasi Android:** Tidak disediakan dalam bentuk `.apk` di repositori ini karena akan dirilis melalui **Google Play Store**.

---

## Sistem Operasi yang Kompatibel

### PC (`UntouchDesk Host`)
- **Linux (64-bit / x86_64)**
  - Fedora, RHEL, Rocky Linux, AlmaLinux, openSUSE (`.rpm`)
  - Ubuntu 22.04+, Debian 12+, Linux Mint, Pop!_OS (`.deb`)
  - Arch Linux, Manjaro, EndeavourOS, NixOS, dan distro Linux 64-bit lainnya (`.AppImage`)
  - Berjalan di sesi desktop **Wayland** maupun **X11**.
- **Windows (64-bit / x64)**
  - Windows 10 (64-bit)
  - Windows 11 (64-bit)

### Perangkat Mobile (`UntouchDesk`)
- **Android 7.0 (Nougat)** atau lebih baru.
- Menyesuaikan untuk berbagai ukuran layar smartphone maupun tablet Android.

---

## Kebutuhan Minimum (Minimum Requirements)

### PC Host
| Komponen | Minimum | Rekomendasi |
| :--- | :--- | :--- |
| **Arsitektur** | 64-bit (x86_64) | 64-bit (x86_64) |
| **CPU** | Dual-core 64-bit | Quad-core atau lebih tinggi |
| **RAM** | 4 GB | 8 GB atau lebih |
| **Penyimpanan** | 150 MB ruang kosong | 500 MB ruang kosong |
| **Jaringan** | WiFi / LAN lokal atau Internet | WiFi 5 GHz / LAN untuk latensi terendah |

> Semua komponen sistem yang diperlukan akan dipasang otomatis saat instalasi (atau saat pertama kali dijalankan untuk `.AppImage`).

### HP / Tablet Android
| Komponen | Minimum | Rekomendasi |
| :--- | :--- | :--- |
| **Sistem Operasi** | Android 7.0 | Android 10+ |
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
Seluruh komponen sistem yang diperlukan otomatis terpasang setelah Anda menyetujui izin.

### 2. Ubuntu / Debian / Linux Mint / Pop!_OS (`.deb`)
```bash
sudo apt install ./UntouchDesk-Host-<versi>-x86_64.deb
```
Instalasi lewat `apt` (atau klik ganda di Software Center) akan otomatis menyiapkan seluruh kebutuhan aplikasi.

### 3. Distro Linux Lainnya (`.AppImage`)
```bash
chmod +x UntouchDesk-Host-<versi>-x86_64.AppImage
./UntouchDesk-Host-<versi>-x86_64.AppImage
```
> Saat dibuka pertama kali, `.AppImage` otomatis memeriksa PC Anda dan menawarkan instalasi sekali klik jika ada komponen yang kurang (cukup masukkan password sistem saat diminta).  
> Jika distro Anda kesulitan membuka AppImage secara langsung, coba jalankan dengan tambahan opsi `--appimage-extract-and-run`.

### 4. Windows 10 / 11 (`.exe`)
1. Unduh `UntouchDesk-Host-<versi>-Setup-x64.exe` dari halaman Releases.
2. Jalankan installer dan setujui popup izin Administrator.
3. Tunggu proses instalasi selesai menyiapkan semua kebutuhan secara otomatis.
4. Centang opsi shortcut Desktop jika diinginkan, lalu buka **UntouchDesk Host** dari Start Menu.

---

## Panduan Mulai Cepat

1. Buka **UntouchDesk Host** di PC.
2. Pilih mode koneksi: **LAN WiFi** (default — paling ngebut dan bisa tanpa internet saat satu WiFi), **Internet**, atau **Tailscale**.
3. Klik **Mulai Server** — pada Linux, setujui dialog izin berbagi layar & kontrol input saat pertama kali muncul.
4. Kode **QR** akan tampil di sebelah kanan jendela.
5. Buka aplikasi **UntouchDesk** di HP Android, lalu scan kode QR tersebut.
6. Setelah terhubung, jendela host otomatis diminimalkan dan layar PC langsung tampil di HP.

### Cara Menggunakan Mode Tailscale (Opsional — Jika Mode Internet Terasa Lambat)
Kalau koneksi internet biasa atau jaringan seluler terasa kurang lancar, mode **Tailscale** memberikan koneksi privat yang ngebut mirip LAN meski beda jaringan:
1. Buka **UntouchDesk Host** di PC, pilih mode **Tailscale**, lalu klik **Mulai Server**.
2. Aplikasi akan membantu otomatis:
   - Jika Tailscale **belum terpasang**, halaman download resmi otomatis terbuka di browser.
   - Jika Tailscale **belum login**, halaman login Tailscale otomatis terbuka di browser — cukup login, dan **UntouchDesk Host** langsung lanjut menyala otomatis.
   - Status login (dan tombol **Logout**) juga tampil langsung di bawah pilihan **Tailscale**.
3. Di **HP Android**, install **Tailscale** dari Google Play Store, login dengan **akun yang sama**, lalu pastikan statusnya **aktif (ON)**.
4. Scan kode QR (atau langsung hubungkan kembali jika sebelumnya sudah pernah pairing).

### Kontrol & Gestur di HP Android
- **1 Jari Geser (di dalam layar PC)**: Memindahkan kursor tepat di bawah jari di semua level zoom (`1x`–`5x`). Area hitam di luar layar PC diabaikan otomatis.
- **Ketuk Cepat (Tap)**: Klik kiri.
- **Ketuk Dua Kali (Double-Tap)**: Klik ganda (double-click).
- **Tahan ~0,4 Detik lalu Geser**: Sorot teks otomatis (seperti di HP) atau drag-and-drop.
- **2 Jari Cubit / Geser**: Zoom in/out (`1x`–`5x`) dan pan layar, atau pilih mode **Pas** / **Penuh** di bar zoom.
- **2 Jari Ketuk / Tombol `Klik Kanan`**: Klik kanan.
- **Tombol Volume (Dock)**: Tap ikon speaker untuk membuka slider volume `0–100%` beserta tombol bisukan/bunyikan.
- **Scroll Pad (Dock)**: Memunculkan kotak semi-transparan di tengah layar khusus untuk scroll vertikal & horizontal tanpa memicu klik.
- **Keyboard Langsung (Dock)**: Ketik langsung ke kolom aktif di PC secara real-time (mendukung Backspace, Enter, emoji, `PrtSc`, dan shortcut tahan `Ctrl`/`Alt`/`Shift`/`Win` — tap lagi untuk melepas).
- **Menu Power (Dock)**: Layar PC gelap (`0%`), normalin brightness (`60%`), **Lock Screen**, **Sleep**, **Restart**, atau **Matikan PC**.
- **Rotasi Otomatis & Dock**: Miringkan HP untuk otomatis pindah antara Portrait dan Landscape layar penuh. Di Landscape, dock otomatis sembunyi setelah 4 detik — geser ke atas dari tepi bawah untuk memunculkannya kembali.

---

## Keamanan & Privasi

- **Terlindungi End-to-End**: Proses pairing dan sesi kendali dilindungi enkripsi end-to-end antara HP dan PC Anda.
- **QR Pairing Terlindungi**: Kode QR hanya dapat dibaca oleh aplikasi **UntouchDesk** resmi di Android — aplikasi scanner biasa tidak bisa melihat isi detail koneksi Anda.
- **Perlindungan Kamera**: Kamera PC tidak akan pernah digunakan sebagai pengganti jika berbagi layar terhenti setelah PC di-lock atau di-sleep.
- **Hanya Perangkat Tepercaya**: Hanya perangkat yang sudah menyelesaikan pairing QR sekali yang dapat terhubung ke PC Anda.
- **Data Pairing Tersimpan Lokal**: Informasi perangkat tepercaya disimpan secara lokal di masing-masing perangkat.

---

## Pemecahan Masalah (Troubleshooting)

- **Layar hitam atau izin ditolak di Linux**
  Setujui dialog izin *Remote Desktop / Screen Sharing* yang muncul saat pertama kali menjalankan aplikasi. Setelah disetujui, izin akan diingat otomatis.
- **Koneksi terputus setelah Lock Screen atau Sleep**
  Demi keamanan, sistem operasi menghentikan berbagi layar saat PC dikunci atau di-sleep. Jalankan ulang server di **UntouchDesk Host** setelah PC dibuka kembali. Jika ingin layar gelap tapi sesi tetap aktif, gunakan opsi **Layar PC Gelap (`0%`)** di menu Power.
- **Mode Internet gagal terhubung di jaringan seluler tertentu**
  Beberapa operator seluler membatasi koneksi tertentu. Gunakan mode **LAN WiFi** saat HP dan PC berada di WiFi yang sama, atau aktifkan **Private DNS** di Pengaturan Android (misalnya `1dot1dot1dot1.cloudflare-dns.com`).
- **AppImage tidak bisa dibuka**
  Pastikan izin eksekusi sudah diberikan (`chmod +x UntouchDesk-Host-*.AppImage`), atau jalankan dengan:
  ```bash
  ./UntouchDesk-Host-<versi>-x86_64.AppImage --appimage-extract-and-run
  ```
- **Windows SmartScreen menampilkan peringatan**
  Rilis awal mungkin memunculkan peringatan SmartScreen. Klik **More info → Run anyway** hanya jika file diunduh langsung dari halaman Releases resmi repositori ini.

---

## Kontribusi

UntouchDesk dibuka sebagai proyek open-source agar siapa pun bisa ikut memeriksa, memperbaiki, dan mengembangkannya — **terutama masalah pemilihan jalur koneksi** (memastikan mode **LAN** tetap lewat jaringan lokal saat satu WiFi maupun tethering/hotspot Android, tidak belok ke `P2P`/Internet).

Baca panduan lengkap, struktur folder, dan detail build di **[CONTRIBUTING.md](CONTRIBUTING.md)**.

### Panduan Cepat Kontribusi

1. **Fork & clone** repositori ini, lalu buat branch baru:
   ```bash
   git clone https://github.com/<username-kamu>/UntouchDesk.git
   cd UntouchDesk
   git checkout -b fix/nama-perbaikan
   ```
2. **Build & jalankan test sesuai bagian yang diubah:**
   - **Engine PC (`host-rust/`):** `cd host-rust && cargo test && cargo build --release`
   - **GUI Desktop PC (`host-desktop-flutter/`):** `cd host-desktop-flutter && flutter pub get && flutter test && flutter build linux --release` *(atau `windows`)*
   - **Aplikasi Android (`client-flutter/`):** `cd client-flutter && flutter pub get && flutter analyze && flutter test && flutter build apk --release`
   - **Signaling Server (`signaling-server/`):** `cd signaling-server && npm install --omit=dev && node server.mjs`
3. **File utama untuk masalah pemilihan jalur:**
   - `client-flutter/lib/services/remote_session.dart` — fallback URL signaling, pindah jaringan, heartbeat/ICE restart
   - `host-rust/src/signaling.rs` & `host-rust/src/session.rs` — signaling host, WebRTC peer connection, kandidat ICE, RTCP PLI
   - `host-desktop-flutter/lib/services/host_manager.dart` — mode koneksi, deteksi IP lokal, status Tailscale
   - `signaling-server/server.mjs` & `signaling-server/worker.js` — signaling server lokal dan Cloudflare Worker
4. **Kirim Pull Request** dengan penjelasan perubahan, alasan, dan kondisi OS/jaringan tempat kamu mengujinya.

---

## Lisensi

Dirilis di bawah lisensi **[GNU General Public License v3.0 (GPL-3.0)](LICENSE)**.

---

<p align="center">
  Dibuat oleh <strong>Bagus Anugrah</strong> &bull;
  <a href="CONTRIBUTING.md">Kontribusi</a> &bull;
  <a href="LICENSE">Lisensi GPL-3.0</a> &bull;
  <a href="https://github.com/bagusanugrah/UntouchDesk/releases">Releases</a>
</p>

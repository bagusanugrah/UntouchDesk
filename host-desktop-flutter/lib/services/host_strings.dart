enum AppLanguage { en, id }

enum VideoQualityPreset { saver, balanced, sharp, custom }

/// All user-facing strings for UntouchDesk Host.
/// Default is US English (`AppLanguage.en`).
class HostStrings {
  final AppLanguage lang;

  const HostStrings(this.lang);

  bool get isEn => lang == AppLanguage.en;

  // Language picker
  String get languageTooltip => isEn ? 'Select language' : 'Pilih bahasa';

  // AppBar & Theme
  String get minimizeTooltip =>
      isEn ? 'Minimize (runs in background)' : 'Minimize (jalan di belakang layar)';
  String get themeTooltip => isEn ? 'Select theme' : 'Pilih tema';
  String get themeSystem => isEn ? 'System' : 'Sistem';
  String get themeDark => isEn ? 'Dark' : 'Gelap';
  String get themeLight => isEn ? 'Light' : 'Terang';

  // Status chip
  String get chipStopped => isEn ? 'Stopped' : 'Berhenti';
  String get chipStarting => isEn ? 'Starting...' : 'Menyalakan...';
  String get chipRunning => isEn ? 'Active' : 'Aktif';
  String get chipPaired => isEn ? 'Phone Connected' : 'HP Terhubung';
  String get chipError => isEn ? 'Error' : 'Error';

  // Control panel
  String readyTitle(String? hostName, String? hostId) {
    if (hostName != null) {
      return 'PC: $hostName (${hostId ?? '-'})';
    }
    return isEn ? 'Ready to Set Up This PC as Host' : 'Siap Menjadikan PC Sebagai Server';
  }

  String get readySubtitle => isEn
      ? 'Click Start Server, then scan the QR code from the Android app.'
      : 'Klik Mulai Server lalu scan QR dari HP Android.';

  String get startServer => isEn ? 'Start Server' : 'Mulai Server';
  String get startingServer => isEn ? 'Starting Server...' : 'Menyalakan Server...';
  String get stopServer => isEn ? 'Stop Server' : 'Hentikan Server';

  String get connectionPath => isEn ? 'Connection Path' : 'Jalur Koneksi';
  String get modeLan => isEn ? 'LAN Wi-Fi' : 'LAN WiFi';
  String get modeInternet => isEn ? 'Internet' : 'Internet';
  String get modeTailscale => 'Tailscale';

  String get autoMinimizeTitle =>
      isEn ? 'Auto-minimize when phone connects' : 'Auto-minimize saat HP terhubung';
  String get autoMinimizeSubtitle => isEn
      ? 'Automatically hides this window once your phone connects'
      : 'Jendela otomatis ngumpet begitu HP berhasil konek';

  String get qualityTitle => isEn ? 'Video Quality' : 'Kualitas Gambar';
  String get presetSaver => isEn ? 'Saver' : 'Hemat';
  String get presetBalanced => isEn ? 'Balanced' : 'Seimbang';
  String get presetSharp => isEn ? 'Sharp' : 'Tajam';
  String get presetCustom => isEn ? 'Custom' : 'Kustom';
  String qualityHint(VideoQualityPreset preset, int kbps, int fps) {
    return switch (preset) {
      VideoQualityPreset.saver => isEn
          ? '$kbps kbps • $fps FPS — Uses less data on slower networks'
          : '$kbps kbps • $fps FPS — Lebih hemat kuota & lancar di jaringan lambat',
      VideoQualityPreset.balanced => isEn
          ? '$kbps kbps • $fps FPS — Best balance for daily use'
          : '$kbps kbps • $fps FPS — Paling pas untuk pemakaian harian',
      VideoQualityPreset.sharp => isEn
          ? '$kbps kbps • $fps FPS — Sharper text and motion on fast Wi-Fi'
          : '$kbps kbps • $fps FPS — Teks & gerakan lebih tajam di WiFi cepat',
      VideoQualityPreset.custom => isEn
          ? '$kbps kbps • $fps FPS — Manual bitrate and frame rate'
          : '$kbps kbps • $fps FPS — Atur bitrate dan FPS secara manual',
    };
  }
  String get customBitrateNote => isEn
      ? 'Higher bitrate looks sharper during motion; applies when server starts.'
      : 'Bitrate lebih tinggi lebih tajam saat bergerak; berlaku saat server dijalankan.';
  String bitrateLabel(int kbps) => 'Bitrate: $kbps kbps';

  // Trusted devices
  String trustedDevicesTitle(int count) =>
      isEn ? 'Trusted Devices ($count)' : 'Perangkat Tepercaya ($count)';
  String get reloadTooltip => isEn ? 'Reload' : 'Muat ulang';
  String get noTrustedDevices => isEn
      ? 'No phones paired yet. Scan the QR code for first-time pairing.'
      : 'Belum ada HP yang dipasangkan. Scan QR untuk pairing pertama.';
  String get revoke => isEn ? 'Revoke' : 'Revoke';

  // QR panel
  String get scanQrTitle =>
      isEn ? 'Scan QR from Android App' : 'Scan QR dari Aplikasi Android';
  String get serverInactive => isEn ? 'Server not active' : 'Server belum aktif';
  String get pathLanActive =>
      isEn ? 'LAN Wi-Fi path active' : 'Jalur LAN WiFi aktif';
  String get pathInternetActive => isEn
      ? 'Encrypted internet path active'
      : 'Jalur internet terenkripsi aktif';
  String get pathTailscaleActive =>
      isEn ? 'Tailscale path active' : 'Jalur Tailscale aktif';
  String get qrPlaceholder => isEn
      ? 'Click "Start Server"\nto show the QR code'
      : 'Klik "Mulai Server"\nuntuk menampilkan QR';
  String connectedTo(String device) =>
      isEn ? 'Connected: $device' : 'Terhubung: $device';
  String get refreshQr => isEn ? 'Refresh QR' : 'Refresh QR';

  // Footer & diagnostics
  String get statusStopped => isEn ? 'Ready to run.' : 'Siap dijalankan.';
  String get statusStarting =>
      isEn ? 'Preparing PC connection...' : 'Menyiapkan koneksi PC...';
  String statusRunning(bool hasQr) => hasQr
      ? (isEn
          ? 'QR code is ready to scan from the Android app.'
          : 'QR siap dipindai dari HP Android.')
      : (isEn ? 'Preparing pairing QR code...' : 'Menyiapkan QR pairing...');
  String statusPaired(String? device) => device != null
      ? (isEn ? 'Connected to $device.' : 'Terhubung ke $device.')
      : (isEn ? 'Phone connected.' : 'HP terhubung.');
  String statusError(String? code) => code != null
      ? (isEn
          ? 'Something went wrong (Code: $code).'
          : 'Terjadi kendala (Kode: $code).')
      : (isEn
          ? 'Something went wrong while starting the server.'
          : 'Terjadi kendala saat menjalankan server.');

  String get saveLog => isEn ? 'Save Log (.applog)' : 'Simpan Log (.applog)';
  String get savingLog => isEn ? 'Saving...' : 'Menyimpan...';
  String get saveLogDialogTitle => isEn
      ? 'Save Diagnostic Log (.applog)'
      : 'Simpan Log Diagnostik (.applog)';
  String logSaved(String path) =>
      isEn ? 'Encrypted log saved: $path' : 'Log terenkripsi tersimpan: $path';
  String get logSaveFailed => isEn
      ? 'Failed to save diagnostic log file.'
      : 'Gagal menyimpan file log diagnostik.';

  // Tailscale row
  String tsLoggedIn(String? ip) => isEn
      ? 'Signed in${ip != null ? ' • $ip' : ''}'
      : 'Sudah login${ip != null ? ' • $ip' : ''}';
  String get tsLoggedOut => isEn
      ? 'Not signed in — browser opens when you start the server'
      : 'Belum login — browser terbuka saat Mulai Server';
  String get tsNotInstalled => isEn
      ? 'Not installed — download page opens when you start the server'
      : 'Belum terpasang — halaman download terbuka saat Mulai Server';
  String get tsChecking =>
      isEn ? 'Checking Tailscale status...' : 'Memeriksa status Tailscale...';
  String get tsRefreshTooltip =>
      isEn ? 'Recheck Tailscale status' : 'Periksa ulang status Tailscale';
  String get tsLogout => isEn ? 'Sign Out' : 'Logout';

  // Friendly error messages by error code
  String errorMessage(String code) {
    return switch (code) {
      'UD-E101' => isEn
          ? 'App components are incomplete. Please reinstall UntouchDesk Host. (Code: UD-E101)'
          : 'Komponen aplikasi tidak lengkap. Silakan pasang ulang UntouchDesk Host. (Kode: UD-E101)',
      'UD-E102' => isEn
          ? 'Local service failed to start. Save the log file (.applog) for support. (Code: UD-E102)'
          : 'Layanan lokal gagal dimulai. Simpan file log (.applog) untuk bantuan teknis. (Kode: UD-E102)',
      'UD-E103' => isEn
          ? 'Tailscale sign-in timed out or was canceled. Please try again. (Code: UD-E103)'
          : 'Login Tailscale belum selesai atau dibatalkan. Silakan coba lagi. (Kode: UD-E103)',
      'UD-E104' => isEn
          ? 'Tailscale is not installed. The download page has been opened in your browser. (Code: UD-E104)'
          : 'Tailscale belum terpasang. Halaman download sudah dibuka di browser. (Kode: UD-E104)',
      'UD-E105' => isEn
          ? 'Internet connection address is not available yet. (Code: UD-E105)'
          : 'Alamat layanan internet belum tersedia. (Kode: UD-E105)',
      'UD-E106' => isEn
          ? 'PC connection stopped unexpectedly. Save the log file (.applog) for support. (Code: UD-E106)'
          : 'Koneksi PC berhenti tak terduga. Simpan file log (.applog) untuk bantuan teknis. (Kode: UD-E106)',
      _ => isEn
          ? 'Failed to start the server. Save the log file (.applog) if the issue continues. (Code: $code)'
          : 'Gagal menjalankan server. Simpan file log (.applog) jika kendala berlanjut. (Kode: $code)',
    };
  }
}

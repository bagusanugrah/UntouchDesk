enum AppLanguage { en, id }

/// All user-facing strings for UntouchDesk Android.
/// Default is US English (`AppLanguage.en`).
class AppStrings {
  final AppLanguage lang;

  const AppStrings(this.lang);

  bool get isEn => lang == AppLanguage.en;

  // HomeScreen
  String get settingsTooltip => isEn ? 'Settings' : 'Pengaturan';
  String get heroTitle => isEn ? 'PC in your hands.' : 'PC di genggaman.';
  String get heroBody => isEn
      ? 'Scan the QR code once, your private key stays saved. Switching Wi-Fi or mobile data automatically reconnects over the best path.'
      : 'Sekali scan QR, kunci privat tersimpan. Ganti WiFi atau pindah ke data seluler otomatis nyambung ke jalur terbaik.';
  String get scanNewPc => isEn ? 'Scan New PC QR' : 'Scan QR PC Baru';
  String get downloadPcApp => isEn ? 'Download PC App' : 'Download Aplikasi PC';
  String get trustedPcsTitle => isEn
      ? 'Trusted PCs (No Rescan Needed)'
      : 'PC Tepercaya (Tanpa Scan Ulang)';
  String get emptyState => isEn
      ? 'No PCs paired yet.'
      : 'Belum ada PC yang dipasangkan.';
  String get deletePairingTooltip => isEn ? 'Remove pairing' : 'Hapus pairing';
  String get scanQrFab => 'Scan QR';
  String get browserOpenFailed =>
      isEn ? 'Failed to open browser.' : 'Gagal membuka browser.';

  // SettingsScreen
  String get settingsTitle => isEn ? 'Settings' : 'Pengaturan';
  String get sectionAppearance => isEn ? 'Appearance' : 'Tampilan';
  String get appThemeTitle => isEn ? 'App Theme' : 'Tema Aplikasi';
  String get appThemeSubtitle => isEn
      ? 'All themes use a clean black and white style.'
      : 'Semua tema tampil dalam gaya hitam putih.';
  String get themeSystem => isEn ? 'System' : 'Sistem';
  String get themeDark => isEn ? 'Dark' : 'Gelap';
  String get themeLight => isEn ? 'Light' : 'Terang';
  String get sectionLanguage => isEn ? 'Language' : 'Bahasa';
  String get sectionControls => isEn ? 'Controls' : 'Kontrol';
  String get touchEffectTitle => isEn ? 'Touch Effect' : 'Efek Sentuhan';
  String get touchEffectSubtitle => isEn
      ? 'Show indicator ring where your finger touches'
      : 'Tampilkan lingkaran indikator di titik sentuh jari';

  // QrScanScreen
  String get scanQrTitle => isEn ? 'Scan PC QR' : 'Scan QR PC';
  String get scanQrHint => isEn
      ? 'Point your camera at the QR code shown in UntouchDesk Host on your PC.'
      : 'Arahkan kamera ke QR yang muncul di aplikasi UntouchDesk Host di PC.';
  String get scanQrInvalid => isEn
      ? 'Invalid QR code or not an UntouchDesk QR.'
      : 'QR tidak valid atau bukan QR UntouchDesk.';

  // RemoteScreen
  String get powerDimTitle => isEn ? 'Dim PC Screen (0%)' : 'Layar PC Gelap (0%)';
  String get powerDimSubtitle => isEn
      ? 'Easier on your eyes in a dark room'
      : 'Biar nggak silau di ruangan gelap';
  String get powerBrightTitle =>
      isEn ? 'Restore Brightness (60%)' : 'Normalin Brightness (60%)';
  String get powerLockTitle => 'Lock Screen';
  String get powerSleepTitle => 'Sleep PC';
  String get powerRestartTitle => 'Restart PC';
  String get powerShutdownTitle => isEn ? 'Shut Down PC' : 'Matikan PC';
  String get powerRestartConfirmTitle =>
      isEn ? 'Restart PC?' : 'Restart PC?';
  String get powerRestartConfirmBody => isEn
      ? 'The PC will restart and this connection will end.'
      : 'PC akan di-restart dan koneksi ini akan terputus.';
  String get powerRestartConfirmAction => 'Restart';
  String get powerShutdownConfirmTitle =>
      isEn ? 'Shut Down PC?' : 'Matikan PC?';
  String get powerShutdownConfirmBody => isEn
      ? 'The PC will shut down and this connection will end.'
      : 'PC akan dimatikan dan koneksi ini akan terputus.';
  String get powerShutdownConfirmAction => isEn ? 'Shut Down' : 'Matikan';
  String get powerConfirmCancel => isEn ? 'Cancel' : 'Batal';
  String get powerReconnectTitle =>
      isEn ? 'Find Best Path Again' : 'Cari Ulang Jalur Terbaik';
  String get powerMenuTooltip => isEn ? 'Power & Network' : 'Power & Jaringan';
  String get modeTrackpadTooltip => isEn
      ? 'Mode: Trackpad (tap to switch to Touch)'
      : 'Mode: Trackpad (tap ganti ke Touch)';
  String get modeTouchTooltip => isEn
      ? 'Mode: Touch (tap to switch to Trackpad)'
      : 'Mode: Touch (tap ganti ke Trackpad)';
  String get kbCloseTooltip => isEn ? 'Close Keyboard' : 'Tutup Keyboard';
  String get kbOpenTooltip => isEn ? 'Live Keyboard' : 'Keyboard Langsung';
  String get rightClick => isEn ? 'Right Click' : 'Klik Kanan';
  String get arrowUp => isEn ? 'Up Arrow' : 'Panah Atas';
  String get arrowDown => isEn ? 'Down Arrow' : 'Panah Bawah';
  String get arrowLeft => isEn ? 'Left Arrow' : 'Panah Kiri';
  String get arrowRight => isEn ? 'Right Arrow' : 'Panah Kanan';
  String get hideDockTooltip => isEn ? 'Hide dock' : 'Sembunyikan dock';
  String get volumeTooltip => 'Volume';
  String get muteTooltip => isEn ? 'Mute' : 'Bisukan';
  String get unmuteTooltip => isEn ? 'Unmute' : 'Bunyikan';
  String get zoomFit => isEn ? 'Fit' : 'Pas';
  String get zoomFill => isEn ? 'Fill' : 'Penuh';
  String get scrollPadTitle => isEn ? 'Swipe to Scroll' : 'Geser untuk Scroll';
  String get scrollPadSubtitle => isEn
      ? 'Scroll only • no click'
      : 'Khusus scroll • tanpa klik';
  String get closeScrollPadTooltip =>
      isEn ? 'Close Scroll Pad' : 'Tutup Scroll Pad';

  // RemoteSession
  String get sessionPreparing => isEn ? 'Preparing...' : 'Menyiapkan...';
  String sessionPairing(String host) =>
      isEn ? 'Pairing with $host...' : 'Pairing dengan $host...';
  String sessionConnectingHost(String host) =>
      isEn ? 'Connecting to $host...' : 'Menghubungkan ke $host...';
  String get sessionNetworkSwitch => isEn
      ? 'Network changed, finding best path...'
      : 'Pindah jaringan, mencari jalur terbaik...';
  String sessionConnectFailed(Object err) => isEn
      ? 'Failed to connect:\n$err\n\nRetrying / switching network...'
      : 'Gagal terhubung ke server:\n$err\n\nCoba ulang / ganti jaringan...';
  String sessionWaitingHost(String host) => isEn
      ? 'Connected, waiting for $host to come online...'
      : 'Terhubung ke server, menunggu $host online...';
  String get sessionWaitingPcOnline =>
      isEn ? 'Waiting for PC to come online...' : 'Menunggu PC online...';
  String sessionSendingPair(String host) => isEn
      ? 'Connected, sending pairing request to $host...'
      : 'Tersambung ke server, mengirim pairing ke $host...';
  String get sessionVerifyingKey => isEn
      ? 'Connected, verifying private key...'
      : 'Tersambung ke server, verifikasi kunci privat...';
  String sessionDecryptFailed(Object err) => isEn
      ? 'Failed to decrypt PC response: $err'
      : 'Gagal dekripsi respon PC: $err';
  String sessionEncryptFailed(Object err) => isEn
      ? 'Failed to encrypt pairing: $err'
      : 'Gagal enkripsi pairing: $err';
  String get sessionPairingRejected => isEn
      ? 'Pairing rejected / QR expired'
      : 'Pairing ditolak / QR kadaluarsa';
  String get sessionAccessRevoked => isEn
      ? 'Access denied by PC (device may have been revoked). Scan QR again.'
      : 'Akses ditolak PC (mungkin perangkat di-revoke). Scan QR ulang.';
  String get sessionConnected => isEn ? 'Connected' : 'Terhubung';
  String get sessionLoadingScreen =>
      isEn ? 'Loading PC screen...' : 'Memuat layar PC...';
  String get sessionLoadingSlowHint => isEn
      ? 'Taking longer than usual. Make sure the PC screen is awake and unlocked.'
      : 'Agak lama dari biasanya. Pastikan layar PC tidak sedang terkunci atau sleep.';
  String get sessionSlowRoaming => isEn
      ? 'Connection slow, refreshing path...'
      : 'Koneksi lambat, menyegarkan jalur...';
}

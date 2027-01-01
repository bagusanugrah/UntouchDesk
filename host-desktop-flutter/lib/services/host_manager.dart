import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import 'host_strings.dart';
export 'host_strings.dart' show VideoQualityPreset;
import 'applog_crypto.dart';

enum HostStatus { stopped, starting, running, paired, error }

enum ConnectionMode { lan, tunnel, tailscale }

enum TailscaleState { unknown, checking, notInstalled, loggedOut, loggedIn }

class TrustedDeviceInfo {
  final String deviceId;
  final String deviceName;
  final int pairedAt;

  const TrustedDeviceInfo({
    required this.deviceId,
    required this.deviceName,
    required this.pairedAt,
  });

  factory TrustedDeviceInfo.fromJson(Map<String, dynamic> map) =>
      TrustedDeviceInfo(
        deviceId: map['device_id'] as String,
        deviceName: (map['device_name'] as String?) ?? 'Android Device',
        pairedAt: (map['paired_at'] as num?)?.toInt() ?? 0,
      );
}

/// Manages the local signaling server, optional Cloudflare Tunnel, and the
/// Rust WebRTC host process so the user never has to touch a terminal.
class HostManager extends ChangeNotifier {
  static const String defaultWorkerUrl =
      'wss://remote-pc-signaling.bagus-anugrah71.workers.dev/ws';

  HostStatus status = HostStatus.stopped;
  ConnectionMode connectionMode = ConnectionMode.lan;
  ThemeMode themeMode = ThemeMode.system;
  AppLanguage language = AppLanguage.en;
  String workerUrl = defaultWorkerUrl;

  HostStrings get strings => HostStrings(language);
  VideoQualityPreset qualityPreset = VideoQualityPreset.balanced;
  int bitrateKbps = 2500;
  int fps = 30;
  int width = 1280;
  int height = 720;
  String turnUrl = '';
  String turnUser = '';
  String turnPass = '';

  String? qrRawJson;
  String? hostId;
  String? hostName;
  String? activeSignalingUrl;
  String? errorMessage;
  String? errorCode;
  String? lastPairedDevice;
  List<TrustedDeviceInfo> trustedDevices = [];
  final List<String> logs = [];

  /// User-friendly status summary without exposing internal tech stack.
  String get statusSummary {
    final s = strings;
    return switch (status) {
      HostStatus.stopped => s.statusStopped,
      HostStatus.starting => s.statusStarting,
      HostStatus.running => s.statusRunning(qrRawJson != null),
      HostStatus.paired => s.statusPaired(lastPairedDevice),
      HostStatus.error => s.statusError(errorCode),
    };
  }

  TailscaleState tailscaleState = TailscaleState.unknown;
  String? tailscaleIp;

  Process? _signalProc;
  Process? _hostProc;
  Process? _tailscaleAuthProc;

  bool get isBusy =>
      status == HostStatus.starting ||
      status == HostStatus.running ||
      status == HostStatus.paired;

  Future<void> init() async {
    await _loadPrefs();
    await loadTrustedDevices();
    unawaited(refreshTailscaleStatus());
    notifyListeners();
  }

  Future<void> refreshTailscaleStatus() async {
    tailscaleState = TailscaleState.checking;
    notifyListeners();
    final ip = await _detectTailscaleIp();
    if (ip != null) {
      tailscaleIp = ip;
      tailscaleState = TailscaleState.loggedIn;
      notifyListeners();
      return;
    }
    tailscaleIp = null;
    final bin = await _findTailscaleBin();
    tailscaleState =
        bin == null ? TailscaleState.notInstalled : TailscaleState.loggedOut;
    notifyListeners();
  }

  Future<void> logoutTailscale() async {
    final bin = await _findTailscaleBin();
    if (bin == null) {
      await refreshTailscaleStatus();
      return;
    }
    try {
      var res = await Process.run(bin, ['logout'])
          .timeout(const Duration(seconds: 10));
      final combined = '${res.stdout} ${res.stderr}'.toLowerCase();
      if (res.exitCode != 0 &&
          !Platform.isWindows &&
          (combined.contains('access denied') ||
              combined.contains('not authorized') ||
              combined.contains('--operator'))) {
        res = await Process.run('pkexec', [bin, 'logout'])
            .timeout(const Duration(seconds: 30));
      }
      if (res.exitCode == 0) {
        _log('Berhasil logout dari Tailscale.');
      } else {
        _log('Logout Tailscale belum selesai (exit=${res.exitCode}).');
      }
    } catch (e) {
      _log('Gagal logout Tailscale: $e');
    }
    await refreshTailscaleStatus();
  }

  String _prefsPath() {
    if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA'] ?? '.';
      return p.join(appData, 'remote-pc', 'desktop_prefs.json');
    }
    final xdg = Platform.environment['XDG_CONFIG_HOME'];
    final home = Platform.environment['HOME'] ?? '.';
    final base = (xdg != null && xdg.isNotEmpty) ? xdg : p.join(home, '.config');
    return p.join(base, 'remote-pc', 'desktop_prefs.json');
  }

  Future<void> _loadPrefs() async {
    try {
      final file = File(_prefsPath());
      if (!file.existsSync()) return;
      final map = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final savedWorker = (map['worker_url'] as String?)?.trim() ?? '';
      workerUrl = savedWorker.isNotEmpty ? savedWorker : defaultWorkerUrl;
      final savedTheme = (map['theme_mode'] as String?)?.trim();
      themeMode = switch (savedTheme) {
        'dark' => ThemeMode.dark,
        'light' => ThemeMode.light,
        _ => ThemeMode.system,
      };
      final savedLang = (map['language'] as String?)?.trim();
      language = savedLang == 'id' ? AppLanguage.id : AppLanguage.en;
      final savedPreset = (map['quality_preset'] as String?)?.trim();
      final savedBitrate = (map['bitrate_kbps'] as num?)?.toInt();
      final savedFps = (map['fps'] as num?)?.toInt();
      if (savedPreset != null) {
        qualityPreset = switch (savedPreset) {
          'saver' => VideoQualityPreset.saver,
          'sharp' => VideoQualityPreset.sharp,
          'custom' => VideoQualityPreset.custom,
          _ => VideoQualityPreset.balanced,
        };
      }
      if (savedBitrate != null) bitrateKbps = savedBitrate.clamp(800, 6000);
      if (savedFps != null && (savedFps == 24 || savedFps == 30 || savedFps == 60)) {
        fps = savedFps;
      }
      if (qualityPreset != VideoQualityPreset.custom) {
        _applyPresetValues(qualityPreset);
      }
    } catch (_) {}
  }

  Future<void> savePrefs() async {
    try {
      final file = File(_prefsPath());
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode({
        'worker_url': workerUrl.trim(),
        'theme_mode': themeMode.name,
        'language': language.name,
        'quality_preset': qualityPreset.name,
        'bitrate_kbps': bitrateKbps,
        'fps': fps,
      }));
    } catch (_) {}
  }

  void setThemeMode(ThemeMode mode) {
    if (themeMode == mode) return;
    themeMode = mode;
    notifyListeners();
    unawaited(savePrefs());
  }

  void setLanguage(AppLanguage lang) {
    if (language == lang) return;
    language = lang;
    notifyListeners();
    unawaited(savePrefs());
  }

  void _applyPresetValues(VideoQualityPreset preset) {
    switch (preset) {
      case VideoQualityPreset.saver:
        bitrateKbps = 1200;
        fps = 30;
      case VideoQualityPreset.balanced:
        bitrateKbps = 2500;
        fps = 30;
      case VideoQualityPreset.sharp:
        bitrateKbps = 5000;
        fps = 30;
      case VideoQualityPreset.custom:
        break;
    }
  }

  void setQualityPreset(VideoQualityPreset preset) {
    qualityPreset = preset;
    _applyPresetValues(preset);
    notifyListeners();
    unawaited(savePrefs());
  }

  void setCustomVideo({int? bitrate, int? nextFps}) {
    qualityPreset = VideoQualityPreset.custom;
    if (bitrate != null) bitrateKbps = bitrate.clamp(800, 6000);
    if (nextFps != null) fps = nextFps;
    notifyListeners();
    unawaited(savePrefs());
  }

  /// Normalizes user input (accepts https://..., http://..., wss://..., or bare domain)
  /// into a valid `wss://<host>/ws` signaling URL.
  String normalizeWorkerWsUrl(String raw) {
    var u = raw.trim();
    if (u.isEmpty) return '';
    if (!u.contains('://')) u = 'wss://$u';
    if (u.startsWith('https://')) u = u.replaceFirst('https://', 'wss://');
    if (u.startsWith('http://')) u = u.replaceFirst('http://', 'ws://');
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    if (!u.endsWith('/ws')) u = '$u/ws';
    return u;
  }

  static final _ansiRegex = RegExp(r'\x1b\[[0-9;]*m');

  void _log(String line) {
    final trimmed = line.replaceAll(_ansiRegex, '').trim();
    if (trimmed.isEmpty) return;
    final now = DateTime.now();
    final ts =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    logs.add('[$ts] $trimmed');
    if (logs.length > 400) {
      logs.removeRange(0, logs.length - 400);
    }
    notifyListeners();
  }

  /// Encrypt internal diagnostic logs into a developer-only `.applog` file
  /// and prompt the user where to save it via the native file dialog.
  Future<String?> saveDiagnosticLog() async {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final stamp =
        '${now.year}${two(now.month)}${two(now.day)}-${two(now.hour)}${two(now.minute)}${two(now.second)}';
    final defaultName = 'untouchdesk-log-$stamp.applog';

    final header = StringBuffer()
      ..writeln('=== UNTOUCHDESK DIAGNOSTIC LOG ===')
      ..writeln('Timestamp : ${now.toIso8601String()}')
      ..writeln('OS        : ${Platform.operatingSystem} (${Platform.operatingSystemVersion})')
      ..writeln('Host Name : ${hostName ?? "-"}')
      ..writeln('Host ID   : ${hostId ?? "-"}')
      ..writeln('Mode      : ${connectionMode.name}')
      ..writeln('Status    : ${status.name}')
      ..writeln('ErrorCode : ${errorCode ?? "-"}')
      ..writeln('Video     : ${width}x$height @ ${fps}fps / ${bitrateKbps}kbps')
      ..writeln('Lines     : ${logs.length}')
      ..writeln('==================================')
      ..writeln();
    for (final line in logs) {
      header.writeln(line);
    }

    final sealed = await AppLogCrypto.seal(header.toString());
    final savePath = await _pickSavePath(defaultName);
    if (savePath == null || savePath.trim().isEmpty) return null;

    var finalPath = savePath.trim();
    if (!finalPath.toLowerCase().endsWith('.applog')) {
      finalPath = '$finalPath.applog';
    }
    await File(finalPath).writeAsString(sealed, flush: true);
    return finalPath;
  }

  Future<String?> _pickSavePath(String defaultName) async {
    final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '.';
    final defaultPath = p.join(home, defaultName);

    if (!Platform.isWindows) {
      final title = strings.saveLogDialogTitle;
      try {
        final res = await Process.run('zenity', [
          '--file-selection',
          '--save',
          '--confirm-overwrite',
          '--title=$title',
          '--filename=$defaultPath',
          '--file-filter=UntouchDesk Log (*.applog) | *.applog',
        ]);
        if (res.exitCode == 0) {
          final out = (res.stdout as String).trim();
          return out.isEmpty ? null : out;
        }
        return null;
      } catch (_) {
        final docs = Directory(p.join(home, 'Downloads'));
        final dir = docs.existsSync() ? docs.path : home;
        return p.join(dir, defaultName);
      }
    }

    try {
      final escapedDefault = defaultName.replaceAll("'", "''");
      final escapedTitle = strings.saveLogDialogTitle.replaceAll("'", "''");
      final psScript = '''
Add-Type -AssemblyName System.Windows.Forms
\$dlg = New-Object System.Windows.Forms.SaveFileDialog
\$dlg.Title = '$escapedTitle'
\$dlg.Filter = 'UntouchDesk Log (*.applog)|*.applog'
\$dlg.FileName = '$escapedDefault'
if (\$dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
  Write-Output \$dlg.FileName
}
''';
      final res = await Process.run(
        'powershell',
        ['-NoProfile', '-Sta', '-Command', psScript],
      );
      if (res.exitCode == 0) {
        final out = (res.stdout as String).trim();
        return out.isEmpty ? null : out;
      }
      return null;
    } catch (_) {
      final docs = Directory(p.join(home, 'Downloads'));
      final dir = docs.existsSync() ? docs.path : home;
      return p.join(dir, defaultName);
    }
  }

  String? _findRepoRoot() {
    final candidates = <String>[
      Directory.current.path,
      p.dirname(Directory.current.path),
      p.dirname(Platform.resolvedExecutable),
      p.join(p.dirname(Platform.resolvedExecutable), '..', '..', '..', '..'),
    ];
    for (final c in candidates) {
      final norm = p.normalize(c);
      if (Directory(p.join(norm, 'host-rust')).existsSync() &&
          Directory(p.join(norm, 'signaling-server')).existsSync()) {
        return norm;
      }
    }
    return null;
  }

  String _hostStatePath() {
    if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA'] ?? '.';
      return p.join(appData, 'remote-pc', 'host_state.json');
    }
    final xdg = Platform.environment['XDG_CONFIG_HOME'];
    final home = Platform.environment['HOME'] ?? '.';
    final base = (xdg != null && xdg.isNotEmpty) ? xdg : p.join(home, '.config');
    return p.join(base, 'remote-pc', 'host_state.json');
  }

  Future<void> loadTrustedDevices() async {
    try {
      final file = File(_hostStatePath());
      if (!file.existsSync()) {
        trustedDevices = [];
        notifyListeners();
        return;
      }
      final map = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      hostId = map['host_id'] as String?;
      hostName = map['host_name'] as String?;
      final devs = (map['trusted_devices'] as Map<String, dynamic>?) ?? {};
      trustedDevices = devs.values
          .map((e) => TrustedDeviceInfo.fromJson(e as Map<String, dynamic>))
          .toList()
        ..sort((a, b) => b.pairedAt.compareTo(a.pairedAt));
      notifyListeners();
    } catch (e) {
      _log('Gagal baca host_state.json: $e');
    }
  }

  Future<void> revokeDevice(String deviceId) async {
    final file = File(_hostStatePath());
    if (!file.existsSync()) return;
    try {
      final map = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final devs = (map['trusted_devices'] as Map<String, dynamic>?) ?? {};
      devs.remove(deviceId);
      map['trusted_devices'] = devs;
      await file.writeAsString(
        const JsonEncoder.withIndent('  ').convert(map),
      );
      _log('Perangkat di-revoke: $deviceId');
      await loadTrustedDevices();
    } catch (e) {
      _log('Gagal revoke perangkat: $e');
    }
  }

  Future<String?> _resolveTool(String cmd) async {
    if (Platform.isWindows) {
      try {
        final res = await Process.run('where', [cmd]);
        if (res.exitCode == 0) {
          final first = (res.stdout as String).trim().split('\n').first.trim();
          if (first.isNotEmpty) return first;
        }
      } catch (_) {}
      return null;
    }

    try {
      final res = await Process.run('which', [cmd]);
      if (res.exitCode == 0) {
        final found = (res.stdout as String).trim();
        if (found.isNotEmpty) return found;
      }
    } catch (_) {}

    // Fallback paths when launched from GNOME app menu (minimal PATH)
    final home = Platform.environment['HOME'] ?? '';
    final fallbacks = <String>[
      p.join(home, '.local', 'bin', cmd),
      p.join(home, '.cargo', 'bin', cmd),
      p.join(home, 'development', 'flutter', 'bin', cmd),
      '/usr/local/bin/$cmd',
      '/usr/bin/$cmd',
    ];

    if (cmd == 'node' && home.isNotEmpty) {
      final nvmDir = Directory(p.join(home, '.nvm', 'versions', 'node'));
      if (nvmDir.existsSync()) {
        final versions = nvmDir
            .listSync()
            .whereType<Directory>()
            .toList()
          ..sort((a, b) => b.path.compareTo(a.path));
        for (final v in versions) {
          fallbacks.insert(0, p.join(v.path, 'bin', 'node'));
        }
      }
    }

    for (final path in fallbacks) {
      if (File(path).existsSync()) return path;
    }
    return null;
  }

  Future<String?> _detectLanIp() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      String? fallbackTs;
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          final ip = addr.address;
          if (addr.isLoopback || ip.startsWith('169.254.')) continue;
          if (_isTailscaleIp(ip)) {
            fallbackTs ??= ip;
            continue;
          }
          return ip;
        }
      }
      return fallbackTs;
    } catch (_) {}
    return null;
  }

  bool _isTailscaleIp(String ip) {
    final parts = ip.split('.');
    if (parts.length != 4) return false;
    final a = int.tryParse(parts[0]);
    final b = int.tryParse(parts[1]);
    return a == 100 && b != null && b >= 64 && b <= 127;
  }

  Future<String?> _findTailscaleBin() async {
    final candidates = <String>[
      if (Platform.isWindows) r'C:\Program Files\Tailscale\tailscale.exe',
      '/usr/bin/tailscale',
      '/usr/local/bin/tailscale',
    ];
    for (final path in candidates) {
      if (File(path).existsSync()) return path;
    }
    try {
      final res = await Process.run(
        Platform.isWindows ? 'where' : 'which',
        ['tailscale'],
      ).timeout(const Duration(seconds: 2));
      if (res.exitCode == 0) {
        final first = res.stdout.toString().split(RegExp(r'\r?\n')).first.trim();
        if (first.isNotEmpty) return first;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _openUrlInBrowser(String url) async {
    try {
      if (Platform.isWindows) {
        await Process.start(
          'rundll32',
          ['url.dll,FileProtocolHandler', url],
          mode: ProcessStartMode.detached,
        );
      } else {
        await Process.start(
          'xdg-open',
          [url],
          mode: ProcessStartMode.detached,
        );
      }
    } catch (_) {}
  }

  Future<String> _ensureTailscaleConnected() async {
    final existing = await _detectTailscaleIp();
    if (existing != null) return existing;

    final bin = await _findTailscaleBin();
    if (bin == null) {
      errorCode = 'UD-E104';
      await _openUrlInBrowser('https://tailscale.com/download');
      throw Exception(
        'Tailscale belum terpasang. Halaman download resmi sudah dibuka di browser — install di PC dan HP Android, lalu coba lagi. (Kode: UD-E104)',
      );
    }

    _log('Tailscale belum aktif/login — menyiapkan login di browser...');
    final urlRegex = RegExp(r'https://login\.tailscale\.com/\S+');
    var openedBrowser = false;
    var needsPkexec = false;

    Future<Process> spawnUp(bool usePkexec) {
      if (usePkexec) {
        return Process.start('pkexec', [bin, 'up']);
      }
      return Process.start(bin, ['up']);
    }

    void watchOutput(Stream<List<int>> stream) {
      stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        final clean = line.trim();
        if (clean.isEmpty) return;
        _log('[tailscale] $clean');
        final lower = clean.toLowerCase();
        if (lower.contains('access denied') ||
            lower.contains('not authorized') ||
            lower.contains('--operator')) {
          needsPkexec = true;
        }
        final match = urlRegex.firstMatch(clean);
        if (match != null && !openedBrowser) {
          openedBrowser = true;
          final authUrl = match.group(0)!;
          _log('Membuka halaman login Tailscale di browser...');
          unawaited(_openUrlInBrowser(authUrl));
        }
      });
    }

    var proc = await spawnUp(false);
    _tailscaleAuthProc = proc;
    watchOutput(proc.stdout);
    watchOutput(proc.stderr);

    // Wait briefly to detect Linux permission denial requiring pkexec
    final firstExit = await proc.exitCode
        .timeout(const Duration(seconds: 3), onTimeout: () => -999);
    if (firstExit != -999 && firstExit != 0 && !Platform.isWindows && needsPkexec) {
      _log('Meminta izin sistem untuk mengaktifkan Tailscale...');
      proc = await spawnUp(true);
      _tailscaleAuthProc = proc;
      watchOutput(proc.stdout);
      watchOutput(proc.stderr);
    }

    // Poll until user finishes login in browser (up to 120 seconds)
    final deadline = DateTime.now().add(const Duration(seconds: 120));
    while (DateTime.now().isBefore(deadline)) {
      if (status != HostStatus.starting) {
        throw Exception('Login Tailscale dibatalkan.');
      }
      final ip = await _detectTailscaleIp();
      if (ip != null) {
        _tailscaleAuthProc?.kill();
        _tailscaleAuthProc = null;
        tailscaleIp = ip;
        tailscaleState = TailscaleState.loggedIn;
        notifyListeners();
        return ip;
      }
      await Future.delayed(const Duration(milliseconds: 1500));
    }

    _tailscaleAuthProc?.kill();
    _tailscaleAuthProc = null;
    throw Exception(
      'Waktu login Tailscale habis. Selesaikan login di browser lalu klik Mulai Server lagi.',
    );
  }

  Future<String?> _detectTailscaleIp() async {
    final candidates = <String>[
      if (Platform.isWindows) r'C:\Program Files\Tailscale\tailscale.exe',
      'tailscale',
      '/usr/bin/tailscale',
      '/usr/local/bin/tailscale',
    ];
    for (final bin in candidates) {
      if (bin.contains(Platform.pathSeparator) && !File(bin).existsSync()) {
        continue;
      }
      try {
        final res = await Process.run(bin, ['ip', '-4'])
            .timeout(const Duration(seconds: 4));
        if (res.exitCode == 0) {
          final lines = res.stdout.toString().split(RegExp(r'\r?\n'));
          for (final line in lines) {
            final ip = line.trim();
            if (_isTailscaleIp(ip)) return ip;
          }
        }
      } catch (_) {}
    }
    // Fallback: inspect active network interfaces for Tailscale CGNAT IPv4 range
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (_isTailscaleIp(addr.address)) return addr.address;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> startServer() async {
    if (isBusy) return;
    final root = _findRepoRoot();
    if (root == null) {
      status = HostStatus.error;
      errorCode = 'UD-E101';
      errorMessage =
          'Komponen aplikasi tidak lengkap. Silakan pasang ulang UntouchDesk Host. (Kode: UD-E101)';
      _log('ERROR [UD-E101]: Repo root (host-rust/signaling-server) not found.');
      notifyListeners();
      return;
    }

    status = HostStatus.starting;
    errorMessage = null;
    errorCode = null;
    qrRawJson = null;
    lastPairedDevice = null;
    notifyListeners();

    try {
      String signalingUrl;
      final clientSigUrls = <String>[];
      final hostSigUrls = <String>[];

      // Always keep local signaling server alive on port 8787 so LAN / Tailscale
      // work instantaneously without going through external relays.
      await _startLocalSignaling(root);
      final lanIp = await _detectLanIp();
      hostSigUrls.add('ws://127.0.0.1:8787/ws');

      if (connectionMode == ConnectionMode.tailscale) {
        final tsIp = await _ensureTailscaleConnected();
        signalingUrl = 'ws://$tsIp:8787/ws';
        clientSigUrls.add(signalingUrl);
        if (lanIp != null && lanIp != tsIp) {
          clientSigUrls.add('ws://$lanIp:8787/ws');
        }
        final fallbackWorker = normalizeWorkerWsUrl(workerUrl);
        if (fallbackWorker.isNotEmpty) {
          if (!clientSigUrls.contains(fallbackWorker)) {
            clientSigUrls.add(fallbackWorker);
          }
          if (!hostSigUrls.contains(fallbackWorker)) {
            hostSigUrls.add(fallbackWorker);
          }
        }
        _log('Mode Tailscale aktif (jalur privat langsung diutamakan).');
      } else if (connectionMode == ConnectionMode.tunnel) {
        if (lanIp != null) {
          clientSigUrls.add('ws://$lanIp:8787/ws');
        }
        final normalized = normalizeWorkerWsUrl(workerUrl);
        if (normalized.isEmpty) {
          errorCode = 'UD-E105';
          throw Exception(
            'Alamat layanan internet belum tersedia. (Kode: UD-E105)',
          );
        }
        workerUrl = normalized;
        await savePrefs();
        signalingUrl = normalized;
        if (!clientSigUrls.contains(normalized)) clientSigUrls.add(normalized);
        if (!hostSigUrls.contains(normalized)) hostSigUrls.add(normalized);
        _log('Jalur ganda aktif: LAN lokal (prioritas) + internet terenkripsi E2E.');
      } else {
        // LAN WiFi mode: still attach Worker as fallback so phone & PC keep
        // knowing each other even if switched back to Internet later!
        if (lanIp != null) {
          clientSigUrls.add('ws://$lanIp:8787/ws');
        }
        signalingUrl = 'ws://${lanIp ?? '127.0.0.1'}:8787/ws';
        final fallbackWorker = normalizeWorkerWsUrl(workerUrl);
        if (fallbackWorker.isNotEmpty) {
          if (!clientSigUrls.contains(fallbackWorker)) {
            clientSigUrls.add(fallbackWorker);
          }
          if (!hostSigUrls.contains(fallbackWorker)) {
            hostSigUrls.add(fallbackWorker);
          }
        }
        _log('Mode LAN WiFi aktif (identitas tetap tersimpan untuk jalur lain).');
      }

      activeSignalingUrl = signalingUrl;
      await _startRustHost(
        root,
        signalingUrl,
        clientSigUrls: clientSigUrls,
        hostSigUrls: hostSigUrls,
      );
      status = HostStatus.running;
      notifyListeners();
    } catch (e) {
      _log('ERROR: $e');
      final raw = e.toString().replaceFirst('Exception: ', '');
      errorCode ??= _classifyErrorCode(raw);
      errorMessage = _friendlyErrorMessage(errorCode!, raw);
      status = HostStatus.error;
      await stopServer(keepError: true);
    }
  }

  String _classifyErrorCode(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('ud-e104') || lower.contains('tailscale belum terpasang')) {
      return 'UD-E104';
    }
    if (lower.contains('ud-e103') || lower.contains('tailscale')) {
      return 'UD-E103';
    }
    if (lower.contains('ud-e105') || lower.contains('url server')) {
      return 'UD-E105';
    }
    if (lower.contains('ud-e102') ||
        lower.contains('signaling') ||
        lower.contains('port 8787')) {
      return 'UD-E102';
    }
    return 'UD-E199';
  }

  String _friendlyErrorMessage(String code, String raw) =>
      strings.errorMessage(code);

  Future<bool> _isSignalingHealthy() async {
    HttpClient? client;
    try {
      client = HttpClient()..connectionTimeout = const Duration(milliseconds: 600);
      final req = await client.getUrl(Uri.parse('http://127.0.0.1:8787/health'));
      final res = await req.close().timeout(const Duration(milliseconds: 800));
      if (res.statusCode != 200) return false;
      final body = await res.transform(utf8.decoder).join();
      return body.contains('"ok":true');
    } catch (_) {
      return false;
    } finally {
      client?.close(force: true);
    }
  }

  Future<void> _startLocalSignaling(String root) async {
    if (await _isSignalingHealthy()) {
      _log('Signaling server lokal sudah aktif di port 8787.');
      return;
    }

    final sigDir = p.join(root, 'signaling-server');
    final nodeBin = await _resolveTool('node') ?? 'node';
    _log('Menyalakan signaling server lokal (port 8787)...');
    bool exitedEarly = false;
    int? earlyCode;

    final proc = await Process.start(
      nodeBin,
      ['server.mjs'],
      workingDirectory: sigDir,
    );
    _signalProc = proc;
    _pipeLogs('signal', proc);

    unawaited(proc.exitCode.then((code) {
      if (_signalProc == proc) {
        exitedEarly = true;
        earlyCode = code;
        _signalProc = null;
        if (isBusy) {
          _log('[signal] Signaling server berhenti (exit=$code)');
        }
      }
    }));

    // Wait until /health actually answers 200 OK before opening tunnel!
    final deadline = DateTime.now().add(const Duration(seconds: 6));
    while (DateTime.now().isBefore(deadline)) {
      if (exitedEarly) {
        throw Exception(
          'Signaling server gagal dijalankan (exit=$earlyCode). Cek tab Log untuk detail.',
        );
      }
      if (await _isSignalingHealthy()) {
        _log('Signaling server lokal siap di http://127.0.0.1:8787');
        return;
      }
      await Future.delayed(const Duration(milliseconds: 200));
    }

    throw Exception('Timeout menunggu signaling server di port 8787 siap.');
  }

  Future<void> _startRustHost(
    String root,
    String signalingUrl, {
    List<String> clientSigUrls = const [],
    List<String> hostSigUrls = const [],
  }) async {
    final exeName = Platform.isWindows ? 'untouchdesk-engine.exe' : 'untouchdesk-engine';
    final releaseBin = File(p.join(root, 'host-rust', 'target', 'release', exeName));
    final debugBin = File(p.join(root, 'host-rust', 'target', 'debug', exeName));

    final hostArgs = <String>[
      '--signaling',
      signalingUrl,
      for (final u in clientSigUrls) ...['--client-signaling', u],
      for (final u in hostSigUrls) ...['--host-signaling', u],
      '--width',
      '$width',
      '--height',
      '$height',
      '--fps',
      '$fps',
      '--bitrate',
      '$bitrateKbps',
      '--json-events',
      if (turnUrl.trim().isNotEmpty) ...['--turn-url', turnUrl.trim()],
      if (turnUser.trim().isNotEmpty) ...['--turn-user', turnUser.trim()],
      if (turnPass.trim().isNotEmpty) ...['--turn-pass', turnPass.trim()],
    ];

    if (releaseBin.existsSync()) {
      _log('Menjalankan host-rust (release binary)...');
      _hostProc = await Process.start(releaseBin.path, hostArgs);
    } else if (debugBin.existsSync()) {
      _log('Menjalankan host-rust (debug binary)...');
      _hostProc = await Process.start(debugBin.path, hostArgs);
    } else {
      _log('Menjalankan host-rust via cargo run...');
      final cargo = await _resolveCargo();
      _hostProc = await Process.start(
        cargo,
        ['run', '--', ...hostArgs],
        workingDirectory: p.join(root, 'host-rust'),
      );
    }

    _hostProc!.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(_onHostStdoutLine);
    _hostProc!.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) => _log('[host] $line'));

    unawaited(_hostProc!.exitCode.then((code) {
      if (status != HostStatus.stopped && status != HostStatus.error) {
        _log('Host process berhenti (exit=$code)');
        errorCode = code == 0 ? null : 'UD-E106';
        errorMessage = code == 0 ? null : _friendlyErrorMessage('UD-E106', '');
        status = code == 0 ? HostStatus.stopped : HostStatus.error;
        qrRawJson = null;
        notifyListeners();
      }
    }));
  }

  Future<String> _resolveCargo() async {
    final home = Platform.environment['HOME'];
    if (!Platform.isWindows && home != null) {
      final candidate = File(p.join(home, '.cargo', 'bin', 'cargo'));
      if (candidate.existsSync()) return candidate.path;
    }
    return 'cargo';
  }

  void _onHostStdoutLine(String line) {
    final trimmed = line.trim();
    if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
      try {
        final map = jsonDecode(trimmed) as Map<String, dynamic>;
        final event = map['event'] as String?;
        if (event == 'qr') {
          final qrCode = map['qr_code'] as String?;
          if (qrCode != null && qrCode.isNotEmpty) {
            qrRawJson = qrCode;
            hostId = map['host_id'] as String?;
            hostName = map['host_name'] as String?;
            _log('QR pairing siap untuk di-scan.');
            notifyListeners();
          }
          return;
        }
        if (event == 'paired') {
          lastPairedDevice =
              (map['device_name'] as String?) ?? (map['device_id'] as String?);
          status = HostStatus.paired;
          _log('HP terhubung & tersimpan: $lastPairedDevice');
          unawaited(loadTrustedDevices());
          notifyListeners();
          return;
        }
      } catch (_) {}
    }
    _log('[host] $trimmed');
  }

  void _pipeLogs(String tag, Process proc) {
    proc.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((l) => _log('[$tag] $l'));
    proc.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((l) => _log('[$tag] $l'));
  }

  Future<void> refreshQr() async {
    if (!isBusy) return;
    await stopServer();
    await startServer();
  }

  Future<void> stopServer({bool keepError = false}) async {
    final host = _hostProc;
    final signal = _signalProc;
    _hostProc = null;
    _signalProc = null;

    host?.kill(ProcessSignal.sigterm);
    signal?.kill(ProcessSignal.sigterm);

    qrRawJson = null;
    activeSignalingUrl = null;
    if (!keepError) {
      status = HostStatus.stopped;
      errorMessage = null;
      errorCode = null;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _tailscaleAuthProc?.kill();
    _tailscaleAuthProc = null;
    _hostProc?.kill();
    _signalProc?.kill();
    super.dispose();
  }
}

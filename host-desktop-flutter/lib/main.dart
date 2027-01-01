import 'dart:io';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'app_version.dart';
import 'services/host_manager.dart';
import 'services/host_strings.dart';
import 'widgets/flag_icon.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RemotePcHostApp());
}

class RemotePcHostApp extends StatefulWidget {
  final bool autoInit;

  const RemotePcHostApp({super.key, this.autoInit = true});

  @override
  State<RemotePcHostApp> createState() => _RemotePcHostAppState();
}

class _RemotePcHostAppState extends State<RemotePcHostApp> {
  final HostManager _mgr = HostManager();

  @override
  void initState() {
    super.initState();
    _mgr.addListener(_onManagerChanged);
    if (widget.autoInit) {
      _mgr.init();
    }
  }

  void _onManagerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _mgr.removeListener(_onManagerChanged);
    _mgr.dispose();
    super.dispose();
  }

  ThemeData _buildLightTheme() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: const Color(0xFFF5F5F5),
      canvasColor: const Color(0xFFF5F5F5),
      colorScheme: const ColorScheme.light(
        primary: Color(0xFF111111),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFEAEAEA),
        onPrimaryContainer: Color(0xFF111111),
        secondary: Color(0xFF404040),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFE5E5E5),
        onSecondaryContainer: Color(0xFF111111),
        surface: Color(0xFFFFFFFF),
        onSurface: Color(0xFF111111),
        surfaceContainerHigh: Color(0xFFF0F0F0),
        outline: Color(0xFFD4D4D4),
        error: Color(0xFFDC2626),
        onError: Color(0xFFFFFFFF),
        errorContainer: Color(0xFFFEE2E2),
        onErrorContainer: Color(0xFF7F1D1D),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFF5F5F5),
        foregroundColor: Color(0xFF111111),
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: const Color(0xFFFFFFFF),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFFE0E0E0), width: 1),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? const Color(0xFFFFFFFF)
                : const Color(0xFF737373)),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? const Color(0xFF111111)
                : const Color(0xFFE5E5E5)),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? const Color(0xFF111111)
                : const Color(0xFFA3A3A3)),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: Color(0xFF111111),
        inactiveTrackColor: Color(0xFFD4D4D4),
        thumbColor: Color(0xFF111111),
        overlayColor: Color(0x22111111),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? const Color(0xFF111111)
                  : Colors.transparent),
          foregroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? const Color(0xFFFFFFFF)
                  : const Color(0xFF262626)),
          side: const WidgetStatePropertyAll(
            BorderSide(color: Color(0xFFD4D4D4)),
          ),
        ),
      ),
    );
  }

  ThemeData _buildDarkTheme() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF0A0A0A),
      canvasColor: const Color(0xFF0A0A0A),
      colorScheme: const ColorScheme.dark(
        primary: Color(0xFFFFFFFF),
        onPrimary: Color(0xFF000000),
        primaryContainer: Color(0xFF222222),
        onPrimaryContainer: Color(0xFFFFFFFF),
        secondary: Color(0xFFD4D4D4),
        onSecondary: Color(0xFF000000),
        secondaryContainer: Color(0xFF262626),
        onSecondaryContainer: Color(0xFFFFFFFF),
        surface: Color(0xFF141414),
        onSurface: Color(0xFFF5F5F5),
        surfaceContainerHigh: Color(0xFF1C1C1C),
        outline: Color(0xFF2E2E2E),
        error: Color(0xFFEF4444),
        onError: Color(0xFFFFFFFF),
        errorContainer: Color(0xFF3B1515),
        onErrorContainer: Color(0xFFFECACA),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF0A0A0A),
        foregroundColor: Color(0xFFFFFFFF),
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: const Color(0xFF141414),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFF262626), width: 1),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? const Color(0xFF000000)
                : const Color(0xFFA3A3A3)),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? const Color(0xFFFFFFFF)
                : const Color(0xFF262626)),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? const Color(0xFFFFFFFF)
                : const Color(0xFF404040)),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: Color(0xFFFFFFFF),
        inactiveTrackColor: Color(0xFF2E2E2E),
        thumbColor: Color(0xFFFFFFFF),
        overlayColor: Color(0x22FFFFFF),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? const Color(0xFFFFFFFF)
                  : Colors.transparent),
          foregroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? const Color(0xFF000000)
                  : const Color(0xFFD4D4D4)),
          side: const WidgetStatePropertyAll(
            BorderSide(color: Color(0xFF333333)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UntouchDesk Host',
      debugShowCheckedModeBanner: false,
      themeMode: _mgr.themeMode,
      theme: _buildLightTheme(),
      darkTheme: _buildDarkTheme(),
      home: HostDashboardPage(manager: _mgr),
    );
  }
}

class HostDashboardPage extends StatefulWidget {
  final HostManager manager;

  const HostDashboardPage({super.key, required this.manager});

  @override
  State<HostDashboardPage> createState() => _HostDashboardPageState();
}

class _HostDashboardPageState extends State<HostDashboardPage> {
  static const _windowChannel = MethodChannel('dev.remotepc/window');

  HostManager get _mgr => widget.manager;
  HostStrings get _s => _mgr.strings;
  bool _savingLog = false;
  bool _autoMinimizeOnPair = true;
  bool _windowEdgesSquare = false;
  ThemeMode? _lastSyncedTheme;
  HostStatus _prevStatus = HostStatus.stopped;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _mgr.addListener(_onChanged);
    if (Platform.isLinux) {
      _windowChannel.setMethodCallHandler((call) async {
        if (call.method == 'windowEdgesSquare' && call.arguments is bool) {
          final square = call.arguments as bool;
          if (mounted && _windowEdgesSquare != square) {
            setState(() => _windowEdgesSquare = square);
          }
        }
      });
      _syncNativeWindowTheme();
    }
    _lifecycle = AppLifecycleListener(
      onExitRequested: () async {
        await _mgr.stopServer();
        return AppExitResponse.exit;
      },
    );
  }

  Future<void> _syncNativeWindowTheme() async {
    if (!Platform.isLinux) return;
    if (_lastSyncedTheme == _mgr.themeMode) return;
    _lastSyncedTheme = _mgr.themeMode;
    try {
      await _windowChannel.invokeMethod<void>('setTheme', _mgr.themeMode.name);
    } catch (_) {}
  }

  void _onChanged() {
    if (_autoMinimizeOnPair &&
        _prevStatus != HostStatus.paired &&
        _mgr.status == HostStatus.paired) {
      _minimizeWindow();
    }
    _prevStatus = _mgr.status;
    _syncNativeWindowTheme();
    if (mounted) setState(() {});
  }

  Future<void> _minimizeWindow() async {
    try {
      await _windowChannel.invokeMethod<void>('minimize');
    } catch (_) {}
  }

  Future<void> _saveDiagnosticLog() async {
    if (_savingLog) return;
    setState(() => _savingLog = true);
    try {
      final path = await _mgr.saveDiagnosticLog();
      if (!mounted) return;
      if (path != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_s.logSaved(path))),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_s.logSaveFailed)),
      );
    } finally {
      if (mounted) setState(() => _savingLog = false);
    }
  }

  @override
  void dispose() {
    if (Platform.isLinux) {
      _windowChannel.setMethodCallHandler(null);
    }
    _lifecycle.dispose();
    _mgr.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 860;

    final bottomRadius =
        (Platform.isLinux && !_windowEdgesSquare) ? 12.0 : 0.0;
    final scaffold = Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: Image.asset(
                'assets/logo.png',
                width: 28,
                height: 28,
                filterQuality: FilterQuality.high,
              ),
            ),
            const SizedBox(width: 10),
            const Flexible(
              child: Text(
                'UntouchDesk Host',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 10),
            _LanguagePicker(
              language: _mgr.language,
              tooltip: _s.languageTooltip,
              onChanged: _mgr.setLanguage,
            ),
          ],
        ),
        actions: [
          _ThemeDropdown(
            themeMode: _mgr.themeMode,
            strings: _s,
            onChanged: _mgr.setThemeMode,
          ),
          const SizedBox(width: 8),
          _StatusChip(status: _mgr.status, strings: _s),
          const SizedBox(width: 8),
          IconButton(
            tooltip: _s.minimizeTooltip,
            icon: const Icon(Icons.minimize_rounded),
            onPressed: _minimizeWindow,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Expanded(
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 5, child: _buildControlPanel()),
                          const SizedBox(width: 20),
                          Expanded(flex: 4, child: _buildQrPanel()),
                        ],
                      )
                    : ListView(
                        children: [
                          _buildQrPanel(),
                          const SizedBox(height: 16),
                          _buildControlPanel(),
                        ],
                      ),
              ),
              const SizedBox(height: 14),
              _buildStatusFooter(),
              const SizedBox(height: 8),
              Text(
                'UntouchDesk Host v${AppVersion.current}',
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.45),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (bottomRadius == 0) return scaffold;
    return ClipRRect(
      borderRadius: BorderRadius.vertical(
        bottom: Radius.circular(bottomRadius),
      ),
      child: scaffold,
    );
  }

  Widget _buildControlPanel() {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _s.readyTitle(_mgr.hostName, _mgr.hostId),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 6),
              Text(
                _s.readySubtitle,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),

              if (_mgr.errorCode != null || _mgr.errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _mgr.errorCode != null
                        ? _s.errorMessage(_mgr.errorCode!)
                        : _mgr.errorMessage!,
                    style: TextStyle(color: scheme.onErrorContainer),
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // Primary Start / Stop CTA
              SizedBox(
                height: 50,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        _mgr.isBusy ? scheme.error : scheme.primary,
                    foregroundColor:
                        _mgr.isBusy ? scheme.onError : scheme.onPrimary,
                  ),
                  onPressed: _mgr.status == HostStatus.starting
                      ? null
                      : (_mgr.isBusy ? _mgr.stopServer : _mgr.startServer),
                  icon: Icon(
                    _mgr.isBusy
                        ? Icons.stop_rounded
                        : Icons.play_arrow_rounded,
                  ),
                  label: Text(
                    _mgr.status == HostStatus.starting
                        ? _s.startingServer
                        : (_mgr.isBusy ? _s.stopServer : _s.startServer),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Connection Mode
              Text(
                _s.connectionPath,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              SegmentedButton<ConnectionMode>(
                segments: [
                  ButtonSegment(
                    value: ConnectionMode.lan,
                    label: Text(_s.modeLan),
                    icon: const Icon(Icons.wifi_rounded),
                  ),
                  ButtonSegment(
                    value: ConnectionMode.tunnel,
                    label: Text(_s.modeInternet),
                    icon: const Icon(Icons.public_rounded),
                  ),
                  ButtonSegment(
                    value: ConnectionMode.tailscale,
                    label: Text(_s.modeTailscale),
                    icon: const Icon(Icons.vpn_lock_rounded),
                  ),
                ],
                selected: {_mgr.connectionMode},
                onSelectionChanged: _mgr.isBusy
                    ? null
                    : (set) {
                        final next = set.first;
                        setState(() => _mgr.connectionMode = next);
                        if (next == ConnectionMode.tailscale) {
                          _mgr.refreshTailscaleStatus();
                        }
                      },
              ),
              if (_mgr.connectionMode == ConnectionMode.tailscale) ...[
                const SizedBox(height: 10),
                _buildTailscaleStatusRow(context),
              ],
              const SizedBox(height: 16),

              // Video Quality Options
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(_s.autoMinimizeTitle),
                subtitle: Text(_s.autoMinimizeSubtitle),
                value: _autoMinimizeOnPair,
                onChanged: (v) => setState(() => _autoMinimizeOnPair = v),
              ),
              const SizedBox(height: 8),
              Text(
                _s.qualityTitle,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in VideoQualityPreset.values)
                    ChoiceChip(
                      showCheckmark: false,
                      label: Text(
                        switch (preset) {
                          VideoQualityPreset.saver => _s.presetSaver,
                          VideoQualityPreset.balanced => _s.presetBalanced,
                          VideoQualityPreset.sharp => _s.presetSharp,
                          VideoQualityPreset.custom => _s.presetCustom,
                        },
                      ),
                      selected: _mgr.qualityPreset == preset,
                      onSelected: _mgr.isBusy
                          ? null
                          : (_) => _mgr.setQualityPreset(preset),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _s.qualityHint(
                  _mgr.qualityPreset,
                  _mgr.bitrateKbps,
                  _mgr.fps,
                ),
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              if (_mgr.qualityPreset == VideoQualityPreset.custom) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_s.bitrateLabel(_mgr.bitrateKbps)),
                          Slider(
                            min: 800,
                            max: 6000,
                            divisions: 13,
                            value: _mgr.bitrateKbps.toDouble().clamp(800, 6000),
                            onChanged: _mgr.isBusy
                                ? null
                                : (v) => _mgr.setCustomVideo(bitrate: v.round()),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    DropdownButton<int>(
                      value: _mgr.fps,
                      items: const [
                        DropdownMenuItem(value: 24, child: Text('24 FPS')),
                        DropdownMenuItem(value: 30, child: Text('30 FPS')),
                        DropdownMenuItem(value: 60, child: Text('60 FPS')),
                      ],
                      onChanged: _mgr.isBusy
                          ? null
                          : (v) => _mgr.setCustomVideo(nextFps: v ?? 30),
                    ),
                  ],
                ),
                Text(
                  _s.customBitrateNote,
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const Divider(height: 28),

              // Trusted Devices
              Row(
                children: [
                  Text(
                    _s.trustedDevicesTitle(_mgr.trustedDevices.length),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: _s.reloadTooltip,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    onPressed: _mgr.loadTrustedDevices,
                  ),
                ],
              ),
              if (_mgr.trustedDevices.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    _s.noTrustedDevices,
                    style: TextStyle(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.55),
                      fontSize: 13,
                    ),
                  ),
                )
              else
                for (final dev in _mgr.trustedDevices)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.smartphone_rounded),
                    title: Text(dev.deviceName),
                    subtitle: Text(dev.deviceId),
                    trailing: TextButton(
                      onPressed: () => _mgr.revokeDevice(dev.deviceId),
                      child: Text(_s.revoke),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQrPanel() {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              _s.scanQrTitle,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              _mgr.activeSignalingUrl == null
                  ? _s.serverInactive
                  : switch (_mgr.connectionMode) {
                      ConnectionMode.lan => _s.pathLanActive,
                      ConnectionMode.tunnel => _s.pathInternetActive,
                      ConnectionMode.tailscale => _s.pathTailscaleActive,
                    },
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.onSurface.withValues(alpha: 0.6),
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 20),
            if (_mgr.qrRawJson != null)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: scheme.outline),
                ),
                child: QrImageView(
                  data: _mgr.qrRawJson!,
                  version: QrVersions.auto,
                  size: 240,
                ),
              )
            else
              Container(
                width: 240,
                height: 240,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.onSurface.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: scheme.outline),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.qr_code_2_rounded,
                      size: 72,
                      color: scheme.onSurface.withValues(alpha: 0.3),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _s.qrPlaceholder,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: scheme.onSurface.withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            if (_mgr.lastPairedDevice != null)
              Chip(
                avatar: const Icon(Icons.check_circle_rounded, color: Colors.greenAccent, size: 18),
                label: Text(_s.connectedTo(_mgr.lastPairedDevice!)),
              ),
            const SizedBox(height: 12),
            if (_mgr.qrRawJson != null)
              OutlinedButton.icon(
                onPressed: _mgr.refreshQr,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(_s.refreshQr),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusFooter() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outline),
      ),
      child: Row(
        children: [
          Icon(
            _mgr.status == HostStatus.error
                ? Icons.error_outline_rounded
                : (_mgr.status == HostStatus.paired
                    ? Icons.check_circle_outline_rounded
                    : Icons.info_outline_rounded),
            size: 18,
            color: _mgr.status == HostStatus.error
                ? scheme.error
                : scheme.onSurface.withValues(alpha: 0.72),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _mgr.statusSummary,
              style: TextStyle(
                color: scheme.onSurface.withValues(alpha: 0.75),
                fontSize: 13,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            onPressed: _savingLog ? null : _saveDiagnosticLog,
            icon: const Icon(Icons.download_rounded, size: 16),
            label: Text(_savingLog ? _s.savingLog : _s.saveLog),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              side: BorderSide(color: scheme.outline),
            ),
          ),
        ],
      ),
    );
  }
  Widget _buildTailscaleStatusRow(BuildContext context) {
    final (IconData icon, String label, bool loggedIn) =
        switch (_mgr.tailscaleState) {
      TailscaleState.loggedIn => (
          Icons.check_circle_outline_rounded,
          _s.tsLoggedIn(_mgr.tailscaleIp),
          true,
        ),
      TailscaleState.loggedOut => (
          Icons.radio_button_unchecked_rounded,
          _s.tsLoggedOut,
          false,
        ),
      TailscaleState.notInstalled => (
          Icons.download_outlined,
          _s.tsNotInstalled,
          false,
        ),
      TailscaleState.checking || TailscaleState.unknown => (
          Icons.sync_rounded,
          _s.tsChecking,
          false,
        ),
    };

    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: loggedIn
              ? scheme.onSurface.withValues(alpha: 0.38)
              : scheme.outline,
        ),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            size: 16,
            color: loggedIn
                ? scheme.onSurface
                : scheme.onSurface.withValues(alpha: 0.6),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: loggedIn
                        ? scheme.onSurface
                        : scheme.onSurface.withValues(alpha: 0.7),
                  ),
            ),
          ),
          IconButton(
            tooltip: _s.tsRefreshTooltip,
            visualDensity: VisualDensity.compact,
            iconSize: 16,
            onPressed: _mgr.refreshTailscaleStatus,
            icon: Icon(
              Icons.refresh_rounded,
              color: scheme.onSurface.withValues(alpha: 0.7),
            ),
          ),
          if (loggedIn && !_mgr.isBusy)
            TextButton(
              onPressed: _mgr.logoutTailscale,
              style: TextButton.styleFrom(
                foregroundColor: scheme.onSurface.withValues(alpha: 0.75),
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: Text(_s.tsLogout),
            ),
        ],
      ),
    );
  }
}

class _LanguagePicker extends StatelessWidget {
  final AppLanguage language;
  final String tooltip;
  final ValueChanged<AppLanguage> onChanged;

  const _LanguagePicker({
    required this.language,
    required this.tooltip,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopupMenuButton<AppLanguage>(
      tooltip: tooltip,
      initialValue: language,
      onSelected: onChanged,
      offset: const Offset(0, 38),
      itemBuilder: (context) => [
        PopupMenuItem(
          value: AppLanguage.en,
          child: Row(
            children: [
              const FlagIcon(language: AppLanguage.en),
              const SizedBox(width: 10),
              const Expanded(child: Text('English')),
              if (language == AppLanguage.en)
                Icon(Icons.check_rounded, size: 16, color: scheme.onSurface),
            ],
          ),
        ),
        PopupMenuItem(
          value: AppLanguage.id,
          child: Row(
            children: [
              const FlagIcon(language: AppLanguage.id),
              const SizedBox(width: 10),
              const Expanded(child: Text('Indonesia')),
              if (language == AppLanguage.id)
                Icon(Icons.check_rounded, size: 16, color: scheme.onSurface),
            ],
          ),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: scheme.onSurface.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: scheme.outline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.language_rounded,
              size: 16,
              color: scheme.onSurface.withValues(alpha: 0.8),
            ),
            const SizedBox(width: 6),
            FlagIcon(language: language, width: 18, height: 12),
          ],
        ),
      ),
    );
  }
}

class _ThemeDropdown extends StatelessWidget {
  final ThemeMode themeMode;
  final HostStrings strings;
  final ValueChanged<ThemeMode> onChanged;

  const _ThemeDropdown({
    required this.themeMode,
    required this.strings,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (IconData icon, String label) = switch (themeMode) {
      ThemeMode.dark => (Icons.dark_mode_rounded, strings.themeDark),
      ThemeMode.light => (Icons.light_mode_rounded, strings.themeLight),
      ThemeMode.system => (Icons.brightness_auto_rounded, strings.themeSystem),
    };

    return PopupMenuButton<ThemeMode>(
      tooltip: strings.themeTooltip,
      initialValue: themeMode,
      onSelected: onChanged,
      offset: const Offset(0, 38),
      itemBuilder: (context) => [
        PopupMenuItem(
          value: ThemeMode.system,
          child: Row(
            children: [
              const Icon(Icons.brightness_auto_rounded, size: 18),
              const SizedBox(width: 10),
              Text(strings.themeSystem),
            ],
          ),
        ),
        PopupMenuItem(
          value: ThemeMode.dark,
          child: Row(
            children: [
              const Icon(Icons.dark_mode_rounded, size: 18),
              const SizedBox(width: 10),
              Text(strings.themeDark),
            ],
          ),
        ),
        PopupMenuItem(
          value: ThemeMode.light,
          child: Row(
            children: [
              const Icon(Icons.light_mode_rounded, size: 18),
              const SizedBox(width: 10),
              Text(strings.themeLight),
            ],
          ),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: scheme.outline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: scheme.onSurface),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(fontSize: 13, color: scheme.onSurface),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.arrow_drop_down_rounded,
              size: 18,
              color: scheme.onSurface.withValues(alpha: 0.7),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final HostStatus status;
  final HostStrings strings;

  const _StatusChip({required this.status, required this.strings});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (label, color) = switch (status) {
      HostStatus.stopped => (
          strings.chipStopped,
          scheme.onSurface.withValues(alpha: 0.45),
        ),
      HostStatus.starting => (
          strings.chipStarting,
          scheme.onSurface.withValues(alpha: 0.8),
        ),
      HostStatus.running => (strings.chipRunning, scheme.onSurface),
      HostStatus.paired => (strings.chipPaired, Colors.greenAccent.shade400),
      HostStatus.error => (strings.chipError, scheme.error),
    };

    return Chip(
      visualDensity: VisualDensity.compact,
      avatar: Icon(Icons.circle, size: 10, color: color),
      label: Text(label),
    );
  }
}

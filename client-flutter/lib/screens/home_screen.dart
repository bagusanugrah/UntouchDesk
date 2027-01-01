import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/protocol.dart';
import '../services/app_settings_service.dart';
import '../services/storage_service.dart';
import 'qr_scan_screen.dart';
import 'remote_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  final AppSettingsService settings;

  const HomeScreen({super.key, required this.settings});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final StorageService _storage = StorageService();
  List<PairedHost> _hosts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadHosts();
  }

  Future<void> _loadHosts() async {
    final hosts = await _storage.loadHosts();
    if (!mounted) return;
    setState(() {
      _hosts = hosts;
      _loading = false;
    });
  }

  static final Uri _pcDownloadUrl =
      Uri.parse('https://github.com/bagusanugrah/UntouchDesk');

  Future<void> _openDownloadPage() async {
    final s = widget.settings.strings;
    try {
      final ok = await launchUrl(
        _pcDownloadUrl,
        mode: LaunchMode.externalApplication,
      );
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.browserOpenFailed)),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.browserOpenFailed)),
      );
    }
  }

  Future<void> _scanQr() async {
    final s = widget.settings.strings;
    final qr = await Navigator.of(context).push<QrPairingPayload>(
      MaterialPageRoute(builder: (_) => QrScanScreen(strings: s)),
    );
    if (qr == null || !mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RemoteScreen(
          storage: _storage,
          qrPayload: qr,
          showTouchEffect: widget.settings.showTouchEffect,
          strings: s,
        ),
      ),
    );
    await _loadHosts();
  }

  Future<void> _connectHost(PairedHost host) async {
    final s = widget.settings.strings;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RemoteScreen(
          storage: _storage,
          pairedHost: host,
          showTouchEffect: widget.settings.showTouchEffect,
          strings: s,
        ),
      ),
    );
    await _loadHosts();
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(
          settings: widget.settings,
        ),
      ),
    );
  }

  Future<void> _deleteHost(PairedHost host) async {
    await _storage.deleteHost(host.hostId);
    await _loadHosts();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings.strings;
    final width = MediaQuery.sizeOf(context).width;
    final maxContentWidth = width >= 840 ? 720.0 : double.infinity;

    return Scaffold(
      appBar: AppBar(
        title: const Text('UntouchDesk'),
        centerTitle: false,
        actions: [
          IconButton(
            tooltip: s.settingsTooltip,
            icon: const Icon(Icons.settings_rounded),
            onPressed: _openSettings,
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxContentWidth),
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_hosts.isEmpty) ...[
                          _HeroCard(
                            onScan: _scanQr,
                            onDownload: _openDownloadPage,
                            title: s.heroTitle,
                            body: s.heroBody,
                            scanLabel: s.scanNewPc,
                            downloadLabel: s.downloadPcApp,
                          ),
                          const SizedBox(height: 20),
                        ],
                        Text(
                          s.trustedPcsTitle,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 10),
                        Expanded(
                          child: _hosts.isEmpty
                              ? _EmptyState(message: s.emptyState)
                              : ListView.separated(
                                  padding: const EdgeInsets.only(bottom: 88),
                                  itemCount: _hosts.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (context, i) {
                                    final h = _hosts[i];
                                    return Card(
                                      child: ListTile(
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 8,
                                        ),
                                        leading: const CircleAvatar(
                                          child: Icon(Icons.computer_rounded),
                                        ),
                                        title: Text(h.hostName),
                                        subtitle: Text(
                                          '${h.hostId} • ${h.orderedUrls.length > 1 ? "LAN + Internet" : (h.signalingUrl.startsWith("ws://") ? "LAN WiFi" : "Internet")}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                              tooltip: s.deletePairingTooltip,
                                              icon: const Icon(
                                                Icons.delete_outline_rounded,
                                              ),
                                              onPressed: () => _deleteHost(h),
                                            ),
                                            const Icon(
                                              Icons.chevron_right_rounded,
                                            ),
                                          ],
                                        ),
                                        onTap: () => _connectHost(h),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
      floatingActionButton: (!_loading && _hosts.isNotEmpty)
          ? FloatingActionButton.extended(
              onPressed: _scanQr,
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: Text(s.scanQrFab),
            )
          : null,
    );
  }
}

class _HeroCard extends StatelessWidget {
  final VoidCallback onScan;
  final VoidCallback onDownload;
  final String title;
  final String body;
  final String scanLabel;
  final String downloadLabel;

  const _HeroCard({
    required this.onScan,
    required this.onDownload,
    required this.title,
    required this.body,
    required this.scanLabel,
    required this.downloadLabel,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [scheme.primaryContainer, scheme.surfaceContainerHigh],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: onScan,
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: Text(scanLabel),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onDownload,
            icon: const Icon(Icons.download_rounded),
            label: Text(downloadLabel),
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: scheme.outline),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final String message;

  const _EmptyState({required this.message});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.devices_rounded,
            size: 56,
            color: scheme.onSurface.withValues(alpha: 0.35),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

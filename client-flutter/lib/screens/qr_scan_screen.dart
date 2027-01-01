import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../models/protocol.dart';
import '../services/app_strings.dart';
import '../services/crypto_service.dart';

class QrScanScreen extends StatefulWidget {
  final AppStrings strings;

  const QrScanScreen({
    super.key,
    this.strings = const AppStrings(AppLanguage.en),
  });

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final MobileScannerController _scanner = MobileScannerController();
  final CryptoService _crypto = CryptoService();
  bool _handled = false;
  bool _decoding = false;
  String? _error;

  Future<void> _handleRaw(String raw) async {
    if (_handled || _decoding) return;
    _decoding = true;
    try {
      final map = await _crypto.openQrPayload(raw);
      final payload = QrPairingPayload.fromMap(map);
      if (!mounted) return;
      _handled = true;
      Navigator.of(context).pop(payload);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = widget.strings.scanQrInvalid;
      });
    } finally {
      _decoding = false;
    }
  }

  @override
  void dispose() {
    _scanner.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.strings.scanQrTitle),
      ),
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            MobileScanner(
              controller: _scanner,
              onDetect: (capture) {
                for (final barcode in capture.barcodes) {
                  final raw = barcode.rawValue;
                  if (raw != null && raw.isNotEmpty) {
                    _handleRaw(raw);
                    break;
                  }
                }
              },
            ),
            // Centered responsive viewfinder square
            Center(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final box = (constraints.biggest.shortestSide * 0.65)
                      .clamp(180.0, 320.0);
                  return Container(
                    width: box,
                    height: box,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.white,
                        width: 2.5,
                      ),
                    ),
                  );
                },
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 28,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  _error ?? widget.strings.scanQrHint,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _error != null ? Colors.amberAccent : Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remote_pc_client/models/protocol.dart';
import 'package:remote_pc_client/services/app_strings.dart';
import 'package:remote_pc_client/services/crypto_service.dart';
import 'package:remote_pc_client/widgets/zoom_viewport.dart';

void main() {
  test('AppStrings defaults to US English with zero Indonesian leftovers', () {
    const en = AppStrings(AppLanguage.en);
    const id = AppStrings(AppLanguage.id);
    expect(en.settingsTitle, 'Settings');
    expect(en.themeSystem, 'System');
    expect(en.touchEffectTitle, 'Touch Effect');
    expect(en.scanNewPc, 'Scan New PC QR');
    expect(en.downloadPcApp, 'Download PC App');
    expect(en.rightClick, 'Right Click');
    expect(en.scrollPadTitle, 'Swipe to Scroll');
    expect(en.sessionConnected, 'Connected');
    expect(en.zoomFit, 'Fit');
    expect(en.zoomFill, 'Fill');
    expect(en.powerRestartTitle, 'Restart PC');
    expect(en.powerShutdownTitle, 'Shut Down PC');
    expect(en.powerConfirmCancel, 'Cancel');
    expect(en.volumeTooltip, 'Volume');
    expect(en.muteTooltip, 'Mute');
    expect(en.unmuteTooltip, 'Unmute');
    expect(en.sessionLoadingScreen, 'Loading PC screen...');

    expect(id.settingsTitle, 'Pengaturan');
    expect(id.themeSystem, 'Sistem');
    expect(id.touchEffectTitle, 'Efek Sentuhan');
    expect(id.rightClick, 'Klik Kanan');
    expect(id.scrollPadTitle, 'Geser untuk Scroll');
    expect(id.zoomFit, 'Pas');
    expect(id.zoomFill, 'Penuh');
    expect(id.powerRestartTitle, 'Restart PC');
    expect(id.powerShutdownTitle, 'Matikan PC');
    expect(id.powerConfirmCancel, 'Batal');
    expect(id.volumeTooltip, 'Volume');
    expect(id.muteTooltip, 'Bisukan');
    expect(id.unmuteTooltip, 'Bunyikan');
    expect(id.sessionLoadingScreen, 'Memuat layar PC...');

    final info = HostInfo.fromJson({
      'w': 1920,
      'h': 1080,
      'os': 'linux',
      'codec': 'h264',
      'path': 'lan',
      'volume': 58,
      'muted': true,
    });
    expect(info.volume, 58);
    expect(info.muted, isTrue);
  });

  test('CryptoService decrypts Rust-encrypted QR payload vector and rejects plaintext', () async {
    final crypto = CryptoService();
    const rustVector =
        'UD1:AQIDBAUGBwgJCgsMAUDwKPFtVbOD19Djw3O61zLpwR5hvp0cEFWKgRWrZOaLzyKHIoaw0ic4RtnBRAUvvXFcPHDzjzrLH4buxqzfmIExmFBQlh0gYa2Rr1-tg8Wz7RuIcxjxfhVrFGHJBxJ6VSDiqphBmW1vhrqMVahMbVn1QHhnzkhNxV92cyMHWrqOQytlRxGOXQ8lXq9nrMA7FaNGQxYIgLN4nj_Q13GeX0iyLtEJx5AMbMNjylNaaTB-UhkjccSgH0KTLSHCvUR4yYTB1Ip4lr6-pL_PUDyIxu57a3Je4k5j13OjiUemvA';

    final map = await crypto.openQrPayload(rustVector);
    final payload = QrPairingPayload.fromMap(map);
    expect(payload.v, 1);
    expect(payload.hostId, 'abc123');
    expect(payload.hostName, 'fedora');
    expect(payload.sig, 'ws://192.168.1.9:8787/ws');
    expect(payload.pairToken, 'tok');
    expect(payload.exp, 1799999999);

    // Plaintext JSON must be rejected
    await expectLater(
      () => crypto.openQrPayload('{"v":1,"host_id":"abc123"}'),
      throwsA(isA<FormatException>()),
    );

    // Tampered ciphertext must be rejected
    final tampered =
        '${rustVector.substring(0, rustVector.length - 1)}${rustVector.endsWith('A') ? 'B' : 'A'}';
    await expectLater(
      () => crypto.openQrPayload(tampered),
      throwsA(anything),
    );
  });

  test('CryptoService roundtrip matches E2E envelope and Ed25519 signing', () async {
    final crypto = CryptoService();
    final alice = await crypto.generateIdentity('Phone');
    final bob = await crypto.generateIdentity('Laptop');

    final env = await crypto.sealEnvelope(bob.x25519PubB64, {
      't': 'pair_request',
      'device_name': alice.deviceName,
    });
    final opened = await crypto.openEnvelope(
      bob,
      ephPubB64: env.ephPub,
      nonceB64: env.nonce,
      ciphertextB64: env.ciphertext,
    );
    expect(opened['t'], 'pair_request');
    expect(opened['device_name'], 'Phone');

    final sig = await crypto.signB64(alice, 'host|dev|123|nonce');
    expect(sig.isNotEmpty, isTrue);
  });

  test('ZoomViewportController maps screen coordinates accurately across sizes', () {
    final ctrl = ZoomViewportController();

    for (final size in const [
      Size(390, 844), // Compact phone portrait
      Size(844, 390), // Landscape phone
      Size(1200, 800), // Tablet
    ]) {
      ctrl.resetZoom();
      ctrl.updateLayout(size, 16 / 9);
      final center = Offset(size.width / 2, size.height / 2);

      // Center of screen always maps to desktop (0.5, 0.5)
      final mappedCenter = ctrl.mapScreenToNormalized(center)!;
      expect(mappedCenter.dx, closeTo(0.5, 0.01));
      expect(mappedCenter.dy, closeTo(0.5, 0.01));

      // Double-tap zoom at center keeps (0.5, 0.5) at center
      ctrl.toggleDoubleTapZoom(center);
      expect(ctrl.zoom, closeTo(2.5, 0.01));
      final mappedZoomed = ctrl.mapScreenToNormalized(center)!;
      expect(mappedZoomed.dx, closeTo(0.5, 0.01));
      expect(mappedZoomed.dy, closeTo(0.5, 0.01));

      // Zoom to 4x and clamp pan properly
      ctrl.setZoom(4.0, focalPoint: center);
      final vis = ctrl.visibleNormRect;
      expect(vis.width, lessThan(1.0));
      expect(vis.height, lessThanOrEqualTo(1.0));
    }
  });
}

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:untouchdesk_host/main.dart';
import 'package:untouchdesk_host/services/applog_crypto.dart';

void main() {
  testWidgets(
      'Host dashboard defaults to US English with zero Indonesian leaks and switches to Indonesian',
      (tester) async {
    tester.view.physicalSize = const Size(1024, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const RemotePcHostApp(autoInit: false));
    expect(find.text('UntouchDesk Host'), findsOneWidget);
    expect(find.text('Start Server'), findsOneWidget);
    expect(find.text('Scan QR from Android App'), findsOneWidget);
    expect(find.text('Ready to run.'), findsOneWidget);
    expect(find.text('Save Log (.applog)'), findsOneWidget);
    expect(find.text('Connection Path'), findsOneWidget);
    expect(find.text('Stopped'), findsOneWidget);
    expect(find.text('System'), findsOneWidget);
    expect(find.text('Video Quality'), findsOneWidget);
    expect(find.text('Balanced'), findsOneWidget);
    expect(find.textContaining('v1.0.26'), findsOneWidget);

    // Zero Indonesian leftovers in default US English mode
    expect(find.text('Mulai Server'), findsNothing);
    expect(find.text('Siap dijalankan.'), findsNothing);
    expect(find.text('Simpan Log (.applog)'), findsNothing);
    expect(find.text('Jalur Koneksi'), findsNothing);
    expect(find.text('Berhenti'), findsNothing);
    expect(find.text('Kualitas Gambar'), findsNothing);

    // Open language picker and switch to Indonesia
    await tester.tap(find.byTooltip('Select language'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Indonesia'));
    await tester.pumpAndSettle();

    expect(find.text('Mulai Server'), findsOneWidget);
    expect(find.text('Siap dijalankan.'), findsOneWidget);
    expect(find.text('Simpan Log (.applog)'), findsOneWidget);
    expect(find.text('Jalur Koneksi'), findsOneWidget);
    expect(find.text('Berhenti'), findsOneWidget);
    expect(find.text('Kualitas Gambar'), findsOneWidget);
    expect(find.text('Seimbang'), findsOneWidget);

    // Expanding Custom reveals manual bitrate & FPS controls
    await tester.ensureVisible(find.text('Kustom'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kustom'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Bitrate:'), findsOneWidget);
  });

  test('AppLogCrypto encrypts asymmetrically and decrypts via applog-decrypt',
      () async {
    const sample =
        '=== UNTOUCHDESK DIAGNOSTIC LOG ===\n[11:50:00] test scale=1.25 size=1536x864\n';
    final sealed = await AppLogCrypto.seal(sample);
    expect(sealed.startsWith(AppLogCrypto.magic), isTrue);
    expect(sealed.contains('scale=1.25'), isFalse);
    expect(sealed.contains('UNTOUCHDESK'), isFalse);

    final home = Platform.environment['HOME'];
    final decryptCandidates = <File>[
      File('../tools/applog-reader/target/release/applog-decrypt'),
      if (home != null)
        File(
          '$home/Documents/Anugrah Dev/applog-reader/target/release/applog-decrypt',
        ),
    ];
    File? decryptBin;
    for (final c in decryptCandidates) {
      if (c.existsSync()) {
        decryptBin = c;
        break;
      }
    }
    final keyCandidates = home == null
        ? <File>[]
        : [
            File('$home/.config/anugrahdev/applog_private.key'),
            File('$home/.config/untouchdesk-dev/udlog_private.key'),
          ];
    File? privKey;
    for (final c in keyCandidates) {
      if (c.existsSync()) {
        privKey = c;
        break;
      }
    }

    if (decryptBin != null && decryptBin.existsSync() && privKey != null) {
      final tmp = await Directory.systemTemp.createTemp('applog_test_');
      try {
        final logFile = File('${tmp.path}/sample.applog');
        await logFile.writeAsString(sealed);
        final res = await Process.run(
          decryptBin.path,
          ['decrypt', logFile.path, privKey.path],
        );
        expect(res.exitCode, 0, reason: res.stderr.toString());
        expect(res.stdout.toString(), sample);
      } finally {
        await tmp.delete(recursive: true);
      }
    }
  });
}

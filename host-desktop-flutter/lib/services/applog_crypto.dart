import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Public-key-only encryptor for universal Anugrah Dev `.applog` files.
///
/// Only the developer's X25519 PUBLIC key is embedded here.
/// The matching private key lives exclusively on the developer's machine and
/// is never shipped with UntouchDesk Host — so not even reverse-engineering
/// the host app allows decrypting an `.applog` file.
class AppLogCrypto {
  static const String magic = 'APPLOG1:';
  static const String _developerPublicKeyB64 =
      'pceYI_M647U17X0_Zco3z7lFO4iuvakdppMeyfwWX3I';

  static final List<int> _domain = utf8.encode('anugrahdev-applog-v1');
  static final List<int> _kdfPrefix = utf8.encode('anugrahdev-applog-v1|');

  static final _x25519 = X25519();
  static final _sha256 = Sha256();
  static final _aead = Chacha20.poly1305Aead();
  static final _random = Random.secure();

  static String _b64UrlNoPad(List<int> bytes) {
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  static Uint8List _b64UrlDecode(String value) {
    final padded =
        value.padRight(value.length + (4 - value.length % 4) % 4, '=');
    return base64Url.decode(padded);
  }

  /// Encrypt plaintext diagnostic log into `APPLOG1:<base64url>` format.
  /// Compatible bit-for-bit with Anugrah Dev `applog-reader`.
  static Future<String> seal(
    String plaintext, {
    String recipientPublicKeyB64 = _developerPublicKeyB64,
  }) async {
    final recipientPub = SimplePublicKey(
      _b64UrlDecode(recipientPublicKeyB64),
      type: KeyPairType.x25519,
    );

    final ephPair = await _x25519.newKeyPair();
    final ephPub = await ephPair.extractPublicKey();
    final shared = await _x25519.sharedSecretKey(
      keyPair: ephPair,
      remotePublicKey: recipientPub,
    );

    final sharedBytes = await shared.extractBytes();
    final keyHash = await _sha256.hash(<int>[..._kdfPrefix, ...sharedBytes]);
    final secretKey = SecretKey(Uint8List.fromList(keyHash.bytes));

    final nonce = Uint8List.fromList(
      List<int>.generate(12, (_) => _random.nextInt(256)),
    );
    final clear = utf8.encode(plaintext);
    final box = await _aead.encrypt(
      clear,
      secretKey: secretKey,
      nonce: nonce,
      aad: _domain,
    );

    final combined = <int>[
      ...ephPub.bytes,
      ...nonce,
      ...box.cipherText,
      ...box.mac.bytes,
    ];
    return '$magic${_b64UrlNoPad(combined)}';
  }
}

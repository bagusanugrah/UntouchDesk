import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Base64URL without padding (matches Rust `URL_SAFE_NO_PAD`).
String b64UrlEncode(List<int> bytes) {
  return base64Url.encode(bytes).replaceAll('=', '');
}

Uint8List b64UrlDecode(String value) {
  final padded = value.padRight(value.length + (4 - value.length % 4) % 4, '=');
  return base64Url.decode(padded);
}

class DeviceIdentity {
  final String deviceId;
  final String deviceName;
  final SimpleKeyPair x25519KeyPair;
  final SimpleKeyPair ed25519KeyPair;
  final String x25519PubB64;
  final String ed25519PubB64;

  const DeviceIdentity({
    required this.deviceId,
    required this.deviceName,
    required this.x25519KeyPair,
    required this.ed25519KeyPair,
    required this.x25519PubB64,
    required this.ed25519PubB64,
  });
}

class EncryptedEnvelope {
  final String ephPub;
  final String nonce;
  final String ciphertext;

  const EncryptedEnvelope({
    required this.ephPub,
    required this.nonce,
    required this.ciphertext,
  });
}

/// Bit-for-bit compatible with `host-rust/src/crypto.rs`:
/// - X25519 ephemeral ECDH
/// - key = SHA256("remotepc-v1|" || shared_secret)
/// - ChaCha20-Poly1305 (12-byte nonce, 16-byte tag appended to ciphertext)
/// - Ed25519 signatures for persistent device authentication
class CryptoService {
  final _x25519 = X25519();
  final _ed25519 = Ed25519();
  final _sha256 = Sha256();
  final _aead = Chacha20.poly1305Aead();
  final _random = Random.secure();

  Future<Uint8List> _deriveKey(List<int> sharedSecret) async {
    final input = <int>[...utf8.encode('remotepc-v1|'), ...sharedSecret];
    final hash = await _sha256.hash(input);
    return Uint8List.fromList(hash.bytes);
  }

  Future<DeviceIdentity> generateIdentity(String deviceName) async {
    final xPair = await _x25519.newKeyPair();
    final edPair = await _ed25519.newKeyPair();
    final xPub = await xPair.extractPublicKey();
    final edPub = await edPair.extractPublicKey();

    final idHash = await _sha256.hash(edPub.bytes);
    final deviceId =
        'dev_${idHash.bytes.take(6).map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';

    return DeviceIdentity(
      deviceId: deviceId,
      deviceName: deviceName,
      x25519KeyPair: xPair,
      ed25519KeyPair: edPair,
      x25519PubB64: b64UrlEncode(xPub.bytes),
      ed25519PubB64: b64UrlEncode(edPub.bytes),
    );
  }

  Future<DeviceIdentity> restoreIdentity({
    required String deviceId,
    required String deviceName,
    required String xSecretB64,
    required String edSeedB64,
  }) async {
    final xPair = await _x25519.newKeyPairFromSeed(b64UrlDecode(xSecretB64));
    final edPair = await _ed25519.newKeyPairFromSeed(b64UrlDecode(edSeedB64));
    final xPub = await xPair.extractPublicKey();
    final edPub = await edPair.extractPublicKey();

    return DeviceIdentity(
      deviceId: deviceId,
      deviceName: deviceName,
      x25519KeyPair: xPair,
      ed25519KeyPair: edPair,
      x25519PubB64: b64UrlEncode(xPub.bytes),
      ed25519PubB64: b64UrlEncode(edPub.bytes),
    );
  }

  Future<EncryptedEnvelope> sealEnvelope(
    String recipientX25519PubB64,
    Map<String, dynamic> payload,
  ) async {
    final ephPair = await _x25519.newKeyPair();
    final ephPub = await ephPair.extractPublicKey();
    final recipientPub = SimplePublicKey(
      b64UrlDecode(recipientX25519PubB64),
      type: KeyPairType.x25519,
    );

    final shared = await _x25519.sharedSecretKey(
      keyPair: ephPair,
      remotePublicKey: recipientPub,
    );
    final keyBytes = await _deriveKey(await shared.extractBytes());
    final secretKey = SecretKey(keyBytes);

    final nonce = Uint8List.fromList(
      List<int>.generate(12, (_) => _random.nextInt(256)),
    );
    final plaintext = utf8.encode(jsonEncode(payload));
    final box = await _aead.encrypt(
      plaintext,
      secretKey: secretKey,
      nonce: nonce,
    );

    final combined = <int>[...box.cipherText, ...box.mac.bytes];
    return EncryptedEnvelope(
      ephPub: b64UrlEncode(ephPub.bytes),
      nonce: b64UrlEncode(nonce),
      ciphertext: b64UrlEncode(combined),
    );
  }

  Future<Map<String, dynamic>> openEnvelope(
    DeviceIdentity myIdentity, {
    required String ephPubB64,
    required String nonceB64,
    required String ciphertextB64,
  }) async {
    final ephPub = SimplePublicKey(
      b64UrlDecode(ephPubB64),
      type: KeyPairType.x25519,
    );
    final shared = await _x25519.sharedSecretKey(
      keyPair: myIdentity.x25519KeyPair,
      remotePublicKey: ephPub,
    );
    final keyBytes = await _deriveKey(await shared.extractBytes());
    final secretKey = SecretKey(keyBytes);

    final nonce = b64UrlDecode(nonceB64);
    final combined = b64UrlDecode(ciphertextB64);
    if (combined.length < 16) {
      throw const FormatException('Ciphertext too short');
    }

    final cipherBytes = combined.sublist(0, combined.length - 16);
    final tagBytes = combined.sublist(combined.length - 16);

    final clear = await _aead.decrypt(
      SecretBox(cipherBytes, nonce: nonce, mac: Mac(tagBytes)),
      secretKey: secretKey,
    );
    return jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
  }

  static const String qrPrefix = 'UD1:';
  static final Uint8List _qrAad = Uint8List.fromList(utf8.encode('untouchdesk-qr-v1'));
  static const List<int> _qrMaskA = [
    0x55, 0x9E, 0x2A, 0xC1, 0x74, 0x3B, 0xF0, 0x8D,
    0x16, 0xA8, 0x62, 0xD9, 0x4F, 0x07, 0xE3, 0x91,
    0x2C, 0xB5, 0x7A, 0x48, 0xD3, 0x0E, 0x6F, 0xA4,
    0x97, 0x1D, 0x58, 0xC6, 0x32, 0xEB, 0x80, 0x41,
  ];
  static const List<int> _qrMaskB = [
    0x3A, 0xF1, 0x49, 0x82, 0x1C, 0x6D, 0xA7, 0xE5,
    0x73, 0x20, 0x98, 0x4E, 0xB6, 0x51, 0x0C, 0xDF,
    0x84, 0x63, 0x2F, 0xB9, 0x15, 0x78, 0xCA, 0x3E,
    0x52, 0xE0, 0x9B, 0x44, 0x71, 0x1A, 0xD8, 0x67,
  ];

  Future<SecretKey> _deriveQrKey() async {
    final seed = Uint8List(32);
    for (var i = 0; i < 32; i++) {
      seed[i] = _qrMaskA[i] ^ _qrMaskB[i];
    }
    final hash = await _sha256.hash(seed);
    return SecretKey(Uint8List.fromList(hash.bytes));
  }

  /// Decrypt an opaque `UD1:<base64url>` QR pairing code produced by
  /// `host-rust/src/crypto.rs::seal_qr_payload`. Rejects plaintext JSON.
  Future<Map<String, dynamic>> openQrPayload(String qrRaw) async {
    final trimmed = qrRaw.trim();
    if (!trimmed.startsWith(qrPrefix)) {
      throw const FormatException('Invalid QR format');
    }
    final encoded = trimmed.substring(qrPrefix.length);
    final combined = b64UrlDecode(encoded);
    if (combined.length < 12 + 16) {
      throw const FormatException('QR payload too short');
    }

    final nonce = combined.sublist(0, 12);
    final cipherAndTag = combined.sublist(12);
    final cipherBytes = cipherAndTag.sublist(0, cipherAndTag.length - 16);
    final tagBytes = cipherAndTag.sublist(cipherAndTag.length - 16);

    final secretKey = await _deriveQrKey();
    final clear = await _aead.decrypt(
      SecretBox(cipherBytes, nonce: nonce, mac: Mac(tagBytes)),
      secretKey: secretKey,
      aad: _qrAad,
    );
    return jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
  }

  Future<String> signB64(DeviceIdentity identity, String message) async {
    final sig = await _ed25519.sign(
      utf8.encode(message),
      keyPair: identity.ed25519KeyPair,
    );
    return b64UrlEncode(sig.bytes);
  }

  String randomNonceB64([int length = 16]) {
    final bytes = List<int>.generate(length, (_) => _random.nextInt(256));
    return b64UrlEncode(bytes);
  }
}

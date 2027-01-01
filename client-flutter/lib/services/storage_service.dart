import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/protocol.dart';
import 'crypto_service.dart';

class StorageService {
  static const _identityKey = 'remotepc_device_identity_v1';
  static const _hostsKey = 'remotepc_paired_hosts_v1';

  final FlutterSecureStorage _secure = const FlutterSecureStorage();
  final CryptoService _crypto = CryptoService();

  Future<DeviceIdentity> loadOrCreateIdentity() async {
    final raw = await _secure.read(key: _identityKey);
    if (raw != null) {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return _crypto.restoreIdentity(
        deviceId: map['device_id'] as String,
        deviceName: map['device_name'] as String,
        xSecretB64: map['x25519_secret'] as String,
        edSeedB64: map['ed25519_seed'] as String,
      );
    }

    final deviceName = Platform.isAndroid ? 'Android Phone' : 'Client Device';
    final id = await _crypto.generateIdentity(deviceName);
    final xPrivate = await id.x25519KeyPair.extractPrivateKeyBytes();
    final edPrivate = await id.ed25519KeyPair.extractPrivateKeyBytes();

    await _secure.write(
      key: _identityKey,
      value: jsonEncode({
        'device_id': id.deviceId,
        'device_name': id.deviceName,
        'x25519_secret': b64UrlEncode(xPrivate),
        'ed25519_seed': b64UrlEncode(edPrivate),
      }),
    );
    return id;
  }

  Future<List<PairedHost>> loadHosts() async {
    final raw = await _secure.read(key: _hostsKey);
    if (raw == null) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => PairedHost.fromJson(e as Map<String, dynamic>))
        .toList()
      ..sort((a, b) => b.pairedAtMs.compareTo(a.pairedAtMs));
  }

  Future<void> saveHost(PairedHost host) async {
    final hosts = await loadHosts();
    hosts.removeWhere((h) => h.hostId == host.hostId);
    hosts.insert(0, host);
    await _secure.write(
      key: _hostsKey,
      value: jsonEncode(hosts.map((h) => h.toJson()).toList()),
    );
  }

  Future<void> deleteHost(String hostId) async {
    final hosts = await loadHosts();
    hosts.removeWhere((h) => h.hostId == hostId);
    await _secure.write(
      key: _hostsKey,
      value: jsonEncode(hosts.map((h) => h.toJson()).toList()),
    );
  }
}

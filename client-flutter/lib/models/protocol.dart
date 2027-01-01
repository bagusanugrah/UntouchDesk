class QrPairingPayload {
  final int v;
  final String sig;
  final List<String> sigUrls;
  final String hostId;
  final String hostName;
  final String hostX25519Pub;
  final String hostEd25519Pub;
  final String pairToken;
  final int exp;

  const QrPairingPayload({
    required this.v,
    required this.sig,
    this.sigUrls = const [],
    required this.hostId,
    required this.hostName,
    required this.hostX25519Pub,
    required this.hostEd25519Pub,
    required this.pairToken,
    required this.exp,
  });

  List<String> get orderedUrls {
    final list = <String>[];
    for (final u in [...sigUrls, sig]) {
      if (u.isNotEmpty && !list.contains(u)) list.add(u);
    }
    return list;
  }

  factory QrPairingPayload.fromMap(Map<String, dynamic> map) {
    final sig = map['sig'] as String;
    final rawUrls = (map['sig_urls'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList() ??
        [sig];
    return QrPairingPayload(
      v: (map['v'] as num?)?.toInt() ?? 1,
      sig: sig,
      sigUrls: rawUrls,
      hostId: map['host_id'] as String,
      hostName: (map['host_name'] as String?) ?? 'PC',
      hostX25519Pub: map['host_x25519_pub'] as String,
      hostEd25519Pub: map['host_ed25519_pub'] as String,
      pairToken: map['pair_token'] as String,
      exp: (map['exp'] as num?)?.toInt() ?? 0,
    );
  }
}

class PairedHost {
  final String hostId;
  final String hostName;
  final String signalingUrl;
  final List<String> signalingUrls;
  final String hostX25519Pub;
  final String hostEd25519Pub;
  final int pairedAtMs;

  const PairedHost({
    required this.hostId,
    required this.hostName,
    required this.signalingUrl,
    this.signalingUrls = const [],
    required this.hostX25519Pub,
    required this.hostEd25519Pub,
    required this.pairedAtMs,
  });

  /// Priority list: local LAN URL(s) first, then internet Worker fallback.
  List<String> get orderedUrls {
    final list = <String>[];
    final combined = [...signalingUrls, signalingUrl];
    for (final u in combined) {
      if (u.startsWith('ws://') && u.isNotEmpty && !list.contains(u)) {
        list.add(u);
      }
    }
    for (final u in combined) {
      if (u.isNotEmpty && !list.contains(u)) {
        list.add(u);
      }
    }
    return list;
  }

  Map<String, dynamic> toJson() => {
        'host_id': hostId,
        'host_name': hostName,
        'signaling_url': signalingUrl,
        'signaling_urls': orderedUrls,
        'host_x25519_pub': hostX25519Pub,
        'host_ed25519_pub': hostEd25519Pub,
        'paired_at_ms': pairedAtMs,
      };

  factory PairedHost.fromJson(Map<String, dynamic> map) {
    final sig = map['signaling_url'] as String;
    final rawUrls = (map['signaling_urls'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList() ??
        [sig];
    return PairedHost(
      hostId: map['host_id'] as String,
      hostName: (map['host_name'] as String?) ?? 'PC',
      signalingUrl: sig,
      signalingUrls: rawUrls,
      hostX25519Pub: map['host_x25519_pub'] as String,
      hostEd25519Pub: map['host_ed25519_pub'] as String,
      pairedAtMs: (map['paired_at_ms'] as num?)?.toInt() ?? 0,
    );
  }
}

class HostInfo {
  final int width;
  final int height;
  final String os;
  final String codec;
  final String path;
  final bool zoomBoost;
  final int? volume;
  final bool muted;

  const HostInfo({
    this.width = 1920,
    this.height = 1080,
    this.os = 'linux',
    this.codec = 'h264',
    this.path = 'auto',
    this.zoomBoost = false,
    this.volume,
    this.muted = false,
  });

  double get aspectRatio => height > 0 ? width / height : 16 / 9;

  factory HostInfo.fromJson(Map<String, dynamic> map) => HostInfo(
        width: (map['w'] as num?)?.toInt() ?? 1920,
        height: (map['h'] as num?)?.toInt() ?? 1080,
        os: (map['os'] as String?) ?? 'linux',
        codec: (map['codec'] as String?) ?? 'h264',
        path: (map['path'] as String?) ?? 'auto',
        zoomBoost: (map['zoom_boost'] as bool?) ?? false,
        volume: (map['volume'] as num?)?.toInt(),
        muted: (map['muted'] as bool?) ?? false,
      );
}

enum SessionPhase {
  idle,
  connecting,
  pairing,
  connected,
  roaming,
  failed,
}

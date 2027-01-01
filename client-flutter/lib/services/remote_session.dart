import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../models/protocol.dart';
import 'app_strings.dart';
import 'crypto_service.dart';
import 'storage_service.dart';

/// Manages E2E signaling, WebRTC media/DataChannels, fast heartbeat,
/// automatic network-switch detection (`connectivity_plus`), and seamless
/// `ICE Restart` without re-scanning QR or kicking the user out.
class RemoteSession extends ChangeNotifier {
  final StorageService storage;
  final AppStrings strings;
  final CryptoService crypto = CryptoService();

  final RTCVideoRenderer remoteRenderer = RTCVideoRenderer();

  SessionPhase phase = SessionPhase.idle;
  late String statusMessage = strings.sessionPreparing;
  String activePath = 'auto'; // LAN (host) | P2P (srflx) | Relay (relay)
  int rttMs = 0;
  HostInfo hostInfo = const HostInfo();
  bool hasVideoFrame = false;
  bool videoLoadSlow = false;

  DeviceIdentity? _identity;
  PairedHost? _host;
  String? _pendingPairToken;
  String? _sessionId;
  bool _disposed = false;
  bool _iceRestartInFlight = false;
  bool _wantReconnect = true;
  int _reconnectAttempt = 0;
  int _lastPongMs = 0;
  int _lastHeartbeatRestartMs = 0;

  WebSocketChannel? _ws;
  StreamSubscription? _wsSub;
  StreamSubscription<List<ConnectivityResult>>? _connSub;
  Timer? _heartbeatTimer;
  Timer? _wsReconnectTimer;
  Timer? _statsTimer;
  Timer? _videoWaitTimer;
  Timer? _firstFramePollTimer;

  RTCPeerConnection? _pc;
  RTCDataChannel? _dcFast;
  RTCDataChannel? _dcReliable;
  List<RTCIceCandidate> _pendingIce = [];
  bool _remoteDescSet = false;
  List<ConnectivityResult> _lastConnectivity = const [];

  RemoteSession({
    required this.storage,
    this.strings = const AppStrings(AppLanguage.en),
  });

  PairedHost? get host => _host;

  /// `true` when connecting from Home screen (forces a fresh PeerSession on host).
  /// `false` during WiFi/cellular roaming (reuses existing session for ICE Restart).
  bool _wantFreshSession = true;

  int _sigUrlIndex = 0;
  Timer? _sigAttemptTimer;

  Future<void> startWithQr(QrPairingPayload qr) async {
    _host = PairedHost(
      hostId: qr.hostId,
      hostName: qr.hostName,
      signalingUrl: qr.sig,
      signalingUrls: qr.orderedUrls,
      hostX25519Pub: qr.hostX25519Pub,
      hostEd25519Pub: qr.hostEd25519Pub,
      pairedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    _pendingPairToken = qr.pairToken;
    _wantFreshSession = true;
    _sigUrlIndex = 0;
    await _boot(SessionPhase.pairing, strings.sessionPairing(qr.hostName));
  }

  Future<void> startWithPairedHost(PairedHost host) async {
    _host = host;
    _pendingPairToken = null;
    _wantFreshSession = true;
    _sigUrlIndex = 0;
    await _boot(SessionPhase.connecting, strings.sessionConnectingHost(host.hostName));
  }

  Future<void> _boot(SessionPhase initialPhase, String msg) async {
    await remoteRenderer.initialize();
    remoteRenderer.onFirstFrameRendered = _markVideoReady;
    remoteRenderer.onResize = () {
      if (remoteRenderer.videoWidth > 0 && remoteRenderer.videoHeight > 0) {
        _markVideoReady();
      }
    };
    _identity = await storage.loadOrCreateIdentity();
    _wantReconnect = true;
    _setPhase(initialPhase, msg);

    _listenConnectivity();
    _connectSignaling();
    _startHeartbeat();
    _startStatsLoop();
  }

  void _listenConnectivity() {
    _connSub?.cancel();
    _connSub = Connectivity().onConnectivityChanged.listen((results) {
      if (_disposed) return;
      final changed = _lastConnectivity.isNotEmpty &&
          !listEquals(_lastConnectivity, results);
      _lastConnectivity = results;

      if (!changed) return;
      if (results.contains(ConnectivityResult.none) && results.length == 1) {
        _setPhase(SessionPhase.roaming, 'Jaringan terputus, menunggu sinyal...');
        return;
      }

      // Always re-probe from priority 0 (LAN -> Tailscale -> Internet) on network switch.
      debugPrint('Network changed -> $results; triggering seamless ICE restart');
      if (phase == SessionPhase.connected || phase == SessionPhase.roaming) {
        _setPhase(SessionPhase.roaming, strings.sessionNetworkSwitch);
      }
      _sigUrlIndex = 0;
      _reconnectAttempt = 0;
      _connectSignaling(forceReplace: true);
      unawaited(triggerIceRestart());
    });
  }

  void _connectSignaling({bool forceReplace = false}) {
    final host = _host;
    final id = _identity;
    if (_disposed || host == null || id == null || !_wantReconnect) return;

    if (!forceReplace && _ws != null) return;
    _sigAttemptTimer?.cancel();
    _wsSub?.cancel();
    _ws?.sink.close();
    _ws = null;

    final urls = host.orderedUrls;
    if (urls.isEmpty) {
      _setPhase(SessionPhase.failed, 'Tidak ada jalur koneksi tersimpan.');
      return;
    }
    final activeUrl = urls[_sigUrlIndex % urls.length];
    final isLocalLan = activeUrl.startsWith('ws://');
    final isTailscale = isLocalLan &&
        RegExp(r'^ws://100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.').hasMatch(activeUrl);

    final sep = activeUrl.contains('?') ? '&' : '?';
    final uri = Uri.parse(
      '$activeUrl${sep}host_id=${host.hostId}&peer_id=${id.deviceId}',
    );

    try {
      if (phase == SessionPhase.pairing || phase == SessionPhase.connecting) {
        _setPhase(
          phase,
          isTailscale
              ? 'Mencoba jalur Tailscale langsung...'
              : (isLocalLan
                  ? 'Mencoba jalur LAN WiFi langsung...'
                  : 'Menghubungi jalur internet...'),
        );
      }
      final channel = WebSocketChannel.connect(uri);
      _ws = channel;

      // Fast failover: LAN 2.2s, Tailscale 3.5s, Internet 7s
      _sigAttemptTimer = Timer(
        Duration(milliseconds: isTailscale ? 3500 : (isLocalLan ? 2200 : 7000)),
        () {
          if (_disposed || _ws != channel) return;
          if (urls.length > 1) {
            debugPrint('Signaling timeout on $activeUrl; switching to next path');
            _advanceSignalingPath();
          }
        },
      );

      unawaited(channel.ready.catchError((Object err) {
        debugPrint('Signaling handshake failed on $activeUrl: $err');
        if (!_disposed && _ws == channel) {
          if (urls.length > 1) {
            _advanceSignalingPath();
          } else if (phase == SessionPhase.pairing ||
              phase == SessionPhase.connecting) {
            _setPhase(
              phase,
              strings.sessionConnectFailed(err),
            );
          }
        }
      }));

      _wsSub = channel.stream.listen(
        (raw) {
          if (_disposed || _ws != channel) return;
          unawaited(_onSignalingMessage(raw as String));
        },
        onError: (Object err) {
          if (_disposed || _ws != channel) return;
          debugPrint('Signaling error on $activeUrl: $err');
          _scheduleSignalingReconnect(nextPath: urls.length > 1);
        },
        onDone: () {
          if (_disposed || _ws != channel) return;
          debugPrint('Signaling closed (code=${channel.closeCode})');
          _scheduleSignalingReconnect(nextPath: urls.length > 1);
        },
      );
    } catch (err) {
      debugPrint('Signaling connect threw: $err');
      _scheduleSignalingReconnect(nextPath: urls.length > 1);
    }
  }

  void _advanceSignalingPath() {
    _sigAttemptTimer?.cancel();
    _sigUrlIndex++;
    _connectSignaling(forceReplace: true);
  }

  void _scheduleSignalingReconnect({bool nextPath = false}) {
    if (_disposed || !_wantReconnect) return;
    _sigAttemptTimer?.cancel();
    _ws = null;
    if (nextPath) _sigUrlIndex++;
    _wsReconnectTimer?.cancel();
    final delayMs = nextPath ? 250 : ((1 << _reconnectAttempt).clamp(1, 10) * 1000);
    if (!nextPath) _reconnectAttempt = (_reconnectAttempt + 1).clamp(0, 4);
    _wsReconnectTimer = Timer(Duration(milliseconds: delayMs), () {
      if (!_disposed && _wantReconnect) {
        _connectSignaling(forceReplace: true);
      }
    });
  }

  Future<void> _onSignalingMessage(String raw) async {
    final host = _host;
    final id = _identity;
    if (_disposed || host == null || id == null) return;

    Map<String, dynamic> wire;
    try {
      wire = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return;
    }

    final type = wire['type'] as String?;
    if (type == 'joined') {
      _sigAttemptTimer?.cancel();
      _reconnectAttempt = 0;
      final peers = (wire['peers'] as List<dynamic>?) ?? [];
      if (!peers.contains('host') &&
          (phase == SessionPhase.pairing || phase == SessionPhase.connecting)) {
        _setPhase(phase, strings.sessionWaitingHost(host.hostName));
        return;
      }
      await _sendAuthOrPair();
      return;
    }

    if (type == 'peer_joined' && wire['peer_id'] == 'host') {
      if (phase == SessionPhase.pairing || phase == SessionPhase.connecting || phase == SessionPhase.roaming) {
        await _sendAuthOrPair();
      }
      return;
    }

    if (type == 'peer_offline') {
      if (phase == SessionPhase.connecting || phase == SessionPhase.pairing) {
        _setPhase(SessionPhase.roaming, strings.sessionWaitingPcOnline);
      }
      return;
    }

    if (type == 'relay') {
      final from = wire['from'] as String?;
      if (from != 'host') return;
      try {
        final msg = await crypto.openEnvelope(
          id,
          ephPubB64: wire['eph_pub'] as String,
          nonceB64: wire['nonce'] as String,
          ciphertextB64: wire['ciphertext'] as String,
        );
        await _handleSignalPayload(msg);
      } catch (err) {
        debugPrint('Envelope decrypt failed: $err');
        if (phase == SessionPhase.pairing || phase == SessionPhase.connecting) {
          _setPhase(SessionPhase.failed, strings.sessionDecryptFailed(err));
        }
      }
    }
  }

  Future<void> _sendAuthOrPair() async {
    final host = _host;
    final id = _identity;
    if (host == null || id == null) return;

    if (_pendingPairToken != null) {
      _setPhase(SessionPhase.pairing, strings.sessionSendingPair(host.hostName));
      try {
        await _sendEncrypted({
          't': 'pair_request',
          'pair_token': _pendingPairToken,
          'device_id': id.deviceId,
          'device_name': id.deviceName,
          'device_x25519_pub': id.x25519PubB64,
          'device_ed25519_pub': id.ed25519PubB64,
        });
      } catch (err) {
        _setPhase(SessionPhase.failed, strings.sessionEncryptFailed(err));
      }
    } else {
      if (phase == SessionPhase.connecting) {
        _setPhase(SessionPhase.connecting, strings.sessionVerifyingKey);
      }
      final ts = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final nonce = crypto.randomNonceB64(16);
      final sigMsg = '${host.hostId}|${id.deviceId}|$ts|$nonce';
      final sig = await crypto.signB64(id, sigMsg);
      await _sendEncrypted({
        't': 'auth_hello',
        'device_id': id.deviceId,
        'ts': ts,
        'client_nonce': nonce,
        'sig': sig,
        'fresh': _wantFreshSession,
      });
    }
  }

  Future<void> _handleSignalPayload(Map<String, dynamic> msg) async {
    final host = _host;
    if (host == null) return;
    final t = msg['t'] as String?;

    switch (t) {
      case 'pair_ack':
        if (msg['ok'] != true) {
          _setPhase(
            SessionPhase.failed,
            (msg['error'] as String?) ?? strings.sessionPairingRejected,
          );
          return;
        }
        _pendingPairToken = null;
        _wantFreshSession = false;
        await storage.saveHost(host);
        _sessionId = msg['session_id'] as String;
        await _setupPeerConnection(
          (msg['ice_servers'] as List<dynamic>?) ?? [],
        );
        await _sendOffer(iceRestart: false);
        break;

      case 'auth_ok':
        final newSid = msg['session_id'] as String;
        final isSameSession =
            !_wantFreshSession && _sessionId == newSid && _pc != null;
        _wantFreshSession = false;
        _sessionId = newSid;
        if (isSameSession) {
          await _sendOffer(iceRestart: true);
        } else {
          await _setupPeerConnection(
            (msg['ice_servers'] as List<dynamic>?) ?? [],
          );
          await _sendOffer(iceRestart: false);
        }
        break;

      case 'auth_denied':
        _setPhase(
          SessionPhase.failed,
          strings.sessionAccessRevoked,
        );
        break;

      case 'rtc_answer':
        if (msg['session_id'] != _sessionId || _pc == null) return;
        final sdp = msg['sdp'] as String;
        await _pc!.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
        _remoteDescSet = true;
        for (final c in _pendingIce) {
          await _pc!.addCandidate(c);
        }
        _pendingIce.clear();
        _iceRestartInFlight = false;
        break;

      case 'ice_candidate':
        if (msg['session_id'] != _sessionId || _pc == null) return;
        final candidate = RTCIceCandidate(
          msg['candidate'] as String,
          msg['sdp_mid'] as String?,
          (msg['sdp_mline_index'] as num?)?.toInt(),
        );
        if (_remoteDescSet) {
          await _pc!.addCandidate(candidate);
        } else {
          _pendingIce.add(candidate);
        }
        break;
    }
  }

  Future<void> _setupPeerConnection(List<dynamic> rawIceServers) async {
    await _pc?.close();
    _remoteDescSet = false;
    _pendingIce = [];

    final iceServers = rawIceServers
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    final pc = await createPeerConnection({
      'iceServers': iceServers.isEmpty
          ? [
              {
                'urls': [
                  'stun:stun.cloudflare.com:3478',
                  'stun:stun.l.google.com:19302',
                ]
              }
            ]
          : iceServers,
      'sdpSemantics': 'unified-plan',
    });

    pc.onIceCandidate = (RTCIceCandidate candidate) {
      final sid = _sessionId;
      if (sid == null || candidate.candidate == null) return;
      unawaited(_sendEncrypted({
        't': 'ice_candidate',
        'session_id': sid,
        'candidate': candidate.candidate,
        'sdp_mid': candidate.sdpMid,
        'sdp_mline_index': candidate.sdpMLineIndex,
      }));
    };

    pc.onConnectionState = (RTCPeerConnectionState state) {
      if (_disposed) return;
      debugPrint('WebRTC connectionState -> $state');
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _lastPongMs = DateTime.now().millisecondsSinceEpoch;
        _setPhase(SessionPhase.connected, strings.sessionConnected);
        unawaited(_refreshSelectedPath());
      } else if (state ==
              RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        _setPhase(SessionPhase.roaming, strings.sessionNetworkSwitch);
        _sigUrlIndex = 0;
        _reconnectAttempt = 0;
        _connectSignaling(forceReplace: true);
        unawaited(triggerIceRestart());
      }
    };

    pc.onTrack = (RTCTrackEvent event) {
      if (event.track.kind == 'video' && event.streams.isNotEmpty) {
        remoteRenderer.srcObject = event.streams.first;
        _startFirstFrameWatcher();
        notifyListeners();
      }
    };

    // Receive H.264 desktop video track from laptop host
    await pc.addTransceiver(
      kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
      init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
    );

    // Dual DataChannels: fast unordered cursor + reliable actions/keys
    final fastInit = RTCDataChannelInit()
      ..ordered = false
      ..maxRetransmits = 0;
    final reliableInit = RTCDataChannelInit()..ordered = true;

    _dcFast = await pc.createDataChannel('ctrl-fast', fastInit);
    _dcReliable = await pc.createDataChannel('ctrl-reliable', reliableInit);

    _dcFast?.onMessage = (msg) => _onControlMessage(msg.text);
    _dcReliable?.onMessage = (msg) => _onControlMessage(msg.text);

    _pc = pc;
  }

  Future<void> _sendOffer({required bool iceRestart}) async {
    final pc = _pc;
    final sid = _sessionId;
    if (pc == null || sid == null) return;
    _remoteDescSet = false;
    final offer = await pc.createOffer(
      iceRestart ? {'iceRestart': true} : {},
    );
    await pc.setLocalDescription(offer);
    await _sendEncrypted({
      't': 'rtc_offer',
      'session_id': sid,
      'sdp': offer.sdp,
      'ice_restart': iceRestart,
    });
  }

  /// Manually or automatically restarts ICE to switch to the best path
  /// after WiFi/cellular handover without closing the active session.
  Future<void> triggerIceRestart() async {
    if (_disposed || _pc == null || _sessionId == null || _iceRestartInFlight) {
      return;
    }
    _iceRestartInFlight = true;
    try {
      await _sendOffer(iceRestart: true);
    } catch (err) {
      debugPrint('ICE restart failed: $err');
    } finally {
      Future.delayed(const Duration(seconds: 3), () {
        _iceRestartInFlight = false;
      });
    }
  }

  Future<void> _sendEncrypted(Map<String, dynamic> payload) async {
    final host = _host;
    final id = _identity;
    final ws = _ws;
    if (host == null || id == null || ws == null) return;

    final env = await crypto.sealEnvelope(host.hostX25519Pub, payload);
    ws.sink.add(jsonEncode({
      'type': 'relay',
      'v': 1,
      'host_id': host.hostId,
      'from': id.deviceId,
      'to': 'host',
      'eph_pub': env.ephPub,
      'nonce': env.nonce,
      'ciphertext': env.ciphertext,
    }));
  }

  void _onControlMessage(String raw) {
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final t = map['t'] as String?;
      if (t == 'pong') {
        final ts = (map['ts'] as num?)?.toInt() ?? 0;
        final now = DateTime.now().millisecondsSinceEpoch;
        _lastPongMs = now;
        _lastHeartbeatRestartMs = 0;
        rttMs = (now - ts).clamp(0, 9999);
        // Clear roaming banner immediately when healthy pongs resume!
        if (phase == SessionPhase.roaming) {
          phase = SessionPhase.connected;
          statusMessage = strings.sessionConnected;
          unawaited(_refreshSelectedPath());
        }
        notifyListeners();
      } else if (t == 'host_info') {
        hostInfo = HostInfo.fromJson(map);
        notifyListeners();
      }
    } catch (_) {}
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed) return;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (_dcFast?.state == RTCDataChannelState.RTCDataChannelOpen) {
        sendFast({'t': 'ping', 'ts': now});
        if (_lastPongMs > 0 && now - _lastPongMs > 10000) {
          if (phase != SessionPhase.roaming) {
            _setPhase(SessionPhase.roaming, strings.sessionSlowRoaming);
          }
          if (now - _lastHeartbeatRestartMs > 10000) {
            _lastHeartbeatRestartMs = now;
            unawaited(triggerIceRestart());
          }
        }
      }
    });
  }

  void _markVideoReady() {
    if (_disposed || hasVideoFrame) return;
    hasVideoFrame = true;
    videoLoadSlow = false;
    _videoWaitTimer?.cancel();
    _firstFramePollTimer?.cancel();
    notifyListeners();
  }

  void _startFirstFrameWatcher() {
    if (hasVideoFrame) return;
    _videoWaitTimer?.cancel();
    _videoWaitTimer = Timer(const Duration(seconds: 7), () {
      if (!_disposed && !hasVideoFrame) {
        videoLoadSlow = true;
        notifyListeners();
      }
    });

    _firstFramePollTimer?.cancel();
    _firstFramePollTimer = Timer.periodic(
      const Duration(milliseconds: 400),
      (_) async {
        if (_disposed || hasVideoFrame) {
          _firstFramePollTimer?.cancel();
          return;
        }
        if (remoteRenderer.videoWidth > 0 && remoteRenderer.videoHeight > 0) {
          _markVideoReady();
          return;
        }
        final pc = _pc;
        if (pc == null) return;
        try {
          final stats = await pc.getStats();
          for (final report in stats) {
            if (report.type == 'inbound-rtp' &&
                report.values['kind'] == 'video') {
              final decoded =
                  (report.values['framesDecoded'] as num?)?.toInt() ?? 0;
              if (decoded > 0) {
                _markVideoReady();
                return;
              }
            }
          }
        } catch (_) {}
      },
    );
  }

  void _startStatsLoop() {
    _statsTimer?.cancel();
    _videoWaitTimer?.cancel();
    _firstFramePollTimer?.cancel();
    _statsTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_disposed && phase == SessionPhase.connected) {
        unawaited(_refreshSelectedPath());
      }
    });
  }

  Future<void> _refreshSelectedPath() async {
    final pc = _pc;
    if (pc == null) return;
    try {
      final stats = await pc.getStats();
      String? localId;
      for (final report in stats) {
        if (report.type == 'candidate-pair' &&
            report.values['state'] == 'succeeded' &&
            report.values['nominated'] == true) {
          localId = report.values['localCandidateId'] as String?;
          break;
        }
      }
      if (localId == null) return;
      for (final report in stats) {
        if (report.id == localId) {
          final kind = report.values['candidateType'] as String? ?? 'auto';
          final label = switch (kind) {
            'host' => 'LAN',
            'srflx' => 'P2P',
            'prflx' => 'P2P',
            'relay' => 'Relay',
            _ => 'Auto',
          };
          if (label != activePath) {
            activePath = label;
            notifyListeners();
          }
          break;
        }
      }
    } catch (_) {}
  }

  void sendFast(Map<String, dynamic> msg) {
    final dc = _dcFast;
    if (dc?.state == RTCDataChannelState.RTCDataChannelOpen) {
      dc!.send(RTCDataChannelMessage(jsonEncode(msg)));
    }
  }

  void sendReliable(Map<String, dynamic> msg) {
    final dc = _dcReliable;
    if (dc?.state == RTCDataChannelState.RTCDataChannelOpen) {
      dc!.send(RTCDataChannelMessage(jsonEncode(msg)));
    }
  }

  void sendMouseMoveRel(double dx, double dy) =>
      sendFast({'t': 'mm_rel', 'dx': dx, 'dy': dy});

  void sendMouseMoveAbs(double nx, double ny) => sendFast({
        't': 'mm_abs',
        'x': nx.clamp(0.0, 1.0),
        'y': ny.clamp(0.0, 1.0),
      });

  void sendScroll(double dx, double dy) =>
      sendFast({'t': 'scr', 'dx': dx, 'dy': dy});

  void sendMouseClick(String btn, {bool doubleClick = false}) {
    sendReliable({'t': 'mb', 'btn': btn, 'down': true});
    sendReliable({'t': 'mb', 'btn': btn, 'down': false});
    if (doubleClick) {
      sendReliable({'t': 'mb', 'btn': btn, 'down': true});
      sendReliable({'t': 'mb', 'btn': btn, 'down': false});
    }
  }

  void sendMouseButton(String btn, bool down) =>
      sendReliable({'t': 'mb', 'btn': btn, 'down': down});

  void sendKey(String code, {bool down = true, List<String> mods = const []}) =>
      sendReliable({'t': 'key', 'code': code, 'down': down, 'mods': mods});

  void sendKeyTap(String code, {List<String> mods = const []}) {
    sendKey(code, down: true, mods: mods);
    sendKey(code, down: false, mods: mods);
  }

  void sendText(String text) {
    if (text.isNotEmpty) {
      sendReliable({'t': 'text', 's': text});
    }
  }

  void sendViewportHint({
    required double zoom,
    required double vw,
    required double vh,
    required double dpr,
  }) =>
      sendReliable({
        't': 'view',
        'zoom': zoom,
        'vw': vw,
        'vh': vh,
        'dpr': dpr,
      });

  void sendPowerAction(String act, {int? val}) => sendReliable({
        't': 'pwr',
        'act': act,
        'val': ?val,
      });

  void _setPhase(SessionPhase next, String message) {
    phase = next;
    statusMessage = message;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _wantReconnect = false;
    _heartbeatTimer?.cancel();
    _sigAttemptTimer?.cancel();
    _wsReconnectTimer?.cancel();
    _statsTimer?.cancel();
    _videoWaitTimer?.cancel();
    _firstFramePollTimer?.cancel();
    _connSub?.cancel();
    _wsSub?.cancel();
    _ws?.sink.close();
    _dcFast?.close();
    _dcReliable?.close();
    _pc?.close();
    remoteRenderer.dispose();
    super.dispose();
  }
}

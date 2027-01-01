import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models/protocol.dart';
import '../services/app_strings.dart';
import '../services/remote_session.dart';
import '../services/storage_service.dart';
import '../widgets/zoom_viewport.dart';

class RemoteScreen extends StatefulWidget {
  final StorageService storage;
  final QrPairingPayload? qrPayload;
  final PairedHost? pairedHost;
  final bool showTouchEffect;
  final AppStrings strings;

  const RemoteScreen({
    super.key,
    required this.storage,
    this.qrPayload,
    this.pairedHost,
    this.showTouchEffect = true,
    this.strings = const AppStrings(AppLanguage.en),
  });

  @override
  State<RemoteScreen> createState() => _RemoteScreenState();
}

class _RemoteScreenState extends State<RemoteScreen> {
  late final RemoteSession _session;
  final ZoomViewportController _zoomCtrl = ZoomViewportController();
  final TextEditingController _textCtrl = TextEditingController();
  final FocusNode _kbFocus = FocusNode();

  static const Duration _dockAutoHideDelay = Duration(seconds: 4);
  static const MethodChannel _orientationChannel =
      MethodChannel('com.bagusanugrah.untouchdesk/orientation');
  static const String _kbSentinel = ' ';

  ControlMode _mode = ControlMode.touch;
  bool _showControls = true;
  bool _showZoomBar = false;
  bool _showVolumeBar = false;
  bool _showScrollPad = false;
  bool _liveKbOpen = false;
  double _volume = 50;
  bool _muted = false;
  bool _draggingVolume = false;
  int _lastVolumeSentMs = 0;
  int _lastVolumeSentVal = -1;
  String _lastLiveText = _kbSentinel;
  bool _ctrl = false;
  bool _alt = false;
  bool _shift = false;
  bool _win = false;
  Timer? _dockHideTimer;
  Orientation? _lastOrientation;
  double? _pullStartY;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    // Use native Android SCREEN_ORIENTATION_SENSOR directly (do NOT call
    // SystemChrome.setPreferredOrientations here, which overrides it back to USER!).
    _orientationChannel.invokeMethod<void>('enableSensor').catchError((_) {});
    _kbFocus.addListener(_onLiveKbFocusChanged);
    _session = RemoteSession(
      storage: widget.storage,
      strings: widget.strings,
    );
    _session.addListener(_onSessionChange);

    if (widget.qrPayload != null) {
      _session.startWithQr(widget.qrPayload!);
    } else if (widget.pairedHost != null) {
      _session.startWithPairedHost(widget.pairedHost!);
    }
  }

  void _onLiveKbFocusChanged() {
    final focused = _kbFocus.hasFocus;
    if (focused != _liveKbOpen && mounted) {
      setState(() => _liveKbOpen = focused);
    }
    if (focused) {
      _dockHideTimer?.cancel();
    } else {
      _scheduleDockAutoHide();
    }
  }

  void _resetLiveKbBuffer() {
    _lastLiveText = _kbSentinel;
    _textCtrl.value = const TextEditingValue(
      text: _kbSentinel,
      selection: TextSelection.collapsed(offset: _kbSentinel.length),
    );
  }

  void _toggleLiveKeyboard() {
    _touchDock();
    if (_kbFocus.hasFocus) {
      _kbFocus.unfocus();
      SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    } else {
      _resetLiveKbBuffer();
      _kbFocus.requestFocus();
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    }
  }

  void _onLiveKbChanged(String nextText) {
    final prev = _lastLiveText;
    // Longest common prefix between previous buffer and current buffer
    final minLen = prev.length < nextText.length ? prev.length : nextText.length;
    var lcp = 0;
    while (lcp < minLen && prev.codeUnitAt(lcp) == nextText.codeUnitAt(lcp)) {
      lcp++;
    }

    final deleted = prev.length - lcp;
    final added = nextText.substring(lcp);

    // 1. Send Backspace immediately for removed characters
    for (var i = 0; i < deleted; i++) {
      _session.sendKeyTap('Backspace');
    }

    // 2. Send typed characters / newlines / modifier combos straight to PC!
    if (added.isNotEmpty) {
      if (_hasActiveMod && added.length == 1 && !added.contains('\n')) {
        final ch = added;
        final isAlpha = RegExp(r'^[a-zA-Z]$').hasMatch(ch);
        final isDigit = RegExp(r'^[0-9]$').hasMatch(ch);
        final code = isAlpha
            ? 'Key${ch.toUpperCase()}'
            : (isDigit ? 'Digit$ch' : (ch == ' ' ? 'Space' : ch));
        _sendKeyWithMods(code);
      } else {
        final parts = added.split('\n');
        for (var i = 0; i < parts.length; i++) {
          if (parts[i].isNotEmpty) {
            _session.sendText(parts[i]);
          }
          if (i < parts.length - 1) {
            _session.sendKeyTap('Enter');
          }
        }
      }
    }

    _lastLiveText = nextText;

    // Keep sentinel space in place so Backspace keeps firing endlessly on empty fields
    if (nextText.isEmpty || nextText.length > 48 || nextText.contains('\n')) {
      _resetLiveKbBuffer();
    }
  }

  bool get _isLandscape => _lastOrientation == Orientation.landscape;

  void _scheduleDockAutoHide() {
    _dockHideTimer?.cancel();
    // Portrait keeps the dock always visible; only auto-hide in Landscape.
    if (!_isLandscape ||
        !_showControls ||
        _showZoomBar ||
        _showVolumeBar ||
        _showScrollPad ||
        _liveKbOpen) {
      return;
    }
    _dockHideTimer = Timer(_dockAutoHideDelay, () {
      if (!mounted ||
          !_isLandscape ||
          _showZoomBar ||
          _showVolumeBar ||
          _showScrollPad ||
          _liveKbOpen) {
        return;
      }
      setState(() => _showControls = false);
    });
  }

  void _revealDock() {
    if (!_showControls) {
      setState(() => _showControls = true);
    }
    _scheduleDockAutoHide();
  }

  void _touchDock() {
    if (_isLandscape && _showControls) {
      _scheduleDockAutoHide();
    }
  }

  void _hideDock() {
    if (!_isLandscape) return;
    _dockHideTimer?.cancel();
    setState(() {
      _showControls = false;
      _showZoomBar = false;
      _showVolumeBar = false;
    });
  }

  void _syncOrientationUi(Orientation orientation) {
    if (_lastOrientation == orientation) return;
    _lastOrientation = orientation;
    final isLandscape = orientation == Orientation.landscape;
    if (isLandscape) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _scheduleDockAutoHide();
      });
    } else {
      _dockHideTimer?.cancel();
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      if (!_showControls) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() => _showControls = true);
        });
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _session.sendViewportHint(
        zoom: _zoomCtrl.zoom,
        vw: _zoomCtrl.viewportSize.width,
        vh: _zoomCtrl.viewportSize.height,
        dpr: MediaQuery.devicePixelRatioOf(context),
      );
    });
  }

  void _onSessionChange() {
    if (!mounted) return;
    final info = _session.hostInfo;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!_draggingVolume &&
        info.volume != null &&
        (_lastVolumeSentVal == -1 || now - _lastVolumeSentMs > 600)) {
      _volume = info.volume!.clamp(0, 100).toDouble();
      _muted = info.muted;
    }
    setState(() {});
  }

  void _sendVolumeThrottled(double value, {bool force = false}) {
    final v = value.round().clamp(0, 100);
    final now = DateTime.now().millisecondsSinceEpoch;
    final minInterval = _session.hostInfo.os == 'windows' ? 180 : 50;
    if (!force && (v == _lastVolumeSentVal || now - _lastVolumeSentMs < minInterval)) {
      return;
    }
    _lastVolumeSentVal = v;
    _lastVolumeSentMs = now;
    _session.sendPowerAction('volume', val: v);
  }

  bool get _hasActiveMod => _ctrl || _alt || _shift || _win;

  void _toggleMod(String code, bool current, void Function(bool) assign) {
    _touchDock();
    final next = !current;
    setState(() => assign(next));
    // Hold/release the real modifier key on the PC so Alt+Tab stays open
    // across repeated Tab presses, Ctrl+Alt+key stays latched until tapped
    // again, and toggling Win opens/uses Super shortcuts natively.
    _session.sendKey(code, down: next);
  }

  void _releaseAllMods() {
    if (_ctrl) _session.sendKey('ControlLeft', down: false);
    if (_alt) _session.sendKey('AltLeft', down: false);
    if (_shift) _session.sendKey('ShiftLeft', down: false);
    if (_win) _session.sendKey('MetaLeft', down: false);
    _ctrl = false;
    _alt = false;
    _shift = false;
    _win = false;
  }

  void _sendKeyWithMods(String code) {
    _touchDock();
    // Modifiers are already physically held down on the PC, so just tap `code`
    // WITHOUT auto-releasing Ctrl / Alt / Shift / Win.
    _session.sendKeyTap(code);
  }

  void _openPowerSheet() {
    final s = widget.strings;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.brightness_low_rounded),
                title: Text(s.powerDimTitle),
                subtitle: Text(s.powerDimSubtitle),
                onTap: () {
                  _session.sendPowerAction('brightness', val: 0);
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                leading: const Icon(Icons.brightness_high_rounded),
                title: Text(s.powerBrightTitle),
                onTap: () {
                  _session.sendPowerAction('brightness', val: 60);
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                leading: const Icon(Icons.lock_rounded),
                title: Text(s.powerLockTitle),
                onTap: () {
                  _session.sendPowerAction('lock');
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                leading: const Icon(Icons.bedtime_rounded),
                title: Text(s.powerSleepTitle),
                onTap: () {
                  _session.sendPowerAction('sleep');
                  Navigator.pop(ctx);
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.restart_alt_rounded),
                title: Text(s.powerRestartTitle),
                onTap: () {
                  Navigator.pop(ctx);
                  _confirmPowerAction(
                    action: 'restart',
                    title: s.powerRestartConfirmTitle,
                    body: s.powerRestartConfirmBody,
                    confirmLabel: s.powerRestartConfirmAction,
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.power_settings_new_rounded),
                title: Text(s.powerShutdownTitle),
                onTap: () {
                  Navigator.pop(ctx);
                  _confirmPowerAction(
                    action: 'shutdown',
                    title: s.powerShutdownConfirmTitle,
                    body: s.powerShutdownConfirmBody,
                    confirmLabel: s.powerShutdownConfirmAction,
                  );
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.refresh_rounded),
                title: Text(s.powerReconnectTitle),
                onTap: () {
                  _session.triggerIceRestart();
                  Navigator.pop(ctx);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmPowerAction({
    required String action,
    required String title,
    required String body,
    required String confirmLabel,
  }) async {
    final s = widget.strings;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx, false),
            child: Text(s.powerConfirmCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dlgCtx, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      _session.sendPowerAction(action);
    }
  }

  @override
  void dispose() {
    _dockHideTimer?.cancel();
    _kbFocus.removeListener(_onLiveKbFocusChanged);
    _orientationChannel.invokeMethod<void>('reset').catchError((_) {});
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    WakelockPlus.disable();
    _releaseAllMods();
    _session.removeListener(_onSessionChange);
    _session.dispose();
    _zoomCtrl.dispose();
    _textCtrl.dispose();
    _kbFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final screenWidth = media.size.width;
    final orientation = media.orientation;
    final isLandscape = orientation == Orientation.landscape;
    final isCompact = screenWidth < 600;
    final isExpanded = screenWidth >= 840;
    _syncOrientationUi(orientation);

    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        top: !isLandscape,
        bottom: !isLandscape,
        left: !isLandscape,
        right: !isLandscape,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Invisible native live-typing capture field: every keystroke, backspace,
            // enter, emoji, and Ctrl/Alt shortcut goes straight to the PC immediately!
            Positioned(
              left: 0,
              bottom: 0,
              width: 1,
              height: 1,
              child: Opacity(
                opacity: 0.0,
                child: TextField(
                  controller: _textCtrl,
                  focusNode: _kbFocus,
                  autocorrect: false,
                  enableSuggestions: false,
                  enableIMEPersonalizedLearning: false,
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.send,
                  onChanged: _onLiveKbChanged,
                  onSubmitted: (_) {
                    _session.sendKeyTap('Enter');
                    _resetLiveKbBuffer();
                    _kbFocus.requestFocus();
                  },
                  decoration: const InputDecoration(border: InputBorder.none),
                ),
              ),
            ),

            // Full-screen GPU-accelerated zoomable video canvas
            ZoomableRemoteViewport(
              controller: _zoomCtrl,
              mode: _mode,
              showTouchEffect: widget.showTouchEffect,
              videoAspect: _session.hostInfo.aspectRatio,
              hostScreenSize: Size(
                _session.hostInfo.width.toDouble(),
                _session.hostInfo.height.toDouble(),
              ),
              onTrackpadMove: (d) => _session.sendMouseMoveRel(d.dx, d.dy),
              onTouchMove: (n) => _session.sendMouseMoveAbs(n.dx, n.dy),
              onScroll: (d) => _session.sendScroll(d.dx, d.dy),
              onMouseButton: _session.sendMouseButton,
              onMouseClick: _session.sendMouseClick,
              onZoomHint: (zoom, vp, dpr) => _session.sendViewportHint(
                zoom: zoom,
                vw: vp.width,
                vh: vp.height,
                dpr: dpr,
              ),
              child: RTCVideoView(
                _session.remoteRenderer,
                objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
              ),
            ),

            // Keep smooth loading overlay visible until a real decoded video frame arrives
            Positioned.fill(
              child: IgnorePointer(
                ignoring: _session.hasVideoFrame ||
                    _session.phase != SessionPhase.failed,
                child: AnimatedOpacity(
                  opacity: _session.hasVideoFrame ? 0.0 : 1.0,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  child: _WaitingVideoSurface(session: _session),
                ),
              ),
            ),

            // Top status pill (stays full width so 1.0x & Power stay pinned top-right above minimap)
            Positioned(
              top: 8,
              left: 8,
              right: 8,
              child: AnimatedOpacity(
                opacity: (!isLandscape || _showControls || _session.phase != SessionPhase.connected)
                    ? 1
                    : 0,
                duration: const Duration(milliseconds: 180),
                child: IgnorePointer(
                  ignoring: isLandscape &&
                      !_showControls &&
                      _session.phase == SessionPhase.connected,
                  child: _TopStatusBar(
                    session: _session,
                    zoomCtrl: _zoomCtrl,
                    isCompact: isCompact,
                    onBack: () => Navigator.of(context).pop(),
                    onToggleZoomBar: () =>
                        setState(() => _showZoomBar = !_showZoomBar),
                  ),
                ),
              ),
            ),

            // Roaming banner (holds last video frame while reconnecting!)
            if (_session.phase == SessionPhase.roaming)
              Positioned(
                top: 56,
                left: 16,
                right: 16,
                child: Center(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade900.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _session.statusMessage,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // Semi-transparent Scroll-Only Pad in center of screen
            if (_showScrollPad)
              Center(
                child: _ScrollPadOverlay(
                  isLandscape: isLandscape,
                  strings: widget.strings,
                  onScroll: (d) => _session.sendScroll(d.dx, d.dy),
                  onClose: () {
                    setState(() => _showScrollPad = false);
                    _scheduleDockAutoHide();
                  },
                ),
              ),

            // Bottom swipe-up pull handle (Landscape ONLY, requires deliberate upward swipe!)
            if (isLandscape && !_showControls)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 28,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onVerticalDragStart: (details) {
                    _pullStartY = details.localPosition.dy;
                  },
                  onVerticalDragUpdate: (details) {
                    final start = _pullStartY;
                    if (start != null && (start - details.localPosition.dy) >= 28.0) {
                      _pullStartY = null;
                      _revealDock();
                    }
                  },
                  onVerticalDragEnd: (details) {
                    _pullStartY = null;
                    if ((details.primaryVelocity ?? 0) < -260) {
                      _revealDock();
                    }
                  },
                  onVerticalDragCancel: () => _pullStartY = null,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      width: 80,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(99),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.5),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            // Floating Zoom Control Bar (`Fit`, `1x`, `2x`, `3x`, `+`, `-`, `Fill`)
            if (_showControls && _showZoomBar)
              Positioned(
                bottom: isLandscape ? 64 : (isExpanded ? 74 : 68),
                left: 8,
                right: 8,
                child: Center(
                  child: _ZoomQuickBar(
                    controller: _zoomCtrl,
                    strings: widget.strings,
                    onChanged: (z) {
                      _session.sendViewportHint(
                        zoom: z,
                        vw: _zoomCtrl.viewportSize.width,
                        vh: _zoomCtrl.viewportSize.height,
                        dpr: MediaQuery.devicePixelRatioOf(context),
                      );
                    },
                  ),
                ),
              ),

            // Floating Volume Slider Bar
            if (_showControls && _showVolumeBar)
              Positioned(
                bottom: isLandscape ? 64 : (isExpanded ? 74 : 68),
                left: 16,
                right: 16,
                child: Center(
                  child: _VolumeQuickBar(
                    volume: _volume,
                    muted: _muted,
                    strings: widget.strings,
                    onToggleMute: () {
                      final nextMuted = !_muted;
                      setState(() => _muted = nextMuted);
                      _lastVolumeSentMs = DateTime.now().millisecondsSinceEpoch;
                      _lastVolumeSentVal = _volume.round();
                      _session.sendPowerAction('mute', val: nextMuted ? 1 : 0);
                    },
                    onChangeStart: () {
                      _draggingVolume = true;
                      _dockHideTimer?.cancel();
                    },
                    onChanged: (v) {
                      setState(() {
                        _volume = v;
                        if (v > 0 && _muted) _muted = false;
                      });
                      _sendVolumeThrottled(v);
                    },
                    onChangeEnd: (v) {
                      _draggingVolume = false;
                      _sendVolumeThrottled(v, force: true);
                    },
                  ),
                ),
              ),

            // Bottom adaptive shortcut/control dock (always shown in Portrait, auto-hide in Landscape)
            Positioned(
              left: isExpanded ? 24 : (isLandscape ? 16 : 6),
              right: isExpanded ? 24 : (isLandscape ? 16 : 6),
              bottom: 6,
              child: IgnorePointer(
                ignoring: isLandscape && !_showControls,
                child: AnimatedSlide(
                  offset: (!isLandscape || _showControls)
                      ? Offset.zero
                      : const Offset(0, 1.35),
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  child: AnimatedOpacity(
                    opacity: (!isLandscape || _showControls) ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 180),
                    child: GestureDetector(
                      onVerticalDragUpdate: isLandscape
                          ? (details) {
                              if (details.delta.dy > 5) {
                                _hideDock();
                              }
                            }
                          : null,
                      child: NotificationListener<ScrollNotification>(
                        onNotification: (_) {
                          _touchDock();
                          return false;
                        },
                        child: Center(
                          child: _AdaptiveControlDock(
                            mode: _mode,
                            isLandscape: isLandscape,
                            strings: widget.strings,
                            scrollPadOpen: _showScrollPad,
                            volumeOpen: _showVolumeBar,
                            volume: _volume,
                            muted: _muted,
                            keyboardOpen: _liveKbOpen,
                            ctrl: _ctrl,
                            alt: _alt,
                            shift: _shift,
                            win: _win,
                            onInteract: _touchDock,
                            onToggleMode: () {
                              _touchDock();
                              setState(() {
                                _mode = _mode == ControlMode.trackpad
                                    ? ControlMode.touch
                                    : ControlMode.trackpad;
                              });
                            },
                            onToggleScrollPad: () {
                              setState(() => _showScrollPad = !_showScrollPad);
                              if (_showScrollPad) {
                                _dockHideTimer?.cancel();
                              } else {
                                _scheduleDockAutoHide();
                              }
                            },
                            onRightClick: () {
                              _touchDock();
                              _session.sendMouseClick('right');
                            },
                            onToggleZoomBar: () {
                              setState(() {
                                _showZoomBar = !_showZoomBar;
                                if (_showZoomBar) _showVolumeBar = false;
                              });
                              if (_showZoomBar) {
                                _dockHideTimer?.cancel();
                              } else {
                                _scheduleDockAutoHide();
                              }
                            },
                            onToggleVolumeBar: () {
                              setState(() {
                                _showVolumeBar = !_showVolumeBar;
                                if (_showVolumeBar) _showZoomBar = false;
                              });
                              if (_showVolumeBar) {
                                _dockHideTimer?.cancel();
                                _session.sendPowerAction('volume_get');
                              } else {
                                _scheduleDockAutoHide();
                              }
                            },
                            onPower: () {
                              _dockHideTimer?.cancel();
                              _openPowerSheet();
                            },
                            onOpenKeyboard: _toggleLiveKeyboard,
                            onToggleCtrl: () => _toggleMod(
                              'ControlLeft',
                              _ctrl,
                              (v) => _ctrl = v,
                            ),
                            onToggleAlt: () => _toggleMod(
                              'AltLeft',
                              _alt,
                              (v) => _alt = v,
                            ),
                            onToggleShift: () => _toggleMod(
                              'ShiftLeft',
                              _shift,
                              (v) => _shift = v,
                            ),
                            onToggleWin: () => _toggleMod(
                              'MetaLeft',
                              _win,
                              (v) => _win = v,
                            ),
                            onKey: _sendKeyWithMods,
                            onHideHud: _hideDock,
                          ),
                        ),
                      ),
                    ),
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

class _WaitingVideoSurface extends StatelessWidget {
  final RemoteSession session;

  const _WaitingVideoSurface({required this.session});

  @override
  Widget build(BuildContext context) {
    final s = session.strings;
    final isWaitingFrame =
        session.phase == SessionPhase.connected && !session.hasVideoFrame;
    final label = isWaitingFrame ? s.sessionLoadingScreen : session.statusMessage;

    return Container(
      color: const Color(0xFF0D1117),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (session.phase != SessionPhase.failed)
            const SizedBox(
              width: 34,
              height: 34,
              child: CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 2.6,
              ),
            )
          else
            const Icon(
              Icons.error_outline_rounded,
              size: 48,
              color: Colors.redAccent,
            ),
          const SizedBox(height: 16),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (isWaitingFrame && session.videoLoadSlow) ...[
            const SizedBox(height: 8),
            Text(
              s.sessionLoadingSlowHint,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white54, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }
}

class _TopStatusBar extends StatelessWidget {
  final RemoteSession session;
  final ZoomViewportController zoomCtrl;
  final bool isCompact;
  final VoidCallback onBack;
  final VoidCallback onToggleZoomBar;

  const _TopStatusBar({
    required this.session,
    required this.zoomCtrl,
    required this.isCompact,
    required this.onBack,
    required this.onToggleZoomBar,
  });

  @override
  Widget build(BuildContext context) {
    final badgeColor = switch (session.phase) {
      SessionPhase.connected => Colors.greenAccent,
      SessionPhase.roaming => Colors.amberAccent,
      SessionPhase.failed => Colors.redAccent,
      _ => Colors.white,
    };

    // Keep the top-right corner completely free so PC window Close buttons
    // are never blocked; only the draggable minimap spawns there when zoomed.
    return Row(
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                onPressed: onBack,
              ),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: badgeColor, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(
                isCompact
                    ? '${session.activePath} • ${session.rttMs}ms'
                    : '${session.host?.hostName ?? 'PC'} • ${session.activePath} • ${session.rttMs}ms',
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
              Container(
                width: 1,
                height: 18,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                color: Colors.white24,
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  minimumSize: const Size(44, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: onToggleZoomBar,
                child: Text(
                  '${zoomCtrl.zoom.toStringAsFixed(1)}x',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              const SizedBox(width: 4),
            ],
          ),
        ),
        const Spacer(),
      ],
    );
  }
}

class _ZoomQuickBar extends StatelessWidget {
  final ZoomViewportController controller;
  final AppStrings strings;
  final void Function(double zoom) onChanged;

  const _ZoomQuickBar({
    required this.controller,
    required this.strings,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final isFill = controller.fitMode == FitMode.fill;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.8),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white24),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  constraints: const BoxConstraints(minWidth: 38, minHeight: 40),
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.remove_rounded, color: Colors.white),
                  onPressed: () {
                    controller.zoomBy(-0.5);
                    onChanged(controller.zoom);
                  },
                ),
                for (final preset in const [1.0, 2.0, 3.0, 4.0])
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: (controller.zoom - preset).abs() < 0.2
                          ? Colors.white
                          : Colors.white54,
                      minimumSize: const Size(38, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: () {
                      if (preset == 1.0) {
                        controller.setFitMode(FitMode.contain);
                      } else {
                        controller.setZoom(preset);
                      }
                      onChanged(controller.zoom);
                    },
                    child: Text(
                      preset == 1.0 ? strings.zoomFit : '${preset.toInt()}x',
                    ),
                  ),
                IconButton(
                  constraints: const BoxConstraints(minWidth: 38, minHeight: 40),
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.add_rounded, color: Colors.white),
                  onPressed: () {
                    controller.zoomBy(0.5);
                    onChanged(controller.zoom);
                  },
                ),
                const SizedBox(width: 4),
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  showCheckmark: false,
                  backgroundColor: Colors.white10,
                  selectedColor: Colors.white,
                  side: BorderSide(
                    color: isFill ? Colors.white : Colors.white30,
                  ),
                  label: Text(
                    strings.zoomFill,
                    style: TextStyle(
                      color: isFill ? Colors.black : Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  selected: isFill,
                  onSelected: (_) {
                    controller.setFitMode(
                      isFill ? FitMode.contain : FitMode.fill,
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _VolumeQuickBar extends StatelessWidget {
  final double volume;
  final bool muted;
  final AppStrings strings;
  final VoidCallback onToggleMute;
  final VoidCallback onChangeStart;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  const _VolumeQuickBar({
    required this.volume,
    required this.muted,
    required this.strings,
    required this.onToggleMute,
    required this.onChangeStart,
    required this.onChanged,
    required this.onChangeEnd,
  });

  @override
  Widget build(BuildContext context) {
    final pct = volume.round().clamp(0, 100);
    final isOff = muted || pct == 0;
    final icon = isOff
        ? Icons.volume_off_rounded
        : (pct < 50 ? Icons.volume_down_rounded : Icons.volume_up_rounded);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.82),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white24),
        ),
        child: Row(
          children: [
            IconButton(
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              padding: EdgeInsets.zero,
              tooltip: muted ? strings.unmuteTooltip : strings.muteTooltip,
              icon: Icon(icon, color: Colors.white, size: 22),
              onPressed: onToggleMute,
            ),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: isOff ? Colors.white38 : Colors.white,
                  inactiveTrackColor: Colors.white24,
                  thumbColor: isOff ? Colors.white60 : Colors.white,
                  overlayColor: Colors.white12,
                  trackHeight: 4,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 8),
                ),
                child: Slider(
                  min: 0,
                  max: 100,
                  value: volume.clamp(0, 100),
                  onChangeStart: (_) => onChangeStart(),
                  onChanged: onChanged,
                  onChangeEnd: onChangeEnd,
                ),
              ),
            ),
            SizedBox(
              width: 42,
              child: Text(
                isOff && muted ? '0%' : '$pct%',
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: isOff ? Colors.white54 : Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}

class _AdaptiveControlDock extends StatelessWidget {
  final ControlMode mode;
  final bool isLandscape;
  final AppStrings strings;
  final bool scrollPadOpen;
  final bool volumeOpen;
  final double volume;
  final bool muted;
  final bool keyboardOpen;
  final bool ctrl;
  final bool alt;
  final bool shift;
  final bool win;
  final VoidCallback onInteract;
  final VoidCallback onToggleMode;
  final VoidCallback onToggleScrollPad;
  final VoidCallback onRightClick;
  final VoidCallback onToggleZoomBar;
  final VoidCallback onToggleVolumeBar;
  final VoidCallback onPower;
  final VoidCallback onOpenKeyboard;
  final VoidCallback onToggleCtrl;
  final VoidCallback onToggleAlt;
  final VoidCallback onToggleShift;
  final VoidCallback onToggleWin;
  final void Function(String code) onKey;
  final VoidCallback onHideHud;

  const _AdaptiveControlDock({
    required this.mode,
    required this.isLandscape,
    required this.strings,
    required this.scrollPadOpen,
    required this.volumeOpen,
    required this.volume,
    required this.muted,
    required this.keyboardOpen,
    required this.ctrl,
    required this.alt,
    required this.shift,
    required this.win,
    required this.onInteract,
    required this.onToggleMode,
    required this.onToggleScrollPad,
    required this.onRightClick,
    required this.onToggleZoomBar,
    required this.onToggleVolumeBar,
    required this.onPower,
    required this.onOpenKeyboard,
    required this.onToggleCtrl,
    required this.onToggleAlt,
    required this.onToggleShift,
    required this.onToggleWin,
    required this.onKey,
    required this.onHideHud,
  });

  @override
  Widget build(BuildContext context) {
    Widget modChip(String label, bool active, VoidCallback onTap) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: FilterChip(
          selected: active,
          label: Text(
            label,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          onSelected: (_) => onTap(),
          visualDensity: VisualDensity.compact,
        ),
      );
    }

    Widget keyBtn(String label, String code) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            minimumSize: const Size(50, 42),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            side: const BorderSide(color: Colors.white30),
          ),
          onPressed: () => onKey(code),
          child: Text(
            label,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
      );
    }

    Widget iconKeyBtn(IconData icon, String code, String tooltip, {double size = 24}) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Tooltip(
          message: tooltip,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              minimumSize: const Size(50, 42),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              side: const BorderSide(color: Colors.white30),
            ),
            onPressed: () => onKey(code),
            child: Icon(icon, size: size, color: Colors.white),
          ),
        ),
      );
    }

    Widget enterBtn() {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: Colors.black,
            minimumSize: const Size(92, 42),
            padding: const EdgeInsets.symmetric(horizontal: 14),
          ),
          onPressed: () => onKey('Enter'),
          icon: const Icon(Icons.keyboard_return_rounded, size: 20),
          label: const Text(
            'Enter',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
        ),
      );
    }

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 8,
        vertical: isLandscape ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white24),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              tooltip: mode == ControlMode.trackpad
                  ? strings.modeTrackpadTooltip
                  : strings.modeTouchTooltip,
              icon: Icon(
                mode == ControlMode.trackpad
                    ? Icons.mouse_rounded
                    : Icons.touch_app_rounded,
                color: Colors.white,
              ),
              onPressed: onToggleMode,
            ),
            IconButton(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              tooltip: 'Zoom',
              icon: const Icon(Icons.zoom_in_rounded, color: Colors.white),
              onPressed: onToggleZoomBar,
            ),
            IconButton(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              tooltip: strings.volumeTooltip,
              style: volumeOpen
                  ? IconButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                    )
                  : null,
              icon: Icon(
                (muted || volume.round() == 0)
                    ? Icons.volume_off_rounded
                    : (volume < 50
                        ? Icons.volume_down_rounded
                        : Icons.volume_up_rounded),
                color: volumeOpen ? Colors.black : Colors.white,
              ),
              onPressed: onToggleVolumeBar,
            ),
            IconButton(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              tooltip: strings.powerMenuTooltip,
              icon: const Icon(Icons.power_settings_new_rounded, color: Colors.white),
              onPressed: onPower,
            ),
            IconButton(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              tooltip: keyboardOpen ? strings.kbCloseTooltip : strings.kbOpenTooltip,
              style: keyboardOpen
                  ? IconButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                    )
                  : null,
              icon: Icon(
                Icons.keyboard_rounded,
                color: keyboardOpen ? Colors.black : Colors.white,
              ),
              onPressed: onOpenKeyboard,
            ),
            IconButton(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              tooltip: 'Scroll Pad',
              style: scrollPadOpen
                  ? IconButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                    )
                  : null,
              icon: Icon(
                Icons.swap_vert_rounded,
                size: 24,
                color: scrollPadOpen ? Colors.black : Colors.white,
              ),
              onPressed: onToggleScrollPad,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  minimumSize: const Size(74, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  side: const BorderSide(color: Colors.white30),
                ),
                onPressed: onRightClick,
                child: Text(
                  strings.rightClick,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(width: 4),
            enterBtn(),
            const SizedBox(width: 2),
            modChip('Ctrl', ctrl, onToggleCtrl),
            modChip('Alt', alt, onToggleAlt),
            modChip('Shift', shift, onToggleShift),
            modChip('Win', win, onToggleWin),
            keyBtn('Esc', 'Escape'),
            keyBtn('Tab', 'Tab'),
            keyBtn('PrtSc', 'PrintScreen'),
            iconKeyBtn(Icons.arrow_upward_rounded, 'ArrowUp', strings.arrowUp),
            iconKeyBtn(Icons.arrow_downward_rounded, 'ArrowDown', strings.arrowDown),
            iconKeyBtn(Icons.arrow_back_rounded, 'ArrowLeft', strings.arrowLeft),
            iconKeyBtn(Icons.arrow_forward_rounded, 'ArrowRight', strings.arrowRight),
            iconKeyBtn(Icons.backspace_outlined, 'Backspace', 'Backspace', size: 22),
            if (isLandscape)
              IconButton(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                tooltip: strings.hideDockTooltip,
                icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white70, size: 26),
                onPressed: onHideHud,
              ),
          ],
        ),
      ),
    );
  }
}

/// Semi-transparent scroll-only box centered on screen.
/// Absorbs every touch inside it strictly for smooth scrolling (zero clicks, zero cursor jumps).
class _ScrollPadOverlay extends StatefulWidget {
  final bool isLandscape;
  final AppStrings strings;
  final void Function(Offset delta) onScroll;
  final VoidCallback onClose;

  const _ScrollPadOverlay({
    required this.isLandscape,
    required this.strings,
    required this.onScroll,
    required this.onClose,
  });

  @override
  State<_ScrollPadOverlay> createState() => _ScrollPadOverlayState();
}

class _ScrollPadOverlayState extends State<_ScrollPadOverlay> {
  Offset? _lastPos;
  Offset _visualOffset = Offset.zero;
  double _accumX = 0.0;
  double _accumY = 0.0;

  void _onDown(PointerDownEvent e) {
    _lastPos = e.localPosition;
    _accumX = 0.0;
    _accumY = 0.0;
    setState(() => _visualOffset = Offset.zero);
  }

  void _onMove(PointerMoveEvent e) {
    final prev = _lastPos;
    if (prev == null) {
      _lastPos = e.localPosition;
      return;
    }
    final delta = e.localPosition - prev;
    _lastPos = e.localPosition;

    setState(() {
      _visualOffset = Offset(
        (_visualOffset.dx + delta.dx * 0.35).clamp(-36.0, 36.0),
        (_visualOffset.dy + delta.dy * 0.35).clamp(-48.0, 48.0),
      );
    });

    // Accumulate finger drag and emit crisp scroll steps every ~16px moved.
    // Zero clicks, zero cursor jumps!
    _accumX += delta.dx;
    _accumY += delta.dy;
    const stepPx = 16.0;
    double sendX = 0.0;
    double sendY = 0.0;
    if (_accumY.abs() >= stepPx) {
      sendY = (_accumY / stepPx).truncateToDouble();
      _accumY -= sendY * stepPx;
    }
    if (_accumX.abs() >= stepPx) {
      sendX = (_accumX / stepPx).truncateToDouble();
      _accumX -= sendX * stepPx;
    }
    if (sendX != 0.0 || sendY != 0.0) {
      widget.onScroll(Offset(sendX, sendY));
    }
  }

  void _onUpOrCancel(PointerEvent _) {
    _lastPos = null;
    _accumX = 0.0;
    _accumY = 0.0;
    if (mounted) {
      setState(() => _visualOffset = Offset.zero);
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = widget.isLandscape ? 250.0 : 230.0;
    final height = widget.isLandscape ? 200.0 : 250.0;

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.45),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 16,
          ),
        ],
      ),
      child: Stack(
        children: [
          // Full scroll-only touch capture surface
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(23),
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _onDown,
                onPointerMove: _onMove,
                onPointerUp: _onUpOrCancel,
                onPointerCancel: _onUpOrCancel,
                child: Center(
                  child: Transform.translate(
                    offset: _visualOffset,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.swap_vert_rounded,
                          size: 40,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.strings.scrollPadTitle,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.strings.scrollPadSubtitle,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.6),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Close button in top-right corner
          Positioned(
            top: 6,
            right: 6,
            child: IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: widget.strings.closeScrollPadTooltip,
              style: IconButton.styleFrom(
                backgroundColor: Colors.black.withValues(alpha: 0.5),
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.close_rounded, size: 18),
              onPressed: widget.onClose,
            ),
          ),
        ],
      ),
    );
  }
}

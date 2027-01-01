import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Input interaction mode for the remote desktop viewport.
enum ControlMode { trackpad, touch }

/// Video scaling mode across all Android screen aspect ratios (16:9, 20:9, 21:9, tablets, foldables).
enum FitMode { contain, fill }

/// Controller that exposes programmatic zoom (`1.0x`..`5.0x`), smart double-tap
/// zoom, reset-to-fit, and cursor-follow auto-pan for Trackpad mode.
class ZoomViewportController extends ChangeNotifier {
  static const double minZoom = 1.0;
  static const double maxZoom = 5.0;

  double _zoom = 1.0;
  Offset _pan = Offset.zero; // translation in viewport pixels
  Size _viewportSize = Size.zero;
  double _videoAspect = 16 / 9;
  FitMode _fitMode = FitMode.contain;

  /// Normalized virtual cursor position `[0..1]` used for Trackpad cursor-follow.
  Offset _cursorNorm = const Offset(0.5, 0.5);

  double get zoom => _zoom;
  Offset get pan => _pan;
  FitMode get fitMode => _fitMode;
  Offset get cursorNorm => _cursorNorm;
  Size get viewportSize => _viewportSize;

  /// The unzoomed rectangle occupied by the video content inside the viewport.
  Rect get baseVideoRect {
    if (_viewportSize.isEmpty) return Rect.zero;
    final vw = _viewportSize.width;
    final vh = _viewportSize.height;
    final viewAspect = vw / vh;

    double w;
    double h;
    if (_fitMode == FitMode.contain) {
      if (viewAspect > _videoAspect) {
        h = vh;
        w = h * _videoAspect;
      } else {
        w = vw;
        h = w / _videoAspect;
      }
    } else {
      // Fill mode covers the whole screen without distortion; user pans to see cropped edges.
      if (viewAspect > _videoAspect) {
        w = vw;
        h = w / _videoAspect;
      } else {
        h = vh;
        w = h * _videoAspect;
      }
    }

    return Rect.fromLTWH((vw - w) / 2, (vh - h) / 2, w, h);
  }

  /// Current transformed video rectangle inside the viewport.
  Rect get transformedVideoRect {
    final base = baseVideoRect;
    return Rect.fromLTWH(
      base.left * _zoom + _pan.dx,
      base.top * _zoom + _pan.dy,
      base.width * _zoom,
      base.height * _zoom,
    );
  }

  /// Normalized `[0..1]` visible sub-rect of the laptop desktop (for the mini-map).
  Rect get visibleNormRect {
    final video = transformedVideoRect;
    if (video.width <= 0 || video.height <= 0 || _viewportSize.isEmpty) {
      return const Rect.fromLTWH(0, 0, 1, 1);
    }
    final left = ((0 - video.left) / video.width).clamp(0.0, 1.0);
    final top = ((0 - video.top) / video.height).clamp(0.0, 1.0);
    final right = ((_viewportSize.width - video.left) / video.width).clamp(0.0, 1.0);
    final bottom = ((_viewportSize.height - video.top) / video.height).clamp(0.0, 1.0);
    return Rect.fromLTRB(left, top, right, bottom);
  }

  /// Returns true if `localPos` falls inside the active remote PC video area
  /// (and NOT in the black letterbox/pillarbox bars).
  bool isInsideVideoRect(Offset localPos) {
    final video = transformedVideoRect;
    if (video.isEmpty) return false;
    return video.contains(localPos);
  }

  /// Maps a tap/pointer position in viewport coordinates through the inverse
  /// zoom+pan matrix into exact normalized laptop coordinates `[0..1]`.
  Offset? mapScreenToNormalized(Offset localPos) {
    final video = transformedVideoRect;
    if (video.width <= 0 || video.height <= 0) return null;
    final nx = (localPos.dx - video.left) / video.width;
    final ny = (localPos.dy - video.top) / video.height;
    return Offset(nx.clamp(0.0, 1.0), ny.clamp(0.0, 1.0));
  }

  void updateLayout(Size size, double videoAspect) {
    final changed = size != _viewportSize || (videoAspect - _videoAspect).abs() > 0.001;
    _viewportSize = size;
    _videoAspect = videoAspect > 0 ? videoAspect : 16 / 9;
    if (changed) {
      _clampPan();
      notifyListeners();
    }
  }

  void setFitMode(FitMode mode) {
    if (_fitMode == mode) return;
    _fitMode = mode;
    _zoom = 1.0;
    _pan = Offset.zero;
    _clampPan();
    notifyListeners();
  }

  void resetZoom() {
    _zoom = 1.0;
    _pan = Offset.zero;
    _clampPan();
    notifyListeners();
  }

  /// Zoom smoothly around a focal point in viewport coordinates.
  void setZoom(double nextZoom, {Offset? focalPoint}) {
    final clamped = nextZoom.clamp(minZoom, maxZoom);
    final focal = focalPoint ??
        Offset(_viewportSize.width / 2, _viewportSize.height / 2);

    if ((clamped - _zoom).abs() < 0.0001) return;

    // Keep the exact laptop pixel under `focal` stationary while zooming
    final contentX = (focal.dx - _pan.dx) / _zoom;
    final contentY = (focal.dy - _pan.dy) / _zoom;

    _zoom = clamped;
    _pan = Offset(
      focal.dx - contentX * _zoom,
      focal.dy - contentY * _zoom,
    );
    _clampPan();
    notifyListeners();
  }

  void zoomBy(double delta) => setZoom(_zoom + delta);

  void panBy(Offset delta) {
    _pan += delta;
    _clampPan();
    notifyListeners();
  }

  /// Jump the zoomed viewport so normalized point `(nx, ny)` sits centered.
  void centerOnNormalized(Offset norm) {
    final base = baseVideoRect;
    final targetX = base.left + norm.dx * base.width;
    final targetY = base.top + norm.dy * base.height;
    _pan = Offset(
      _viewportSize.width / 2 - targetX * _zoom,
      _viewportSize.height / 2 - targetY * _zoom,
    );
    _clampPan();
    notifyListeners();
  }

  /// Updates virtual trackpad cursor and auto-pans when zoomed so the cursor
  /// stays comfortably visible inside a soft margin.
  void moveVirtualCursorBy(Offset deltaPx, Size hostScreen) {
    final w = hostScreen.width > 0 ? hostScreen.width : 1920;
    final h = hostScreen.height > 0 ? hostScreen.height : 1080;
    _cursorNorm = Offset(
      (_cursorNorm.dx + deltaPx.dx / w).clamp(0.0, 1.0),
      (_cursorNorm.dy + deltaPx.dy / h).clamp(0.0, 1.0),
    );

    if (_zoom > 1.05 && !_viewportSize.isEmpty) {
      final video = transformedVideoRect;
      final cx = video.left + _cursorNorm.dx * video.width;
      final cy = video.top + _cursorNorm.dy * video.height;
      final marginX = _viewportSize.width * 0.16;
      final marginY = _viewportSize.height * 0.16;
      double shiftX = 0;
      double shiftY = 0;
      if (cx < marginX) shiftX = marginX - cx;
      if (cx > _viewportSize.width - marginX) {
        shiftX = (_viewportSize.width - marginX) - cx;
      }
      if (cy < marginY) shiftY = marginY - cy;
      if (cy > _viewportSize.height - marginY) {
        shiftY = (_viewportSize.height - marginY) - cy;
      }
      if (shiftX != 0 || shiftY != 0) {
        _pan += Offset(shiftX, shiftY);
        _clampPan();
      }
    }
    notifyListeners();
  }

  void toggleDoubleTapZoom(Offset focalPoint) {
    if (_zoom > 1.3) {
      resetZoom();
    } else {
      setZoom(2.5, focalPoint: focalPoint);
    }
  }

  void _clampPan() {
    if (_viewportSize.isEmpty) return;
    final base = baseVideoRect;
    final scaledW = base.width * _zoom;
    final scaledH = base.height * _zoom;
    final vw = _viewportSize.width;
    final vh = _viewportSize.height;

    double minDx;
    double maxDx;
    if (scaledW <= vw) {
      // Center horizontally
      final centeredDx = (vw - scaledW) / 2 - base.left * _zoom;
      minDx = centeredDx;
      maxDx = centeredDx;
    } else {
      maxDx = -base.left * _zoom;
      minDx = vw - (base.left + base.width) * _zoom;
    }

    double minDy;
    double maxDy;
    if (scaledH <= vh) {
      final centeredDy = (vh - scaledH) / 2 - base.top * _zoom;
      minDy = centeredDy;
      maxDy = centeredDy;
    } else {
      maxDy = -base.top * _zoom;
      minDy = vh - (base.top + base.height) * _zoom;
    }

    _pan = Offset(
      _pan.dx.clamp(math.min(minDx, maxDx), math.max(minDx, maxDx)),
      _pan.dy.clamp(math.min(minDy, maxDy), math.max(minDy, maxDy)),
    );
  }
}

/// GPU-accelerated remote video viewport supporting pinch-to-zoom (`1x`–`5x`),
/// double-tap smart zoom, pan, mini-map overlay, Trackpad mode, and exact
/// inverse-matrix Touch click mapping for every Android screen size.
class ZoomableRemoteViewport extends StatefulWidget {
  final Widget child;
  final ZoomViewportController controller;
  final ControlMode mode;
  final double videoAspect;
  final Size hostScreenSize;
  final double trackpadSensitivity;
  final bool showTouchEffect;
  final void Function(Offset delta) onTrackpadMove;
  final void Function(Offset norm) onTouchMove;
  final void Function(Offset delta) onScroll;
  final void Function(String btn, bool down) onMouseButton;
  final void Function(String btn) onMouseClick;
  final void Function(double zoom, Size viewportSize, double dpr)? onZoomHint;

  const ZoomableRemoteViewport({
    super.key,
    required this.child,
    required this.controller,
    required this.mode,
    required this.videoAspect,
    required this.hostScreenSize,
    this.trackpadSensitivity = 1.6,
    this.showTouchEffect = true,
    required this.onTrackpadMove,
    required this.onTouchMove,
    required this.onScroll,
    required this.onMouseButton,
    required this.onMouseClick,
    this.onZoomHint,
  });

  @override
  State<ZoomableRemoteViewport> createState() => _ZoomableRemoteViewportState();
}

class _TouchRipple {
  final int pointer;
  Offset pos;
  bool active;
  final int createdMs;
  int? releasedMs;

  _TouchRipple({
    required this.pointer,
    required this.pos,
    required this.createdMs,
  }) : active = true;
}

class _ZoomableRemoteViewportState extends State<ZoomableRemoteViewport> {
  final Map<int, Offset> _pointers = {};
  final List<_TouchRipple> _ripples = [];
  Timer? _rippleTimer;
  double _startPinchDist = 0.0;
  double _startZoom = 1.0;
  Offset _lastMidpoint = Offset.zero;
  Offset _downPos = Offset.zero;
  Offset _lastSinglePos = Offset.zero;
  int _maxPointers = 0;
  bool _multiMoved = false;
  bool _singleMoved = false;
  bool _draggingLeft = false;
  bool _leftButtonDownSent = false;
  bool _ignoreSingleTouch = false;
  int _lastMoveSentMs = 0;
  Timer? _longPressTimer;
  Timer? _doubleClickHoldTimer;
  Timer? _hintDebounce;
  Offset? _miniMapPos;

  void _emitZoomHint() {
    _hintDebounce?.cancel();
    _hintDebounce = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      final dpr = MediaQuery.devicePixelRatioOf(context);
      widget.onZoomHint?.call(
        widget.controller.zoom,
        widget.controller.viewportSize,
        dpr,
      );
    });
  }

  void _sendTouchMoveNow(Offset localPos, {bool force = false}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force && now - _lastMoveSentMs < 10) return;
    final norm = widget.controller.mapScreenToNormalized(localPos);
    if (norm != null) {
      _lastMoveSentMs = now;
      widget.onTouchMove(norm);
    }
  }

  void _cancelLongPress() {
    _longPressTimer?.cancel();
    _longPressTimer = null;
    _doubleClickHoldTimer?.cancel();
    _doubleClickHoldTimer = null;
  }

  void _releaseDraggingLeft() {
    _doubleClickHoldTimer?.cancel();
    _doubleClickHoldTimer = null;
    if (_draggingLeft) {
      _draggingLeft = false;
      if (_leftButtonDownSent) {
        _leftButtonDownSent = false;
        widget.onMouseButton('left', false);
      }
    }
  }

  void _beginPinch() {
    _cancelLongPress();
    _releaseDraggingLeft();
    final pts = _pointers.values.toList();
    if (pts.length >= 2) {
      _startPinchDist = (pts[0] - pts[1]).distance;
      _startZoom = widget.controller.zoom;
      _lastMidpoint = (pts[0] + pts[1]) / 2;
      _multiMoved = false;
    }
  }

  void _ensureRippleTicker() {
    if (_rippleTimer != null) return;
    _rippleTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!mounted) return;
      final now = DateTime.now().millisecondsSinceEpoch;
      _ripples.removeWhere(
        (r) => !r.active && r.releasedMs != null && now - r.releasedMs! >= 280,
      );
      setState(() {});
      if (_ripples.every((r) => r.active)) {
        _rippleTimer?.cancel();
        _rippleTimer = null;
      }
    });
  }

  void _spawnRipple(int pointer, Offset pos) {
    if (!widget.showTouchEffect) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    _ripples.add(
      _TouchRipple(pointer: pointer, pos: pos, createdMs: now),
    );
    if (_ripples.length > 6) {
      _ripples.removeAt(0);
    }
    setState(() {});
  }

  void _moveRipple(int pointer, Offset pos) {
    if (!widget.showTouchEffect) return;
    for (int i = _ripples.length - 1; i >= 0; i--) {
      final r = _ripples[i];
      if (r.active && r.pointer == pointer) {
        r.pos = pos;
        setState(() {});
        return;
      }
    }
  }

  void _releaseRipple(int pointer) {
    if (!widget.showTouchEffect) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final r in _ripples) {
      if (r.active && r.pointer == pointer) {
        r.active = false;
        r.releasedMs = now;
      }
    }
    _ensureRippleTicker();
    setState(() {});
  }

  void _onPointerDown(PointerDownEvent event) {
    _pointers[event.pointer] = event.localPosition;
    if (_pointers.length > _maxPointers) _maxPointers = _pointers.length;

    if (_pointers.length == 1) {
      _maxPointers = 1;
      _singleMoved = false;
      _multiMoved = false;
      _downPos = event.localPosition;
      _lastSinglePos = event.localPosition;

      // Ignore single-finger touches that land in the black area outside the PC screen.
      if (widget.mode == ControlMode.touch &&
          !widget.controller.isInsideVideoRect(event.localPosition)) {
        _ignoreSingleTouch = true;
        _cancelLongPress();
        return;
      }
      _ignoreSingleTouch = false;
      _spawnRipple(event.pointer, event.localPosition);

      // In Touch mode (even when zoomed in!), snap cursor straight under finger at 0ms!
      if (widget.mode == ControlMode.touch) {
        _sendTouchMoveNow(event.localPosition, force: true);
      }

      // Hold 380ms without moving -> phone-style text selection:
      // double-click-and-hold selects the word under the finger immediately
      // (blue highlight) and dragging while still holding extends the selection!
      _cancelLongPress();
      _longPressTimer = Timer(const Duration(milliseconds: 380), () {
        if (!mounted || _pointers.length != 1 || _singleMoved || _ignoreSingleTouch) return;
        _draggingLeft = true;
        HapticFeedback.mediumImpact();
        if (widget.mode == ControlMode.touch) {
          _sendTouchMoveNow(_lastSinglePos, force: true);
        }
        widget.onMouseClick('left');
        _doubleClickHoldTimer = Timer(const Duration(milliseconds: 25), () {
          _doubleClickHoldTimer = null;
          if (!mounted || !_draggingLeft || _pointers.length != 1) {
            _draggingLeft = false;
            return;
          }
          _leftButtonDownSent = true;
          widget.onMouseButton('left', true);
        });
      });
    } else if (_pointers.length == 2) {
      _ignoreSingleTouch = false;
      _spawnRipple(event.pointer, event.localPosition);
      _beginPinch();
    }
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!_pointers.containsKey(event.pointer)) return;
    final prev = _pointers[event.pointer]!;
    _pointers[event.pointer] = event.localPosition;

    if (_pointers.length >= 2) {
      _moveRipple(event.pointer, event.localPosition);
      final pts = _pointers.values.toList();
      final dist = (pts[0] - pts[1]).distance;
      final mid = (pts[0] + pts[1]) / 2;
      final midDelta = mid - _lastMidpoint;
      _lastMidpoint = mid;

      final zoomRatio = _startPinchDist > 10 ? dist / _startPinchDist : 1.0;
      final isPinching = (zoomRatio - 1.0).abs() > 0.04;

      if (isPinching) {
        widget.controller.setZoom(_startZoom * zoomRatio, focalPoint: mid);
        _emitZoomHint();
        _multiMoved = true;
      }
      if (midDelta.distance > 0.8) {
        widget.controller.panBy(midDelta);
        if (widget.mode == ControlMode.trackpad && !isPinching) {
          widget.onScroll(midDelta * 0.14);
        }
        _multiMoved = true;
      }
      return;
    }

    // Single finger (works identically at 1x AND 5x zoom!)
    if (_ignoreSingleTouch) return;
    _moveRipple(event.pointer, event.localPosition);
    final delta = event.localPosition - prev;
    final distFromDown = (event.localPosition - _downPos).distance;
    _lastSinglePos = event.localPosition;

    if (!_singleMoved && distFromDown > 10) {
      _singleMoved = true;
      if (!_draggingLeft) {
        _cancelLongPress();
      }
    }

    if (widget.mode == ControlMode.touch) {
      _sendTouchMoveNow(event.localPosition);
    } else if (delta.distance > 0.2) {
      final scaled = delta * widget.trackpadSensitivity;
      widget.onTrackpadMove(scaled);
      widget.controller.moveVirtualCursorBy(scaled, widget.hostScreenSize);
    }
  }

  void _onPointerUpOrCancel(PointerEvent event) {
    final wasCount = _pointers.length;
    _pointers.remove(event.pointer);
    _releaseRipple(event.pointer);
    _cancelLongPress();

    if (_draggingLeft && _pointers.isEmpty) {
      _releaseDraggingLeft();
      return;
    }

    if (wasCount == 2 && _pointers.isEmpty && !_multiMoved) {
      // Quick 2-finger tap -> right click
      widget.onMouseClick('right');
      return;
    }

    if (_pointers.isEmpty && _maxPointers == 1 && !_singleMoved && !_ignoreSingleTouch) {
      if (widget.mode == ControlMode.touch) {
        _sendTouchMoveNow(_lastSinglePos, force: true);
      }
      // Instant 0ms left click (no double-tap zoom delay; fast double-tap = real double-click!)
      widget.onMouseClick('left');
    }
    if (_pointers.isEmpty) {
      _ignoreSingleTouch = false;
    }

    if (_pointers.length == 1) {
      final remaining = _pointers.values.first;
      _downPos = remaining;
      _lastSinglePos = remaining;
      _singleMoved = true; // don't fire accidental click when lifting 2nd finger
    }
  }

  @override
  void dispose() {
    _cancelLongPress();
    _hintDebounce?.cancel();
    _rippleTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            widget.controller.updateLayout(size, widget.videoAspect);
          }
        });

        return AnimatedBuilder(
          animation: widget.controller,
          builder: (context, _) {
            final baseRect = widget.controller.baseVideoRect;
            final zoom = widget.controller.zoom;
            final pan = widget.controller.pan;
            final matrix = Matrix4.identity()
              ..translateByDouble(
                baseRect.left * zoom + pan.dx,
                baseRect.top * zoom + pan.dy,
                0.0,
                1.0,
              )
              ..scaleByDouble(
                zoom,
                zoom,
                1.0,
                1.0,
              );

            final vis = widget.controller.visibleNormRect;
            final showMiniMap = widget.controller.zoom > 1.2 ||
                vis.width < 0.98 ||
                vis.height < 0.98;

            return ClipRect(
              child: Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  Container(color: Colors.black),

                  // Transformed video surface wrapped in OverflowBox so Fill mode
                  // and zoomed pans are NEVER clipped to viewport width/height.
                  if (!baseRect.isEmpty)
                    Transform(
                      transform: matrix,
                      alignment: Alignment.topLeft,
                      child: OverflowBox(
                        alignment: Alignment.topLeft,
                        minWidth: baseRect.width,
                        maxWidth: baseRect.width,
                        minHeight: baseRect.height,
                        maxHeight: baseRect.height,
                        child: SizedBox(
                          width: baseRect.width,
                          height: baseRect.height,
                          child: widget.child,
                        ),
                      ),
                    ),

                  // Zero-delay raw pointer layer:
                  // - 1 finger: instant cursor directly under finger (at ALL zoom levels!) + instant click/double-click
                  // - 2 fingers: pinch-to-zoom, pan camera, or tap for right-click
                  Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: _onPointerDown,
                    onPointerMove: _onPointerMove,
                    onPointerUp: _onPointerUpOrCancel,
                    onPointerCancel: _onPointerUpOrCancel,
                  ),

                  // Monochrome touch feedback indicator (matches screen-recorder orb)
                  if (widget.showTouchEffect && _ripples.isNotEmpty)
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _TouchRipplePainter(
                          ripples: _ripples,
                          nowMs: DateTime.now().millisecondsSinceEpoch,
                        ),
                      ),
                    ),

                  // Draggable interactive mini-map (starts cleanly BELOW 1.0x & Power bar;
                  // bottom grip handle moves it anywhere so it never blocks PC window buttons).
                  if (showMiniMap)
                    () {
                      const mapW = _ViewportMiniMap.mapWidth;
                      const mapTotalH = _ViewportMiniMap.totalHeight;
                      final maxX = math.max(8.0, size.width - mapW - 8.0);
                      final maxY = math.max(8.0, size.height - mapTotalH - 8.0);
                      final rawPos = _miniMapPos ??
                          Offset(
                            (size.width - mapW - 12.0).clamp(8.0, maxX),
                            64.0.clamp(8.0, maxY),
                          );
                      final clampedPos = Offset(
                        rawPos.dx.clamp(8.0, maxX),
                        rawPos.dy.clamp(8.0, maxY),
                      );
                      return Positioned(
                        left: clampedPos.dx,
                        top: clampedPos.dy,
                        child: _ViewportMiniMap(
                          controller: widget.controller,
                          onDragDelta: (delta) {
                            setState(() {
                              final base = _miniMapPos ?? clampedPos;
                              _miniMapPos = Offset(
                                (base.dx + delta.dx).clamp(8.0, maxX),
                                (base.dy + delta.dy).clamp(8.0, maxY),
                              );
                            });
                          },
                        ),
                      );
                    }(),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _TouchRipplePainter extends CustomPainter {
  final List<_TouchRipple> ripples;
  final int nowMs;

  const _TouchRipplePainter({
    required this.ripples,
    required this.nowMs,
  });

  @override
  void paint(Canvas canvas, Size size) {
    for (final r in ripples) {
      final double opacity;
      final double radius;
      if (r.active) {
        final age = ((nowMs - r.createdMs) / 90.0).clamp(0.0, 1.0);
        opacity = 0.95;
        radius = 8.0 + age * 2.5;
      } else {
        final t = ((nowMs - (r.releasedMs ?? nowMs)) / 240.0).clamp(0.0, 1.0);
        final eased = 1.0 - math.pow(1.0 - t, 3).toDouble();
        opacity = 0.95 * (1.0 - eased);
        radius = 10.5 + eased * 8.5;
      }
      if (opacity <= 0.02) continue;

      // Dual-contrast ring (dark outer + crisp white inner) so it stays
      // sharp and unmistakable on BOTH white AND dark PC backgrounds.
      final outerDarkRing = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..color = Colors.black.withValues(alpha: opacity * 0.72);
      canvas.drawCircle(r.pos, radius, outerDarkRing);

      final innerWhiteRing = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = Colors.white.withValues(alpha: opacity * 0.95);
      canvas.drawCircle(r.pos, radius, innerWhiteRing);

      // Tiny exact center pinhole dot to compare directly against cursor tip
      if (r.active) {
        final centerDark = Paint()
          ..color = Colors.black.withValues(alpha: opacity * 0.85);
        canvas.drawCircle(r.pos, 3.0, centerDark);

        final centerWhite = Paint()
          ..color = Colors.white.withValues(alpha: opacity * 0.95);
        canvas.drawCircle(r.pos, 1.6, centerWhite);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TouchRipplePainter oldDelegate) => true;
}

class _ViewportMiniMap extends StatelessWidget {
  static const double mapWidth = 96.0;
  static const double mapHeight = 56.0;
  static const double handleGap = 4.0;
  static const double handleHeight = 20.0;
  static const double totalHeight = mapHeight + handleGap + handleHeight;

  final ZoomViewportController controller;
  final void Function(Offset delta) onDragDelta;

  const _ViewportMiniMap({
    required this.controller,
    required this.onDragDelta,
  });

  @override
  Widget build(BuildContext context) {
    final vis = controller.visibleNormRect;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTapDown: (details) {
            final nx = (details.localPosition.dx / mapWidth).clamp(0.0, 1.0);
            final ny = (details.localPosition.dy / mapHeight).clamp(0.0, 1.0);
            controller.centerOnNormalized(Offset(nx, ny));
          },
          onPanUpdate: (details) {
            final nx = (details.localPosition.dx / mapWidth).clamp(0.0, 1.0);
            final ny = (details.localPosition.dy / mapHeight).clamp(0.0, 1.0);
            controller.centerOnNormalized(Offset(nx, ny));
          },
          child: Container(
            width: mapWidth,
            height: mapHeight,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.62),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white30, width: 1),
            ),
            child: Stack(
              children: [
                Positioned(
                  left: vis.left * mapWidth,
                  top: vis.top * mapHeight,
                  width: (vis.width * mapWidth).clamp(10.0, mapWidth),
                  height: (vis.height * mapHeight).clamp(8.0, mapHeight),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: handleGap),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanUpdate: (details) => onDragDelta(details.delta),
          child: Container(
            width: mapWidth,
            height: handleHeight,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.62),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white30, width: 1),
            ),
            alignment: Alignment.center,
            child: Container(
              width: 32,
              height: 3.5,
              decoration: BoxDecoration(
                color: Colors.white70,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

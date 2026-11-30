import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Pinch-to-zoom for one mushaf page.
///
/// The page is laid out at the zoomed size, so the Arabic is drawn sharp.
/// A single finger scrolls the page list. Two fingers zoom, and one finger
/// pans only after the page is enlarged.
class MushafZoomView extends StatefulWidget {
  const MushafZoomView({
    super.key,
    required this.scale,
    required this.onScale,
    required this.builder,
  });

  final double scale;
  final ValueChanged<double> onScale;
  final Widget Function(BuildContext context, double scale) builder;

  @override
  State<MushafZoomView> createState() => _MushafZoomViewState();
}

class _MushafZoomViewState extends State<MushafZoomView> {
  static const _minScale = 1.0;
  static const _maxScale = 4.0;

  double _scale = 1;
  Offset _pan = Offset.zero;
  double _gestureScale = 1;
  Offset _gesturePan = Offset.zero;
  Offset _gestureFocal = Offset.zero;
  Size _viewport = Size.zero;

  @override
  void initState() {
    super.initState();
    _scale = widget.scale;
  }

  @override
  void didUpdateWidget(covariant MushafZoomView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((widget.scale - _scale).abs() <= 0.001) return;
    final next = widget.scale.clamp(_minScale, _maxScale);
    setState(() {
      if (next <= 1.01 || _scale <= 1.01) {
        _pan = Offset.zero;
      } else {
        _pan = _clampPan(_pan * (next / _scale), next, _viewport);
      }
      _scale = next;
    });
  }

  void _emit(double scale) {
    if ((scale - widget.scale).abs() < 0.001) return;
    widget.onScale(scale);
  }

  Offset _clampPan(Offset pan, double scale, Size view) {
    if (scale <= 1.01 || view.width <= 0 || view.height <= 0) {
      return Offset.zero;
    }
    final maxX = view.width * (scale - 1) / 2;
    final maxY = view.height * (scale - 1) / 2;
    return Offset(pan.dx.clamp(-maxX, maxX), pan.dy.clamp(-maxY, maxY));
  }

  /// Keeps the mushaf point under [startFocal] under [focal] after a zoom.
  Offset _panForFocal({
    required Offset startPan,
    required double startScale,
    required double nextScale,
    required Offset startFocal,
    required Offset focal,
    required Size view,
  }) {
    if (view.width <= 0 || view.height <= 0 || startScale <= 0) {
      return Offset.zero;
    }
    Offset childSize(double scale) =>
        Offset(view.width * scale, view.height * scale);
    final child0 = childSize(startScale);
    final child1 = childSize(nextScale);
    final origin0 = Offset(
      (view.width - child0.dx) / 2 + startPan.dx,
      (view.height - child0.dy) / 2 + startPan.dy,
    );
    final ux = (startFocal.dx - origin0.dx) / child0.dx;
    final uy = (startFocal.dy - origin0.dy) / child0.dy;
    final origin1 = Offset(
      focal.dx - ux * child1.dx,
      focal.dy - uy * child1.dy,
    );
    return _clampPan(
      Offset(
        origin1.dx - (view.width - child1.dx) / 2,
        origin1.dy - (view.height - child1.dy) / 2,
      ),
      nextScale,
      view,
    );
  }

  @override
  Widget build(BuildContext context) {
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        _MushafScaleRecognizer:
            GestureRecognizerFactoryWithHandlers<_MushafScaleRecognizer>(
              () => _MushafScaleRecognizer(
                allowOneFingerPan: () => _scale > 1.01,
              ),
              (recognizer) {
                recognizer.onStart = (details) {
                  _gestureScale = _scale;
                  _gesturePan = _pan;
                  _gestureFocal = details.localFocalPoint;
                };
                recognizer.onUpdate = (details) {
                  if (details.pointerCount < 2 && _gestureScale <= 1.01) return;
                  final view = _viewport == Size.zero
                      ? MediaQuery.sizeOf(context)
                      : _viewport;
                  final nextScale = (_gestureScale * details.scale).clamp(
                    _minScale,
                    _maxScale,
                  );
                  final nextPan = _panForFocal(
                    startPan: _gesturePan,
                    startScale: _gestureScale,
                    nextScale: nextScale,
                    startFocal: _gestureFocal,
                    focal: details.localFocalPoint,
                    view: view,
                  );
                  setState(() {
                    _scale = nextScale;
                    _pan = nextScale <= 1.01 ? Offset.zero : nextPan;
                  });
                  _emit(_scale);
                };
                recognizer.onEnd = (_) {
                  if (_scale <= 1.02) {
                    setState(() {
                      _scale = 1;
                      _pan = Offset.zero;
                    });
                    _emit(1);
                  }
                };
              },
            ),
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final media = MediaQuery.sizeOf(context);
          final width = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : media.width;
          final height = constraints.maxHeight.isFinite
              ? constraints.maxHeight
              : media.height;
          final view = Size(width, height);
          _viewport = view;
          final pan = _clampPan(_pan, _scale, view);
          final childWidth = width * _scale;
          final childHeight = height * _scale;
          final left = (width - childWidth) / 2 + pan.dx;
          final top = (height - childHeight) / 2 + pan.dy;
          return ClipRect(
            child: SizedBox(
              width: width,
              height: height,
              child: Stack(
                children: [
                  Positioned(
                    left: left,
                    top: top,
                    width: childWidth,
                    height: childHeight,
                    child: widget.builder(context, _scale),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MushafScaleRecognizer extends ScaleGestureRecognizer {
  _MushafScaleRecognizer({required this.allowOneFingerPan})
    : super(
        supportedDevices: const {
          PointerDeviceKind.touch,
          PointerDeviceKind.mouse,
          PointerDeviceKind.trackpad,
          PointerDeviceKind.stylus,
        },
      );

  final bool Function() allowOneFingerPan;
  final Set<int> _pointers = {};
  double _oneFingerTravel = 0;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _pointers.add(event.pointer);
    super.addAllowedPointer(event);
  }

  @override
  void rejectGesture(int pointer) {
    _pointers.remove(pointer);
    if (_pointers.length < 2) _oneFingerTravel = 0;
    super.rejectGesture(pointer);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      final tracked = _pointers.remove(event.pointer);
      if (_pointers.isEmpty) _oneFingerTravel = 0;
      if (!tracked) return;
      super.handleEvent(event);
      return;
    }

    if (event is PointerMoveEvent &&
        _pointers.length < 2 &&
        !allowOneFingerPan()) {
      _oneFingerTravel += event.delta.distance;
      if (_oneFingerTravel > kTouchSlop) {
        resolve(GestureDisposition.rejected);
      }
      return;
    }

    super.handleEvent(event);
  }
}

/// Printed Madinah page numbers use Arabic-Indic digits.
String mushafArabicIndic(int value) {
  const digits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  return value
      .toString()
      .split('')
      .map((digit) => digits[math.max(0, int.parse(digit))])
      .join();
}

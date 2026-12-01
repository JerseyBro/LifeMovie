import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';

/// Owns a pinch as soon as the second finger lands, or a single drag when
/// the photo was already magnified at touch-down.
class PinchPanRecognizer extends OneSequenceGestureRecognizer {
  PinchPanRecognizer({
    required this.canPan,
    required this.onBegin,
    required this.onUpdate,
    required this.onEnd,
    this.onTouchDown,
    super.debugOwner,
  });

  final bool Function() canPan;
  final VoidCallback? onTouchDown;
  final void Function(PinchPanBeginDetails details) onBegin;
  final void Function(PinchPanUpdateDetails details) onUpdate;
  final void Function(PinchPanEndDetails details) onEnd;

  final Map<int, Offset> _pointers = {};
  Offset _down = Offset.zero;
  bool _panAtDown = false;
  bool _owned = false;
  bool _lost = false;
  double _span = 0;
  VelocityTracker? _panVelocity;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    startTrackingPointer(event.pointer, event.transform);
    if (_pointers.isEmpty) {
      _panAtDown = canPan();
      _down = event.localPosition;
      _lost = false;
      _owned = false;
      _panVelocity = VelocityTracker.withKind(event.kind)
        ..addPosition(event.timeStamp, event.localPosition);
      onTouchDown?.call();
    }
    _pointers[event.pointer] = event.localPosition;
    if (_lost) {
      resolvePointer(event.pointer, GestureDisposition.rejected);
    } else if (_pointers.length > 1) {
      resolve(GestureDisposition.accepted);
      if (!_lost) {
        _owned = true;
        _rebase(event);
      }
    }
  }

  Offset get _focal =>
      _pointers.values.reduce((a, b) => a + b) / _pointers.length.toDouble();

  double _spread(Offset center) =>
      _pointers.values.fold(0.0, (sum, p) => sum + (p - center).distance) /
      _pointers.length;

  void _rebase(PointerEvent event) {
    final center = _focal;
    final single = _pointers.length == 1;
    _span = _spread(center);
    // Lifting one finger changes the centroid without moving the image. Start
    // a new velocity history here so the lift itself cannot create a fling.
    _panVelocity = single ? VelocityTracker.withKind(event.kind) : null;
    _panVelocity?.addPosition(event.timeStamp, center);
    onBegin(PinchPanBeginDetails(focalPoint: center, isPan: single));
  }

  @override
  void handleEvent(PointerEvent event) {
    if (!_pointers.containsKey(event.pointer)) return;
    if (event is PointerMoveEvent && !_lost) {
      _pointers[event.pointer] = event.localPosition;
      if (_pointers.length == 1) {
        _panVelocity?.addPosition(event.timeStamp, event.localPosition);
      }
      if (!_owned) {
        if ((event.localPosition - _down).distance <=
            computeHitSlop(event.kind, gestureSettings)) {
          return;
        }
        // A second finger may still arrive while neither axis has won.
        if (!_panAtDown) return;
        resolve(GestureDisposition.accepted);
        if (_lost) return;
        _owned = true;
        onBegin(PinchPanBeginDetails(focalPoint: _down, isPan: true));
      }
      final center = _focal;
      final nextSpan = _spread(center);
      final ratio = _span > 0 && nextSpan > 0 ? nextSpan / _span : 1.0;
      _span = nextSpan;
      onUpdate(
        PinchPanUpdateDetails(
          focalPoint: center,
          scaleDelta: ratio,
          pointerCount: _pointers.length,
        ),
      );
    }
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      final single = _pointers.length == 1;
      final cancelled = event is PointerCancelEvent;
      _pointers.remove(event.pointer);
      if (_owned && (single || cancelled)) {
        _owned = false;
        _lost = true;
        onEnd(
          PinchPanEndDetails(
            isPan: single,
            velocity: cancelled
                ? Velocity.zero
                : _panVelocity?.getVelocity() ?? Velocity.zero,
            cancelled: cancelled,
          ),
        );
      } else if (_owned) {
        _rebase(event);
      }
      resolvePointer(event.pointer, GestureDisposition.rejected);
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void rejectGesture(int pointer) {
    // Keep tracking until up: after paging/dismiss has won, a later second
    // pointer must not start a competing zoom in this sequence.
    if (_pointers.containsKey(pointer)) _lost = true;
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'pinch_pan';
}

class PinchPanBeginDetails {
  const PinchPanBeginDetails({required this.focalPoint, required this.isPan});
  final Offset focalPoint;
  final bool isPan;
}

class PinchPanUpdateDetails {
  const PinchPanUpdateDetails({
    required this.focalPoint,
    required this.scaleDelta,
    required this.pointerCount,
  });
  final Offset focalPoint;
  final double scaleDelta;
  final int pointerCount;
}

class PinchPanEndDetails {
  const PinchPanEndDetails({
    required this.velocity,
    required this.isPan,
    this.cancelled = false,
  });
  final Velocity velocity;
  final bool isPan;
  final bool cancelled;
}

/// Only claims a predominantly vertical drag. The first accepted movement is
/// included, and an OS cancellation is distinct from a user lifting a finger.
class ViewerVerticalDragRecognizer extends OneSequenceGestureRecognizer {
  GestureDragStartCallback? onStart;
  GestureDragUpdateCallback? onUpdate;
  GestureDragEndCallback? onEnd;
  GestureDragCancelCallback? onCancel;

  int? _pointer;
  Offset _down = Offset.zero;
  Offset _last = Offset.zero;
  bool _dragging = false;
  VelocityTracker? _velocity;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_pointer != null) return;
    startTrackingPointer(event.pointer, event.transform);
    _pointer = event.pointer;
    _down = _last = event.position;
    _dragging = false;
    _velocity = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.position);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (_pointer != event.pointer) return;
    if (event is PointerMoveEvent) {
      _velocity?.addPosition(event.timeStamp, event.position);
      if (!_dragging) {
        final delta = event.position - _down;
        final slop = computeHitSlop(event.kind, gestureSettings);
        if (delta.dx.abs() <= slop && delta.dy.abs() <= slop) return;
        if (delta.dy.abs() <= delta.dx.abs()) {
          resolve(GestureDisposition.rejected);
          return;
        }
        resolve(GestureDisposition.accepted);
        if (_pointer == null) return;
        _dragging = true;
        onStart?.call(
          DragStartDetails(globalPosition: _down, kind: event.kind),
        );
      }
      final dy = event.position.dy - _last.dy;
      _last = event.position;
      onUpdate?.call(
        DragUpdateDetails(
          globalPosition: event.position,
          delta: Offset(0, dy),
          primaryDelta: dy,
        ),
      );
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      if (_dragging) {
        if (event is PointerCancelEvent) {
          onCancel?.call();
        } else {
          final dy = _velocity?.getVelocity().pixelsPerSecond.dy ?? 0;
          onEnd?.call(
            DragEndDetails(
              velocity: Velocity(pixelsPerSecond: Offset(0, dy)),
              primaryVelocity: dy,
            ),
          );
        }
      }
      resolve(GestureDisposition.rejected);
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void rejectGesture(int pointer) => stopTrackingPointer(pointer);

  @override
  void didStopTrackingLastPointer(int pointer) {
    _pointer = null;
    _velocity = null;
  }

  @override
  String get debugDescription => 'viewer_vertical_drag';
}

/// Uses the framework's primary-button tap arbitration, so pinch, controls,
/// dragging or an OS cancellation can never be reported as completed taps.
class TapSequenceRecognizer extends TapGestureRecognizer {
  TapSequenceRecognizer({
    required VoidCallback onTap,
    required ValueChanged<Offset> onDoubleTap,
    super.debugOwner,
  }) {
    onTapUp = (details) {
      final previous = _lastPosition;
      final doubleTap =
          previous != null &&
          (previous - details.globalPosition).distance <= 48;
      _clearSequence();
      if (doubleTap) {
        onDoubleTap(details.globalPosition);
      } else {
        _lastPosition = details.globalPosition;
        _timeout = Timer(kDoubleTapTimeout, _clearSequence);
        onTap();
      }
    };
  }

  Timer? _timeout;
  Offset? _lastPosition;

  void _clearSequence() {
    _timeout?.cancel();
    _timeout = null;
    _lastPosition = null;
  }

  @override
  void rejectGesture(int pointer) {
    _clearSequence();
    super.rejectGesture(pointer);
  }

  @override
  void dispose() {
    _clearSequence();
    super.dispose();
  }
}

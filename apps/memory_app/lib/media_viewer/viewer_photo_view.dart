import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:memory_app/l10n/app_localizations.dart';
import 'package:memory_app/media_editor/edited_photo.dart';
import 'package:memory_app/media_viewer/viewer_gesture_policy.dart';
import 'package:memory_app/media_viewer/viewer_media_loader.dart';
import 'package:memory_app/media_viewer/viewer_photo_gestures.dart';
import 'package:memory_domain/memory_domain.dart';

/// One fullscreen photo page: progressive thumb->preview layers plus the
/// zoom/pan transform. Gesture ownership stays fixed in the arena
/// across pinch, one-finger continuation and release.
class ViewerPhotoView extends StatefulWidget {
  const ViewerPhotoView({
    super.key,
    required this.loader,
    required this.index,
    required this.asset,
    required this.isActive,
    required this.onZoomChanged,
    required this.onDismissUpdate,
    required this.onDismissEnd,
    this.onDismissCancel,
    required this.onTap,
    required this.onDoubleTap,
    this.initialThumb,
    this.maxZoom = 5.0,
    this.recipe,
    this.livePlaybackBuilder,
  });

  final ViewerMediaLoader loader;
  final int index;
  final MediaAsset asset;
  final bool isActive;
  final ValueChanged<bool> onZoomChanged;
  final ValueChanged<double> onDismissUpdate;
  final ValueChanged<double> onDismissEnd;
  final VoidCallback? onDismissCancel;
  final VoidCallback onTap;
  final VoidCallback onDoubleTap;
  final Uint8List? initialThumb;
  final double maxZoom;

  /// The same non-destructive rendering recipe used by the photo editor.
  final EditRecipe? recipe;
  final WidgetBuilder? livePlaybackBuilder;

  @override
  State<ViewerPhotoView> createState() => _ViewerPhotoViewState();
}

class _ViewerPhotoViewState extends State<ViewerPhotoView>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  Matrix4 _matrix = Matrix4.identity();
  AnimationController? _motion;
  Ticker? _flingTicker;
  bool _zoomed = false;
  bool _holdingLivePhoto = false;
  bool _foreground = true;

  Size _viewport = Size.zero;
  Rect _photo = Rect.zero;
  Uint8List? _measuredPreview;
  double? _decodedAspect;
  Offset _lastFocal = Offset.zero;

  double get _scale => _matrix.storage[0];
  ViewerGesturePolicy get _policy =>
      ViewerGesturePolicy(maxZoom: widget.maxZoom);
  Offset get _translation => Offset(_matrix.storage[12], _matrix.storage[13]);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    widget.loader.addListener(_onMediaChanged);
    _measureLegacyPreview();
  }

  @override
  void didUpdateWidget(ViewerPhotoView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loader != widget.loader) {
      oldWidget.loader.removeListener(_onMediaChanged);
      widget.loader.addListener(_onMediaChanged);
    }
    if (widget.asset.id != oldWidget.asset.id ||
        (!widget.isActive && oldWidget.isActive)) {
      _stopMotion();
      _matrix = Matrix4.identity();
      _zoomed = false;
      _holdingLivePhoto = false;
      _measuredPreview = null;
      _decodedAspect = null;
    }
    if (widget.livePlaybackBuilder == null) _holdingLivePhoto = false;
    _measureLegacyPreview();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (resumed == _foreground) return;
    setState(() {
      _foreground = resumed;
      _holdingLivePhoto = false;
    });
  }

  void _endLivePlayback() {
    if (_holdingLivePhoto) setState(() => _holdingLivePhoto = false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.loader.removeListener(_onMediaChanged);
    _stopMotion();
    super.dispose();
  }

  void _onMediaChanged() {
    _measureLegacyPreview();
    if (mounted) setState(() {});
  }

  // Older rows can lack dimensions. Read the preview header, without
  // decoding another full image or treating a square grid thumb as the photo.
  Future<void> _measureLegacyPreview() async {
    if (!widget.isActive || EditedPhoto.aspectOf(widget.asset) != null) return;
    final bytes = widget.loader.previewFor(widget.index);
    if (bytes == null || identical(bytes, _measuredPreview)) return;
    _measuredPreview = bytes;
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    try {
      buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      if (mounted && identical(bytes, _measuredPreview)) {
        final aspect = descriptor.width / descriptor.height;
        setState(() => _decodedAspect = aspect);
      }
    } on Exception {
      // Keep the viewport bounds until a valid preview is available.
    } finally {
      descriptor?.dispose();
      buffer?.dispose();
    }
  }

  Matrix4 _transform(double scale, Offset translation) => Matrix4.identity()
    ..translateByDouble(translation.dx, translation.dy, 0, 1)
    ..scaleByDouble(scale, scale, 1, 1);

  // Bound each axis using the actual fitted, rotated and cropped photo. If
  // there is still letterboxing, that axis stays centered while the other pans.
  Offset _bound(Offset point, double scale, {bool elastic = false}) {
    double axis(double value, double length, double start, double end) {
      final min = length - end * scale;
      final max = -start * scale;
      if (min >= max) return (min + max) / 2;
      final clamped = value.clamp(min, max).toDouble();
      return elastic ? clamped + (value - clamped) * .3 : clamped;
    }

    return Offset(
      axis(point.dx, _viewport.width, _photo.left, _photo.right),
      axis(point.dy, _viewport.height, _photo.top, _photo.bottom),
    );
  }

  void _updateLayout(Size viewport) {
    if (viewport.isEmpty) return;
    final recipe = widget.recipe;
    var aspect =
        EditedPhoto.aspectOf(widget.asset) ??
        _decodedAspect ??
        viewport.aspectRatio;
    if (recipe?.rotationQuarterTurns.isOdd ?? false) aspect = 1 / aspect;
    final crop = recipe?.crop;
    if (crop != null) aspect *= crop.width / crop.height;
    final fitted = applyBoxFit(
      BoxFit.contain,
      Size(aspect, 1),
      viewport,
    ).destination;
    final photo = Alignment.center.inscribe(fitted, Offset.zero & viewport);
    if (photo == _photo && viewport == _viewport) return;
    final oldPhoto = _photo;
    final oldCenter = _viewport.center(Offset.zero);
    _photo = photo;
    _viewport = viewport;
    if (oldPhoto.isEmpty || _scale <= 1) return;
    // Keep the same point of the photo under the center on rotation.
    _stopMotion();
    final oldPoint = (oldCenter - _translation) / _scale;
    final newPoint = Offset(
      photo.left + (oldPoint.dx - oldPhoto.left) / oldPhoto.width * photo.width,
      photo.top + (oldPoint.dy - oldPhoto.top) / oldPhoto.height * photo.height,
    );
    _matrix = _transform(
      _scale,
      _bound(viewport.center(Offset.zero) - newPoint * _scale, _scale),
    );
  }

  void _syncZoomed(double scale) {
    final next = scale > 1.01;
    if (next != _zoomed) {
      _zoomed = next;
      widget.onZoomChanged(next);
    }
  }

  void _stopMotion() {
    _motion?.stop();
    _motion?.dispose();
    _motion = null;
    _flingTicker?.stop();
    _flingTicker?.dispose();
    _flingTicker = null;
  }

  void _animateTo(Matrix4 target, Duration duration, Curve curve) {
    _stopMotion();
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() => _matrix = target);
      _syncZoomed(_scale);
      return;
    }
    final controller = AnimationController(vsync: this, duration: duration);
    final animation = Matrix4Tween(
      begin: _matrix,
      end: target,
    ).animate(CurvedAnimation(parent: controller, curve: curve));
    void listener() {
      if (!mounted) return;
      setState(() => _matrix = animation.value);
      _syncZoomed(_matrix.getMaxScaleOnAxis());
    }

    animation.addListener(listener);
    controller.addStatusListener((status) {
      if (status == AnimationStatus.completed ||
          status == AnimationStatus.dismissed) {
        animation.removeListener(listener);
        controller.dispose();
        if (identical(_motion, controller)) _motion = null;
      }
    });
    _motion = controller;
    controller.forward();
  }

  void _settleAfterGesture() {
    final target = _scale <= 1.01
        ? Matrix4.identity()
        : _transform(_scale, _bound(_translation, _scale));
    if (target != _matrix) {
      _animateTo(
        target,
        const Duration(milliseconds: 200),
        Curves.easeOutCubic,
      );
    }
  }

  void _handleDoubleTap(Offset position) {
    if (!widget.isActive) return;
    final fill = math.max(
      _viewport.width / _photo.width,
      _viewport.height / _photo.height,
    );
    final scale = _zoomed ? 1.0 : _policy.clampZoom(math.max(2.4, fill));
    final translation = scale == 1
        ? Offset.zero
        : _bound(position * (1 - scale), scale);
    _animateTo(
      _transform(scale, translation),
      const Duration(milliseconds: 240),
      Curves.easeOutCubic,
    );
  }

  void _onPinchUpdate(PinchPanUpdateDetails details) {
    if (!widget.isActive || _viewport.isEmpty) return;
    final next = _policy.clampZoom(_scale * details.scaleDelta);
    final source = (_lastFocal - _translation) / _scale;
    final translation = _bound(
      details.focalPoint - source * next,
      next,
      elastic: true,
    );
    _lastFocal = details.focalPoint;
    setState(() => _matrix = _transform(next, translation));
    _syncZoomed(next);
  }

  void _onPinchEnd(PinchPanEndDetails details) {
    if (!widget.isActive) return;
    final velocity = details.velocity.pixelsPerSecond;
    if (details.isPan &&
        !details.cancelled &&
        _zoomed &&
        velocity.distance > 120 &&
        _translation == _bound(_translation, _scale)) {
      _startFling(velocity);
    } else {
      _settleAfterGesture();
    }
  }

  void _startFling(Offset velocity) {
    _stopMotion();
    final x = FrictionSimulation(0.015, _translation.dx, velocity.dx);
    final y = FrictionSimulation(0.015, _translation.dy, velocity.dy);
    _flingTicker = createTicker((elapsed) {
      final t = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
      final raw = Offset(x.x(t), y.x(t));
      final bounded = _bound(raw, _scale);
      setState(() => _matrix = _transform(_scale, bounded));
      if ((x.isDone(t) || raw.dx != bounded.dx) &&
          (y.isDone(t) || raw.dy != bounded.dy)) {
        _stopMotion();
      }
    })..start();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _updateLayout(constraints.biggest);
      return _buildInteraction();
    },
  );

  Widget _buildInteraction() {
    final l10n = AppLocalizations.of(context)!;
    final preview = widget.loader.previewFor(widget.index);
    final failed =
        widget.loader.isPreviewFailed(widget.index) && preview == null;
    final liveBuilder = widget.livePlaybackBuilder;
    final canPlayLive =
        _foreground && widget.isActive && !_zoomed && liveBuilder != null;
    return Stack(
      fit: StackFit.expand,
      children: [
        Semantics(
          image: true,
          label: liveBuilder == null
              ? l10n.infoTypePhoto
              : l10n.infoTypeLivePhoto,
          hint: canPlayLive ? l10n.livePhotoHold : null,
          onTap: widget.isActive ? widget.onTap : null,
          customSemanticsActions: canPlayLive
              ? {
                  CustomSemanticsAction(
                    label: _holdingLivePhoto
                        ? l10n.livePhotoStop
                        : l10n.livePhotoPlay,
                  ): () =>
                      setState(() => _holdingLivePhoto = !_holdingLivePhoto),
                }
              : null,
          child: RawGestureDetector(
            key: ValueKey((widget.asset.id, widget.isActive)),
            excludeFromSemantics: true,
            behavior: HitTestBehavior.opaque,
            gestures: <Type, GestureRecognizerFactory>{
              if (canPlayLive)
                LongPressGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                      LongPressGestureRecognizer
                    >(LongPressGestureRecognizer.new, (instance) {
                      instance.onLongPress = () =>
                          setState(() => _holdingLivePhoto = true);
                      instance.onLongPressEnd = (_) => _endLivePlayback();
                      instance.onLongPressCancel = _endLivePlayback;
                    }),
              PinchPanRecognizer:
                  GestureRecognizerFactoryWithHandlers<PinchPanRecognizer>(
                    () => PinchPanRecognizer(
                      canPan: () => widget.isActive && _zoomed,
                      onTouchDown: _stopMotion,
                      onBegin: (details) => _lastFocal = details.focalPoint,
                      onUpdate: _onPinchUpdate,
                      onEnd: _onPinchEnd,
                    ),
                    (instance) {},
                  ),
              ViewerVerticalDragRecognizer:
                  GestureRecognizerFactoryWithHandlers<
                    ViewerVerticalDragRecognizer
                  >(() => ViewerVerticalDragRecognizer(), (instance) {
                    instance
                      ..onStart = (_) {}
                      ..onUpdate = (details) {
                        if (widget.isActive) {
                          widget.onDismissUpdate(details.primaryDelta ?? 0);
                        }
                      }
                      ..onEnd = (details) {
                        if (widget.isActive) {
                          widget.onDismissEnd(details.primaryVelocity ?? 0);
                        }
                      }
                      ..onCancel = () {
                        if (widget.isActive) widget.onDismissCancel?.call();
                      };
                  }),
              TapSequenceRecognizer:
                  GestureRecognizerFactoryWithHandlers<TapSequenceRecognizer>(
                    () => TapSequenceRecognizer(
                      onTap: () {
                        if (widget.isActive) widget.onTap();
                      },
                      onDoubleTap: (globalPosition) {
                        if (!widget.isActive) return;
                        widget.onDoubleTap();
                        final box = context.findRenderObject();
                        final local = box is RenderBox
                            ? box.globalToLocal(globalPosition)
                            : Offset.zero;
                        _handleDoubleTap(local);
                      },
                    ),
                    (instance) {},
                  ),
            },
            child: Transform(
              key: const ValueKey('viewer-photo-transform'),
              transform: _matrix,
              child: _buildPhoto(preview),
            ),
          ),
        ),
        if (_holdingLivePhoto && liveBuilder != null)
          ExcludeSemantics(
            child: IgnorePointer(child: Builder(builder: liveBuilder)),
          ),
        if (failed)
          _PreviewError(
            label: l10n.viewerLoadFailed,
            retryLabel: l10n.viewerRetry,
            onRetry: () => widget.loader.retryPreview(widget.index),
          ),
      ],
    );
  }

  Widget _buildPhoto(Uint8List? preview) {
    final thumb = widget.initialThumb ?? widget.loader.thumbFor(widget.index);
    Widget thumbnail() {
      if (thumb == null) return const SizedBox.shrink();
      final aspect = EditedPhoto.aspectOf(widget.asset) ?? _decodedAspect;
      final image = Image.memory(
        thumb,
        key: ValueKey('thumb-${widget.asset.id}'),
        fit: aspect == null ? BoxFit.contain : BoxFit.cover,
        gaplessPlayback: true,
        filterQuality: FilterQuality.low,
      );
      // PhotoKit grid thumbs can already be square crops. Use the same
      // original photo frame as the incoming preview, before the recipe.
      return aspect == null
          ? image
          : Center(
              child: AspectRatio(aspectRatio: aspect, child: image),
            );
    }

    final photo = preview == null
        ? thumbnail()
        : Image(
            key: ValueKey('preview-${widget.asset.id}'),
            image: ResizeImage(
              MemoryImage(preview),
              width: widget.loader.previewPixelSize,
              height: widget.loader.previewPixelSize,
              policy: ResizeImagePolicy.fit,
            ),
            gaplessPlayback: true,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            frameBuilder: (_, image, frame, synchronous) =>
                synchronous || frame != null ? image : thumbnail(),
          );
    final recipe = widget.recipe;
    return recipe == null || recipe.isIdentity
        ? photo
        : EditedPhoto(asset: widget.asset, recipe: recipe, child: photo);
  }
}

class _PreviewError extends StatelessWidget {
  const _PreviewError({
    required this.label,
    required this.retryLabel,
    required this.onRetry,
  });

  final String label;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomCenter,
    child: Padding(
      padding: const EdgeInsets.only(bottom: 96),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.broken_image_outlined,
            color: Colors.white.withValues(alpha: .6),
            size: 32,
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: .7),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: onRetry,
            child: Text(
              retryLabel,
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    ),
  );
}

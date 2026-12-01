import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:memory_app/widgets/media_preview.dart';
import 'package:memory_domain/memory_domain.dart';

/// Identifies a photo within the exact grid, year pair or hero that was tapped.
/// Only mounted tiles have a context; the same asset can appear in other grids.
class PhotoSourceKey extends GlobalKey {
  const PhotoSourceKey(this.group, this.assetId) : super.constructor();

  final BuildContext group;
  final String assetId;

  @override
  bool operator ==(Object other) =>
      other is PhotoSourceKey &&
      identical(group, other.group) &&
      assetId == other.assetId;

  @override
  int get hashCode => Object.hash(identityHashCode(group), assetId);

  Rect? visibleRect() {
    final context = currentContext;
    if (context == null || !context.mounted) return null;
    final box = context.findRenderObject();
    final surface = context
        .findAncestorStateOfType<ScaffoldState>()
        ?.context
        .findRenderObject();
    final overlay = Navigator.of(context).overlay?.context.findRenderObject();
    if (box is! RenderBox ||
        !box.attached ||
        !box.hasSize ||
        surface is! RenderBox ||
        !surface.hasSize ||
        overlay is! RenderBox ||
        box.size.isEmpty) {
      return null;
    }

    // Hit-test the presenting surface (the viewer is above it). Viewport clips,
    // the app bar and bottom navigation can cover an otherwise mounted tile.
    final bounds = Offset.zero & box.size;
    final probes = [
      bounds.center,
      bounds.topCenter + const Offset(0, 1),
      bounds.bottomCenter - const Offset(0, 1),
      bounds.centerLeft + const Offset(1, 0),
      bounds.centerRight - const Offset(1, 0),
    ];
    for (final point in probes) {
      final hit = BoxHitTestResult();
      surface.hitTest(
        hit,
        position: box.localToGlobal(point, ancestor: surface),
      );
      if (!hit.path.any((entry) => identical(entry.target, box))) return null;
    }
    return MatrixUtils.transformRect(box.getTransformTo(overlay), bounds);
  }
}

typedef _Flight = ({Rect tile, Uint8List bytes, double aspect});

/// The route resolves its return destination when popped, after any paging,
/// rotation or relayout. If the current tile isn't visible it fades in place.
class PhotoViewerRoute extends PageRouteBuilder<void> {
  PhotoViewerRoute({
    required WidgetBuilder builder,
    required PhotoSourceKey source,
    required this.assets,
    required bool reduceMotion,
  }) : _sourceGroup = source.group,
       _assetId = source.assetId,
       super(
         opaque: false,
         barrierColor: Colors.transparent,
         transitionDuration: reduceMotion
             ? Duration.zero
             : const Duration(milliseconds: 280),
         reverseTransitionDuration: reduceMotion
             ? Duration.zero
             : const Duration(milliseconds: 220),
         pageBuilder: (context, animation, secondaryAnimation) =>
             builder(context),
       ) {
    if (!reduceMotion) _flight = _visibleFlight();
  }

  static PhotoViewerRoute? of(BuildContext context) {
    final route = ModalRoute.of(context);
    return route is PhotoViewerRoute ? route : null;
  }

  final List<MediaAsset> assets;
  final BuildContext _sourceGroup;
  String _assetId;
  _Flight? _flight;
  double _dragOffset = 0;
  double _dragScale = 1;
  double _backgroundOpacity = 1;
  bool _photoTransformed = false;

  void showAsset(String id) {
    if (_assetId == id) return;
    _assetId = id;
    _flight = null;
  }

  void setPhotoTransformed(bool transformed) => _photoTransformed = transformed;

  void finishDrag({
    required double offsetY,
    required double scale,
    double backgroundOpacity = 1,
  }) {
    _dragOffset = offsetY;
    _dragScale = scale;
    _backgroundOpacity = backgroundOpacity;
  }

  _Flight? _visibleFlight() {
    final bytes = ThumbnailBytesCache.instance.get(_assetId);
    if (bytes == null || bytes.isEmpty) return null;
    final tile = PhotoSourceKey(_sourceGroup, _assetId).visibleRect();
    if (tile == null || tile.isEmpty) return null;
    final asset = assets.firstWhere((asset) => asset.id == _assetId);
    final width = asset.width ?? 0;
    final height = asset.height ?? 0;
    // Unknown dimensions could produce an incorrect crop at the hand-off.
    if (width <= 0 || height <= 0) return null;
    return (tile: tile, bytes: bytes, aspect: width / height);
  }

  @override
  bool didPop(void result) {
    _flight = _photoTransformed ? null : _visibleFlight();
    return super.didPop(result);
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, viewer) {
        // An immediate back action can reverse a still-opening route. Sampling
        // one curve in both directions keeps the in-flight frame continuous.
        final t = Curves.easeInOutCubic.transform(animation.value);
        final flight = _flight;
        final usePhoto = !reduceMotion && flight != null && t < 1;
        // Keep a solid photo on screen during the hand-off. If both layers
        // cross-fade at once the dark background can flash through the image.
        final viewerOpacity = usePhoto ? ((t - .70) / .16).clamp(0.0, 1.0) : t;
        final photoOpacity = ((1 - t) / .14).clamp(0.0, 1.0);
        return LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            Rect? frame;
            if (usePhoto) {
              final contain = applyBoxFit(
                BoxFit.contain,
                Size(flight.aspect, 1),
                size,
              ).destination;
              final full = Rect.fromCenter(
                center: size.center(Offset(0, _dragOffset)),
                width: contain.width * _dragScale,
                height: contain.height * _dragScale,
              );
              frame = Rect.lerp(flight.tile, full, t);
            }
            return Stack(
              fit: StackFit.expand,
              children: [
                if (usePhoto)
                  Positioned.fill(
                    child: ColoredBox(
                      color: Colors.black.withValues(
                        alpha: t * _backgroundOpacity * (1 - viewerOpacity),
                      ),
                    ),
                  ),
                Opacity(
                  key: const ValueKey('viewer-content'),
                  opacity: viewerOpacity,
                  child: viewer,
                ),
                if (frame != null)
                  Positioned.fromRect(
                    rect: frame,
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: photoOpacity,
                        child: Image.memory(
                          flight!.bytes,
                          key: ValueKey('flight-$_assetId'),
                          fit: BoxFit.cover,
                          excludeFromSemantics: true,
                          gaplessPlayback: true,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

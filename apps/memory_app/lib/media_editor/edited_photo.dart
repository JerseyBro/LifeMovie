import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:memory_app/media_editor/edit_render.dart';
import 'package:memory_domain/memory_domain.dart';

/// Uses photo coordinates, independent of the editor or viewer viewport.
class EditedPhoto extends StatelessWidget {
  const EditedPhoto({
    super.key,
    required this.asset,
    required this.recipe,
    required this.child,
  });

  final MediaAsset asset;
  final EditRecipe recipe;
  final Widget child;

  static double? aspectOf(MediaAsset asset) {
    final width = asset.width ?? 0;
    final height = asset.height ?? 0;
    return width > 0 && height > 0 ? width / height : null;
  }

  @override
  Widget build(BuildContext context) {
    Widget result = child;
    final turns = recipe.rotationQuarterTurns % 4;
    final crop = recipe.crop;
    if (turns != 0 || recipe.straightenDegrees != 0 || crop != null) {
      // With legacy missing dimensions, FittedBox uses the decoded image's
      // intrinsic size. Otherwise every progressive layer uses the same rect.
      final aspect = aspectOf(asset);
      if (aspect != null) {
        result = SizedBox(width: 1000, height: 1000 / aspect, child: result);
      }
      if (turns != 0) result = RotatedBox(quarterTurns: turns, child: result);
      if (recipe.straightenDegrees != 0) {
        result = ClipRect(
          child: _Straighten(
            angle: straightenRadians(recipe.straightenDegrees),
            child: result,
          ),
        );
      }
      if (crop != null) {
        // Align expresses an offset as a fraction of the *remaining* space.
        double axis(double offset, double fraction) =>
            fraction >= 1 ? 0 : 2 * (offset / (1 - fraction)).clamp(0, 1) - 1;
        result = ClipRect(
          child: Align(
            alignment: Alignment(
              axis(crop.left, crop.width),
              axis(crop.top, crop.height),
            ),
            widthFactor: crop.width,
            heightFactor: crop.height,
            child: result,
          ),
        );
      }
      result = SizedBox.expand(
        child: FittedBox(fit: BoxFit.contain, child: result),
      );
    }
    if (!recipe.adjustments.isIdentity || recipe.filter != EditFilter.none) {
      result = ColorFiltered(
        colorFilter: ColorFilter.matrix(
          colorMatrixFor(recipe.adjustments, recipe.filter),
        ),
        child: result,
      );
    }
    return result;
  }
}

// The required zoom to keep every corner filled depends on the actual
// rotated photo bounds, including for legacy assets without pixel dimensions.
class _Straighten extends SingleChildRenderObjectWidget {
  const _Straighten({required this.angle, required super.child});
  final double angle;

  @override
  _StraightenTransform createRenderObject(BuildContext context) =>
      _StraightenTransform(angle);
  @override
  void updateRenderObject(
    BuildContext context,
    _StraightenTransform renderObject,
  ) {
    renderObject.angle = angle;
  }
}

class _StraightenTransform extends RenderTransform {
  _StraightenTransform(this._angle)
    : super(transform: Matrix4.identity(), alignment: Alignment.center);
  double _angle;
  set angle(double value) {
    if (_angle == value) return;
    _angle = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    super.performLayout();
    if (size.isEmpty) return;
    final aspect = size.width / size.height;
    final scale =
        math.cos(_angle).abs() +
        math.sin(_angle).abs() * math.max(aspect, 1 / aspect);
    transform = Matrix4.rotationZ(_angle)..scaleByDouble(scale, scale, 1, 1);
  }
}

import 'package:flutter/material.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_app/media_editor/edit_recipe_store.dart';
import 'package:memory_app/media_viewer/media_viewer_page.dart';
import 'package:memory_app/media_viewer/photo_open_transition.dart';
import 'package:memory_app/widgets/media_preview.dart';
import 'package:memory_domain/memory_domain.dart';

void openPhotoViewer(
  BuildContext context, {
  required List<MediaAsset> assets,
  required int index,
  required PhotoSourceKey source,
  required MediaRepository repository,
  EditRecipeStore? editStore,
  String? memoryScopeLabel,
}) {
  if (assets.isEmpty) return;
  final thumb = ThumbnailBytesCache.instance.get(source.assetId);
  Navigator.of(context).push(
    PhotoViewerRoute(
      source: source,
      assets: assets,
      reduceMotion: MediaQuery.disableAnimationsOf(context),
      builder: (_) => MediaViewerPage(
        repository: repository,
        assets: assets,
        initialIndex: index,
        initialThumb: thumb,
        memoryScopeLabel: memoryScopeLabel,
        editStore: editStore,
      ),
    ),
  );
}

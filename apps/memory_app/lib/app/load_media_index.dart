import 'package:flutter/foundation.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_domain/memory_domain.dart';

/// The app publishes assets and their counts together, after the entire
/// authorized snapshot has been restored or reconciled.
Future<({List<MediaAsset> assets, MediaIndexStats stats})?> loadMediaIndex(
  MediaRepository repository, {
  required PersistentMediaIndex? persistent,
  required ScanCancellationToken cancellation,
  required ValueChanged<IndexProgress> onProgress,
}) async {
  if (persistent != null) {
    var assets = await persistent.restoreVerifiedAssets(
      repository,
      cancellationToken: cancellation,
    );
    if (cancellation.isCancelled) return null;
    if (assets == null) {
      final result = await persistent.reconcile(
        repository,
        cancellationToken: cancellation,
        onProgress: onProgress,
      );
      if (result.cancelled || cancellation.isCancelled) return null;
      if (result.failure case final failure?) throw failure;
      assets = await persistent.allAssetsPaged();
    }
    if (assets.length > 50000) {
      debugPrint('Library exceeds 50K; paged full set (${assets.length}).');
    }
    return (assets: assets, stats: await persistent.stats());
  }

  final index = MediaIndex();
  await index.reconcile(
    repository,
    cancellationToken: cancellation,
    onProgress: onProgress,
  );
  if (cancellation.isCancelled) return null;
  final assets = index.assets;
  return (
    assets: assets,
    stats: MediaIndexStats(
      total: assets.length,
      photos: assets
          .where(
            (a) => a.type == MediaType.image || a.type == MediaType.livePhoto,
          )
          .length,
      videos: assets.where((a) => a.type == MediaType.video).length,
      livePhotos: assets.where((a) => a.isLivePhoto).length,
      favorites: assets.where((a) => a.isFavorite).length,
      placeClusterCount: assets.any((a) => a.location != null) ? 1 : 0,
    ),
  );
}

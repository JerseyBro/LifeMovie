import 'package:ai_gateway/ai_gateway.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_app/l10n/app_localizations.dart';
import 'package:memory_app/media_editor/edit_recipe_store.dart';
import 'package:memory_app/media_viewer/open_photo_viewer.dart';
import 'package:memory_app/media_viewer/photo_open_transition.dart';
import 'package:memory_app/presentation/select_year_pair.dart';
import 'package:memory_app/presentation/memory_candidate_copy_mapper.dart';
import 'package:memory_app/widgets/media_preview.dart';
import 'package:memory_app/widgets/story_year_pair.dart';
import 'package:memory_domain/memory_domain.dart';
import 'package:memory_engine/memory_engine.dart';

/// Story detail V2: hero, title, time/place/count, summary,
/// highlights grid, year timeline, metadata-light, feedback slot.
///
/// Every visible photo opens fullscreen viewer V3 at the tapped index with a
/// zoom-continuity open transition (ADR_MEDIA_VIEWER_ARCHITECTURE).
class MemoryDetailPage extends StatelessWidget {
  const MemoryDetailPage({
    super.key,
    required this.candidate,
    required this.allAssets,
    required this.representativeAssets,
    required this.onBack,
    required this.ai,
    required this.repository,
    required this.ranker,
    required this.contextAssets,
    this.editStore,
    this.storyActions,
  });

  final MemoryCandidate candidate;
  final List<MediaAsset> allAssets;
  final List<MediaAsset> representativeAssets;
  final VoidCallback onBack;
  final AiService ai;
  final MediaRepository repository;
  final MemoryRanker ranker;
  final List<MediaAsset> contextAssets;
  final EditRecipeStore? editStore;
  final Widget? storyActions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final photos = allAssets
        .where(
          (a) => a.type == MediaType.image || a.type == MediaType.livePhoto,
        )
        .length;
    final videos = allAssets.where((a) => a.type == MediaType.video).length;
    final hasLocation = allAssets.any((a) => a.location != null);
    final breakdown = kDebugMode
        ? ranker.explain(candidate, MemoryContext(assets: contextAssets))
        : null;
    final byYear = _assetsByYear(allAssets);
    final fact = const MemoryCandidateCopyMapper().storyFact(
      candidate.type,
      byYear,
      l10n,
      MaterialLocalizations.of(context).formatCompactDate,
    );
    final pair = selectYearPair(candidate.type, allAssets);
    final highlights = representativeAssets.take(12).toList();

    void open(PhotoSourceKey source, List<MediaAsset> assets, int index) {
      openPhotoViewer(
        context,
        assets: assets,
        index: index,
        source: source,
        repository: repository,
        editStore: editStore,
        memoryScopeLabel: const MemoryCandidateCopyMapper()
            .map(candidate, l10n)
            .title,
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: onBack),
        title: Text(l10n.detailTitle),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.large),
        children: [
          if (pair.isNotEmpty) ...[
            AspectRatio(
              aspectRatio: 1.65,
              child: StoryYearPair(
                assets: pair,
                repository: repository,
                onOpen: (source, index) => open(source, pair, index),
              ),
            ),
            const SizedBox(height: AppSpacing.small),
            Text(
              l10n.yearPairTitle,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ] else if (representativeAssets.isNotEmpty)
            GestureDetector(
              key: PhotoSourceKey(context, representativeAssets.first.id),
              onTap: () => open(
                PhotoSourceKey(context, representativeAssets.first.id),
                representativeAssets,
                0,
              ),
              child: AspectRatio(
                aspectRatio: 4 / 3,
                child: MediaPreview(
                  repository: repository,
                  assetId: representativeAssets.first.id,
                  size: detailPreviewSize,
                  usePreview: true,
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.large),
          Text(
            const MemoryCandidateCopyMapper().map(candidate, l10n).title,
            style: Theme.of(context).textTheme.displaySmall,
          ),
          ?storyActions,
          const SizedBox(height: AppSpacing.small),
          Text(
            _dateRange(candidate),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.small),
          Text('${l10n.detailPhotos(photos)} · ${l10n.detailVideos(videos)}'),
          if (hasLocation) Text(l10n.detailLocationHint),
          if (fact != null) ...[
            const SizedBox(height: AppSpacing.medium),
            Text(fact, style: Theme.of(context).textTheme.bodyLarge),
          ],
          const SizedBox(height: AppSpacing.large),
          _ThumbnailGrid(
            repository: repository,
            assets: highlights,
            onOpen: open,
          ),
          const SizedBox(height: AppSpacing.large),
          Text(
            l10n.detailTimeline,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          ...byYear.entries.map(
            (entry) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TimelineYearLabel(year: entry.key),
                _ThumbnailGrid(
                  repository: repository,
                  assets: entry.value.take(6).toList(),
                  onOpen: open,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.large),
          if (breakdown != null) ...[
            const Divider(height: AppSpacing.xLarge),
            Text(
              'Debug: ${candidate.type.name}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            ...candidate.reasons.map(
              (reason) => ListTile(dense: true, title: Text(reason)),
            ),
            Text('Score ${breakdown.finalScore.toStringAsFixed(1)}'),
            ...breakdown.factors.entries.map(
              (entry) => ListTile(
                dense: true,
                title: Text(entry.key),
                trailing: Text(entry.value.toStringAsFixed(1)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ThumbnailGrid extends StatelessWidget {
  const _ThumbnailGrid({
    required this.repository,
    required this.assets,
    required this.onOpen,
  });

  final MediaRepository repository;
  final List<MediaAsset> assets;
  final void Function(PhotoSourceKey source, List<MediaAsset> assets, int index)
  onOpen;

  @override
  Widget build(BuildContext context) => GridView.builder(
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    itemCount: assets.length,
    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 3,
      mainAxisSpacing: AppSpacing.small,
      crossAxisSpacing: AppSpacing.small,
    ),
    itemBuilder: (_, index) {
      final source = PhotoSourceKey(context, assets[index].id);
      return KeyedSubtree(
        key: source,
        child: MediaPreviewTile(
          key: ValueKey(assets[index].id),
          repository: repository,
          assetId: assets[index].id,
          size: gridPreviewSize,
          onTap: () => onOpen(source, assets, index),
        ),
      );
    },
  );
}

String _dateRange(MemoryCandidate c) {
  final start = c.period.start;
  final end = c.period.end;
  return '${start.year}.${start.month}.${start.day} — ${end.year}.${end.month}.${end.day}';
}

Map<int, List<MediaAsset>> _assetsByYear(List<MediaAsset> assets) {
  final result = <int, List<MediaAsset>>{};
  for (final asset in assets) {
    if (asset.type == MediaType.audio) continue;
    final year = asset.creationDate?.year;
    if (year == null) continue;
    (result[year] ??= []).add(asset);
  }
  for (final group in result.values) {
    group.sort((a, b) => a.creationDate!.compareTo(b.creationDate!));
  }
  return Map.fromEntries(
    result.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
  );
}

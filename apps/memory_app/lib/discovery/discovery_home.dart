import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_app/discovery/discovery_controller.dart';
import 'package:memory_app/discovery/discovery_sections.dart';
import 'package:memory_app/discovery/place_label_resolver.dart';
import 'package:memory_app/discovery/visible_recommendation.dart';
import 'package:memory_app/l10n/app_localizations.dart';
import 'package:memory_app/presentation/memory_candidate_copy_mapper.dart';
import 'package:memory_app/widgets/media_preview.dart';
import 'package:memory_app/widgets/memory_card.dart';
import 'package:memory_app/widgets/story_year_pair.dart';
import 'package:memory_domain/memory_domain.dart';
import 'package:memory_engine/memory_engine.dart';

/// Memory Discovery Home (For You).
///
/// 第一屏只突出一个最值得看的 Memory（Hero），随后是按真实数据出现的
/// Explore 维度（地点/人物/旅途/年份/初见/相聚/变化）与 Memory Cards。
/// 禁止 score / rule / AI badge / 技术标签。
class DiscoveryHome extends StatefulWidget {
  const DiscoveryHome({
    super.key,
    required this.controller,
    required this.repository,
    required this.placeLabels,
    required this.stats,
    required this.onOpenCandidate,
    required this.onRetryScan,
    required this.onFeedback,
    this.active = true,
    this.onImpression,
  });

  final DiscoveryController controller;
  final MediaRepository repository;
  final PlaceLabelResolver placeLabels;
  final MediaIndexStats? stats;
  final ValueChanged<MemoryCandidate> onOpenCandidate;
  final VoidCallback onRetryScan;
  final bool active;
  final void Function(MemoryCandidate candidate, int rank)? onImpression;
  final Future<void> Function(MemoryCandidate candidate, List<String> labels)?
  onFeedback;

  @override
  State<DiscoveryHome> createState() => _DiscoveryHomeState();
}

class _DiscoveryHomeState extends State<DiscoveryHome> {
  final _seen = <String>{};

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.controller;
    final repository = widget.repository;
    final onOpenCandidate = widget.onOpenCandidate;
    final onRetryScan = widget.onRetryScan;
    final onFeedback = widget.onFeedback;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final dimensions = controller.dimensions();
        final filtered = controller.hasActiveFilters;
        final hero = filtered ? null : controller.feedCandidates.firstOrNull;
        final visible = controller.visibleCandidates().where(
          (c) => c.id != hero?.id,
        );
        final ranks = {
          for (final (i, c) in controller.feedCandidates.indexed) c.id: i + 1,
        };
        Widget track(MemoryCandidate candidate, Widget child) {
          final rank = ranks[candidate.id];
          final onImpression = widget.onImpression;
          if (filtered || rank == null || onImpression == null) return child;
          return VisibleRecommendation(
            key: ValueKey(candidate.id),
            active: widget.active,
            onVisible: () {
              if (_seen.add(candidate.id)) onImpression(candidate, rank);
            },
            child: child,
          );
        }

        Widget storyRow(String title, List<MemoryCandidate> items, int limit) {
          final stories = items
              .where((item) => item.id != hero?.id)
              .take(limit);
          if (stories.isEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.large),
            child: ExploreRow(
              title: title,
              children: [
                for (final candidate in stories)
                  track(
                    candidate,
                    MemoryCandidateTile(
                      repository: repository,
                      candidate: candidate,
                      onTap: () => onOpenCandidate(candidate),
                    ),
                  ),
              ],
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: () async => onRetryScan(),
          child: ListView(
            key: ValueKey(filtered),
            padding: const EdgeInsets.all(AppSpacing.large),
            children: [
              if (!filtered)
                Text(
                  l10n.discoverForYou,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              const SizedBox(height: AppSpacing.xSmall),
              if (hero != null) ...[
                track(
                  hero,
                  _HeroMemory(
                    repository: repository,
                    candidate: hero,
                    yearPair: controller.heroYearPair,
                    onTap: () => onOpenCandidate(hero),
                  ),
                ),
                const SizedBox(height: AppSpacing.large),
              ] else if (!filtered)
                _EmptyDiscover(onRetry: onRetryScan),
              if (dimensions != null && !filtered)
                storyRow(l10n.sectionRecent, dimensions.recentDiscoveries, 4),
              if (!filtered &&
                  dimensions != null &&
                  dimensions.places.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.large),
                _PlacesRow(
                  repository: repository,
                  places: dimensions.places,
                  placeLabels: widget.placeLabels,
                  onOpen: (place) {
                    controller.clearFilters();
                    controller.togglePlace(place.placeId);
                  },
                ),
              ],
              if (!filtered &&
                  dimensions != null &&
                  dimensions.hasPersonData &&
                  dimensions.people.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.large),
                ExploreRow(
                  title: l10n.sectionPeople,
                  children: [
                    for (final person in dimensions.people.take(10))
                      _PersonCard(
                        repository: repository,
                        person: person,
                        onTap: () {
                          controller.clearFilters();
                          controller.togglePerson(person.personId);
                        },
                      ),
                  ],
                ),
              ],
              if (dimensions != null && !filtered)
                storyRow(l10n.sectionTrips, dimensions.trips, 10),
              if (!filtered &&
                  dimensions != null &&
                  dimensions.years.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.large),
                Text(
                  l10n.sectionYears,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.small),
                Wrap(
                  spacing: AppSpacing.xSmall,
                  runSpacing: AppSpacing.xSmall,
                  children: [
                    for (final year in dimensions.years.keys.take(8))
                      ActionChip(
                        label: Text('$year · ${dimensions.years[year]}'),
                        onPressed: () {
                          controller.clearFilters();
                          controller.toggleYear(year);
                        },
                      ),
                  ],
                ),
              ],
              if (dimensions != null && !filtered) ...[
                storyRow(
                  l10n.sectionFirstMemories,
                  dimensions.firstMemories,
                  10,
                ),
                storyRow(l10n.sectionTogether, dimensions.annualTogether, 10),
                storyRow(l10n.sectionEvolution, dimensions.evolutions, 10),
              ],
              if (filtered || visible.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.large),
                Text(
                  filtered ? l10n.filterSheetTitle : l10n.discoverStories,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ],
              if (controller.hasActiveFilters) ...[
                ActiveFilterChips(
                  query: controller.query,
                  placeLabels: widget.placeLabels.knownLabels(
                    dimensions?.places ?? const [],
                  ),
                  onRemove: controller.removeFilter,
                  onClearAll: controller.resetToRecommendations,
                ),
                SortBar(
                  sort: controller.query.sort,
                  onSort: controller.setSort,
                ),
              ],
              const SizedBox(height: AppSpacing.small),
              if (visible.isEmpty && controller.hasActiveFilters)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: AppSpacing.xLarge,
                  ),
                  child: Text(
                    l10n.discoverNoResults,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                )
              else
                ...visible.map(
                  (candidate) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.large),
                    child: track(
                      candidate,
                      MemoryCard(
                        candidate: candidate,
                        repository: repository,
                        thumbnailAssetId:
                            candidate.representativeMediaIds.firstOrNull ??
                            candidate.mediaIds.firstOrNull,
                        onFeedback: kDebugMode && onFeedback != null
                            ? (labels) => onFeedback(candidate, labels)
                            : null,
                        onTap: () => onOpenCandidate(candidate),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _HeroMemory extends StatelessWidget {
  const _HeroMemory({
    required this.repository,
    required this.candidate,
    required this.yearPair,
    required this.onTap,
  });

  final MediaRepository repository;
  final MemoryCandidate candidate;
  final List<MediaAsset> yearPair;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final copy = const MemoryCandidateCopyMapper().map(candidate, l10n);
    final coverId =
        candidate.representativeMediaIds.firstOrNull ??
        candidate.mediaIds.firstOrNull;
    return Card(
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.hero),
      ),
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 320,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (yearPair.isNotEmpty)
                StoryYearPair(assets: yearPair, repository: repository)
              else
                MediaPreview(
                  repository: repository,
                  assetId: coverId,
                  size: feedPreviewSize,
                  borderRadius: 0,
                ),
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: .75),
                      ],
                      stops: const [.45, 1],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: AppSpacing.large,
                right: AppSpacing.large,
                bottom: AppSpacing.large,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      copy.title,
                      style: Theme.of(
                        context,
                      ).textTheme.headlineSmall?.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: AppSpacing.xSmall),
                    Text(
                      copy.subtitle,
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: AppSpacing.medium),
                    Text(
                      '${l10n.discoverContinue} →',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlacesRow extends StatelessWidget {
  const _PlacesRow({
    required this.repository,
    required this.places,
    required this.placeLabels,
    required this.onOpen,
  });

  final MediaRepository repository;
  final List<DiscoveryPlaceSummary> places;
  final PlaceLabelResolver placeLabels;
  final ValueChanged<DiscoveryPlaceSummary> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.sectionPlaces, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: AppSpacing.small),
        SizedBox(
          height: 190,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: places.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.small),
            itemBuilder: (context, index) {
              final place = places[index];
              return FutureBuilder<String>(
                future: placeLabels.labelFor(place),
                builder: (context, snapshot) {
                  final label = snapshot.data;
                  return _PlaceCard(
                    repository: repository,
                    place: place,
                    label: label,
                    placeCountLabel: l10n.placeAssetCount(place.assetCount),
                    onTap: () => onOpen(place),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _PlaceCard extends StatelessWidget {
  const _PlaceCard({
    required this.repository,
    required this.place,
    required this.label,
    required this.placeCountLabel,
    required this.onTap,
  });

  final MediaRepository repository;
  final DiscoveryPlaceSummary place;
  final String? label;
  final String placeCountLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 160,
      child: Card(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 100,
                width: double.infinity,
                child: MediaPreview(
                  repository: repository,
                  assetId: place.coverAssetId,
                  size: feedPreviewSize,
                  borderRadius: 0,
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.small),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label ?? placeCountLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (label != null)
                      Text(
                        placeCountLabel,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PersonCard extends StatelessWidget {
  const _PersonCard({
    required this.repository,
    required this.person,
    required this.onTap,
  });

  final MediaRepository repository;
  final DiscoveryPersonSummary person;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SizedBox(
      width: 120,
      child: Card(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 110,
                width: double.infinity,
                child: MediaPreview(
                  repository: repository,
                  assetId: person.coverAssetId,
                  size: feedPreviewSize,
                  borderRadius: 0,
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.small),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.personNeutralLabel,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      l10n.personPhotoCount(person.assetCount),
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyDiscover extends StatelessWidget {
  const _EmptyDiscover({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.large),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.emptyFeedTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.small),
            Text(l10n.emptyFeedSubtitle),
            const SizedBox(height: AppSpacing.medium),
            FilledButton(onPressed: onRetry, child: Text(l10n.onboardingRetry)),
          ],
        ),
      ),
    );
  }
}

import 'dart:async';
import 'dart:io';

import 'package:analytics/analytics.dart';
import 'package:ai_gateway/ai_gateway.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_app/app/library_access_page.dart';
import 'package:memory_app/app/load_media_index.dart';
import 'package:memory_app/discovery/discovery_controller.dart';
import 'package:memory_app/discovery/discovery_home.dart';
import 'package:memory_app/discovery/place_label_resolver.dart';
import 'package:memory_app/l10n/app_localizations.dart';
import 'package:memory_app/media_editor/edit_recipe_store.dart';
import 'package:memory_app/media_viewer/open_photo_viewer.dart';
import 'package:memory_app/media_viewer/photo_open_transition.dart';
import 'package:memory_app/memory_detail/memory_detail_page.dart';
import 'package:memory_app/screens/memory_lab_page.dart';
import 'package:memory_app/search/search_page.dart';
import 'package:memory_app/story_library/story_library.dart';
import 'package:memory_app/story_library/story_library_page.dart';
import 'package:memory_app/timeline/timeline_page.dart';
import 'package:memory_app/widgets/media_preview.dart';
import 'package:memory_domain/memory_domain.dart';
import 'package:memory_engine/memory_engine.dart';
import 'package:path_provider/path_provider.dart';

/// Composition root + navigation shell.
///
/// Tabs: 发现 (Discover, always first) / 时光 (Timeline) / 搜索 (Search).
class MemoryAppRoot extends StatefulWidget {
  const MemoryAppRoot({
    super.key,
    this.repository,
    this.persistentIndex,
    this.analytics,
    this.ai,
    this.storyLibrary,
  });

  final MediaRepository? repository;
  final PersistentMediaIndex? persistentIndex;
  final Analytics? analytics;
  final AiService? ai;
  final StoryLibrary? storyLibrary;

  @override
  State<MemoryAppRoot> createState() => _MemoryAppRootState();
}

class _MemoryAppRootState extends State<MemoryAppRoot>
    with WidgetsBindingObserver {
  late final MediaRepository repository =
      widget.repository ??
      (Platform.isIOS ? PhotoKitMediaRepository() : MockMediaRepository());
  late final PersistentMediaIndex? persistentIndex =
      widget.persistentIndex ??
      (Platform.isIOS ? PersistentMediaIndex.appDatabase() : null);
  late final Analytics analytics = widget.analytics ?? const DebugAnalytics();
  late final AiService ai = widget.ai ?? const MockAiProvider();

  final DiscoveryController discoveryController = DiscoveryController();
  late final PlaceLabelResolver placeLabels = PlaceLabelResolver(repository);

  StoryLibrary? _library;
  Future<void>? _storesReady;
  Future<void> _scanQueue = Future.value();
  ScanCancellationToken? _activeScan;
  int _accessRevision = 0;
  bool _checkingAccess = true;
  bool _backgrounded = false;
  int _foregroundEpoch = 0;
  OverlayEntry? _privacyCover;
  Future<void> _closingRoutes = Future.value();
  final _firstCardClock = Stopwatch()..start();
  final _impressions = <String, int>{};
  final _opened = <String>{};
  final MemoryCandidateDeduplicator deduplicator =
      const MemoryCandidateDeduplicator();
  final FeedDiversityController diversity = const FeedDiversityController();
  final MemorySensitivityGuard sensitivityGuard =
      const MemorySensitivityGuard();

  MemoryEvaluationStore evaluationStore = InMemoryMemoryEvaluationStore();
  EditRecipeStore editStore = EditRecipeStore.inMemory();
  MemoryIntelligenceConfig intelligenceConfig =
      const MemoryIntelligenceConfig();
  Set<String> enabledRules = {
    'DateClusterRule',
    'SamePlaceRule',
    'YearRecapRule',
    'SamePlaceAcrossYearsRule',
    'FirstMemoryRule',
    'TravelStoryRule',
    'PersonTimelineRule',
    'AnnualTogetherRule',
    'LongTermEvolutionRule',
  };

  MediaPermissionStatus permission = MediaPermissionStatus.notDetermined;
  List<MediaAsset> indexedAssets = const [];
  List<MemoryCandidate> rawCandidates = const [];
  List<MemoryCandidate> rankedCandidates = const [];
  List<MemoryCandidate> feedCandidates = const [];
  MediaIndexStats? stats;
  IndexProgress? progress;
  bool onboardingComplete = false;
  bool scanning = false;
  bool _failed = false;
  List<MemoryCandidate> _deduplicated = const [];
  int _tab = 0;

  MemoryRanker get ranker => WeightedMemoryRanker(
    weights: intelligenceConfig.rankingWeights,
    sensitivityGuard: sensitivityGuard,
  );

  @override
  void initState() {
    super.initState();
    discoveryController.onOpenCandidate = _openCandidate;
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refreshAccess());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _activeScan?.cancel();
    _library?.removeListener(_publishStories);
    if (widget.storyLibrary == null) _library?.dispose();
    _removeCover();
    placeLabels.dispose();
    discoveryController.dispose();
    unawaited(_scanQueue.then((_) => persistentIndex?.close()));
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && !_backgrounded) {
      _backgrounded = true;
      _accessRevision++;
      _activeScan?.cancel();
      // Cover the entire navigator, including an open viewer or editor.
      _foregroundEpoch++;
      if (_privacyCover == null) {
        final cover = OverlayEntry(
          builder: (_) => const BlockSemantics(child: LibraryAccessCheck()),
        );
        _privacyCover = cover;
        Overlay.of(context, rootOverlay: true).insert(cover);
        setState(() {});
      }
    } else if (state == AppLifecycleState.resumed && _backgrounded) {
      _backgrounded = false;
      unawaited(_resume());
    }
  }

  void _removeCover() {
    final cover = _privacyCover;
    if (cover == null) return;
    cover.remove();
    cover.dispose();
    _privacyCover = null;
  }

  Future<void> _resume() async {
    final foreground = _foregroundEpoch;
    final revision = ++_accessRevision;
    try {
      final status = await repository.getPermissionStatus();
      if (!mounted || revision != _accessRevision) return;
      if (onboardingComplete &&
          !scanning &&
          !_failed &&
          status == permission &&
          await matchesAccessibleSnapshot(
            repository,
            indexedAssets,
            cancelled: () => !mounted || revision != _accessRevision,
          )) {
        return;
      }
      if (!mounted || revision != _accessRevision) return;
      await _refreshAccess(knownStatus: status);
    } on Object {
      if (!mounted || revision != _accessRevision) return;
      _clearContent();
      setState(() {
        _checkingAccess = false;
        _failed = true;
      });
    } finally {
      await _closingRoutes;
      if (mounted &&
          foreground == _foregroundEpoch &&
          !_backgrounded &&
          !_checkingAccess) {
        _removeCover();
        setState(() {});
      }
    }
  }

  // Old detail routes may still contain media that was removed in Settings.
  void _clearContent() {
    final closing = <Future<dynamic>>[];
    Navigator.of(context).popUntil((route) {
      if (!route.isFirst && route is TransitionRoute) {
        closing.add(route.completed);
      }
      return route.isFirst;
    });
    _closingRoutes = Future.wait(closing);
    ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
    ThumbnailBytesCache.instance.clear();
    setState(() {
      _checkingAccess = true;
      onboardingComplete = false;
      scanning = false;
      _failed = false;
      indexedAssets = const [];
      rawCandidates = const [];
      rankedCandidates = const [];
      _deduplicated = const [];
      feedCandidates = const [];
      stats = null;
      progress = null;
      _tab = 0;
    });
    discoveryController.clearFilters();
    _library?.updateCandidates(const []);
  }

  Future<void> _prepareStores() async {
    if (_library != null) return;
    StoryLibrary? library = widget.storyLibrary;
    if (library == null) {
      try {
        final dir = await getApplicationSupportDirectory();
        evaluationStore = JsonFileMemoryEvaluationStore(
          File('${dir.path}/memory_evaluations.json'),
        );
        editStore = EditRecipeStore(
          File('${dir.path}/lifemovie_edit_recipes.json'),
        );
        library = StoryLibrary(
          File('${dir.path}/lifemovie_story_library.json'),
        );
      } on Exception {
        // Unsupported platforms use the mock library. iOS must restore its
        // actual choices before it can safely recommend any stories.
        if (Platform.isIOS) rethrow;
        library = StoryLibrary.inMemory();
      }
    }
    try {
      await library.load();
    } catch (_) {
      if (widget.storyLibrary == null) library.dispose();
      rethrow;
    }
    if (!mounted) {
      if (widget.storyLibrary == null) library.dispose();
      return;
    }
    _library = library..addListener(_publishStories);
  }

  Future<void> _refreshAccess({
    Future<MediaPermissionStatus> Function()? changeAccess,
    MediaPermissionStatus? knownStatus,
  }) async {
    final revision = ++_accessRevision;
    _activeScan?.cancel();
    if (!_checkingAccess || _failed) _clearContent();
    try {
      final status =
          knownStatus ??
          await (changeAccess ?? repository.getPermissionStatus)();
      if (!mounted) return;
      if (revision != _accessRevision) {
        // A system picker may finish after an intervening background/restore.
        if (changeAccess != null && !_backgrounded) await _refreshAccess();
        return;
      }
      _trackPermission(status);
      final allowed =
          status == MediaPermissionStatus.authorized ||
          status == MediaPermissionStatus.limited;
      if (allowed) {
        try {
          await (_storesReady ??= _prepareStores());
        } catch (_) {
          _storesReady = null;
          rethrow;
        }
      }
      if (!mounted || revision != _accessRevision) return;
      setState(() {
        permission = status;
        onboardingComplete = allowed;
        _checkingAccess = false;
      });
      if (allowed) await _scan();
    } on Object {
      if (mounted && revision == _accessRevision) {
        setState(() {
          _failed = true;
          _checkingAccess = false;
        });
      }
    }
  }

  Future<void> _start() {
    analytics.track('onboarding_started');
    analytics.track('photo_permission_requested');
    return _refreshAccess(changeAccess: repository.requestPermission);
  }

  Future<void> _scan() {
    if (!onboardingComplete || _backgrounded) return Future.value();
    _activeScan?.cancel();
    final token = _activeScan = ScanCancellationToken();
    setState(() {
      scanning = true;
      _failed = false;
      progress = null;
    });
    // Two reconciliations must never update or delete each other's rows.
    _scanQueue = _scanQueue.then((_) => _runScan(token));
    return _scanQueue;
  }

  Future<void> _runScan(ScanCancellationToken token) async {
    if (token.isCancelled) return;
    analytics.track('media_index_started');
    try {
      final snapshot = await loadMediaIndex(
        repository,
        persistent: persistentIndex,
        cancellation: token,
        onProgress: (value) {
          if (mounted && !token.isCancelled) setState(() => progress = value);
        },
      );
      if (!mounted || token.isCancelled || snapshot == null) {
        analytics.track('media_index_cancelled');
        return;
      }
      final assets = snapshot.assets;
      final memoryContext = MemoryContext(assets: assets);
      final discovered = await _discover(memoryContext);
      if (!mounted || token.isCancelled) return;
      final ranked = ranker.rank(discovered, memoryContext);
      stats = snapshot.stats;
      indexedAssets = assets;
      rawCandidates = discovered;
      rankedCandidates = ranked;
      _deduplicated = deduplicator.deduplicate(ranked);
      analytics.track('media_index_completed', {'count': assets.length});
      analytics.track('memory_candidate_ranked', {'count': ranked.length});
      _library!.updateCandidates(ranked);
      setState(() => scanning = false);
    } on Object catch (error) {
      if (!mounted || token.isCancelled) return;
      analytics.track('media_index_failed', {
        'code': switch (error) {
          MediaFailure failure => failure.code,
          IndexFailure failure => failure.code,
          _ => 'scan_failed',
        },
      });
      setState(() {
        scanning = false;
        _failed = true;
      });
    }
  }

  void _publishStories() {
    final library = _library;
    if (library == null || !mounted) return;
    final visible = rankedCandidates
        .where((c) => !library.isHidden(c))
        .toList();
    // A save toggle only changes the local collection. Keep the current
    // dimensions and resolved search labels until discovery data changes.
    if (identical(discoveryController.assets, indexedAssets) &&
        listEquals(discoveryController.rankedCandidates, visible)) {
      return;
    }
    feedCandidates = diversity.diversify(
      _deduplicated.where((c) => !library.isHidden(c)).toList(),
      limit: 20,
    );
    discoveryController.update(
      rankedCandidates: visible,
      feedCandidates: feedCandidates,
      assets: indexedAssets,
    );
  }

  void _onImpression(MemoryCandidate candidate, int rank) {
    if (_impressions.containsKey(candidate.id)) return;
    _impressions[candidate.id] = rank;
    if (_firstCardClock.isRunning) {
      _firstCardClock.stop();
      analytics.track('first_story_card_visible', {
        'elapsedMs': _firstCardClock.elapsedMilliseconds,
      });
    }
    analytics.track('memory_candidate_impression', {
      'rule': candidate.type.name,
      'rank': rank,
      'scoreBucket': (candidate.score ~/ 10) * 10,
    });
  }

  Future<List<MemoryCandidate>> _discover(MemoryContext memoryContext) async {
    final all = <MemoryCandidate>[];
    for (final rule in _activeRules()) {
      final stopwatch = Stopwatch()..start();
      final candidates = await rule.discover(memoryContext);
      stopwatch.stop();
      analytics.track('memory_rule_executed', {
        'rule': rule.runtimeType.toString(),
        'durationMs': stopwatch.elapsedMilliseconds,
      });
      for (final candidate in candidates) {
        analytics.track('memory_candidate_generated', {
          'rule': candidate.type.name,
        });
        final sensitivity = sensitivityGuard.assess(candidate);
        if (sensitivity.flags.isNotEmpty) {
          analytics.track('memory_candidate_sensitive', {
            'rule': candidate.type.name,
            'flagCount': sensitivity.flags.length,
          });
        }
      }
      all.addAll(candidates);
    }
    return all;
  }

  List<MemoryRule> _activeRules() {
    final rules = <String, MemoryRule>{
      'DateClusterRule': const DateClusterRule(),
      'SamePlaceRule': const SamePlaceRule(),
      'YearRecapRule': const YearRecapRule(),
      'SamePlaceAcrossYearsRule': SamePlaceAcrossYearsRule(
        config: intelligenceConfig.samePlaceAcrossYears,
      ),
      'FirstMemoryRule': FirstMemoryRule(
        config: intelligenceConfig.firstMemory,
      ),
      'TravelStoryRule': TravelStoryRule(
        config: intelligenceConfig.travelStory,
      ),
      'PersonTimelineRule': PersonTimelineRule(
        config: intelligenceConfig.personTimeline,
      ),
      'AnnualTogetherRule': AnnualTogetherRule(
        config: intelligenceConfig.annualTogether,
      ),
      'LongTermEvolutionRule': LongTermEvolutionRule(
        config: intelligenceConfig.longTermEvolution,
      ),
    };
    return rules.entries
        .where((entry) => enabledRules.contains(entry.key))
        .map((entry) => entry.value)
        .toList(growable: false);
  }

  Future<void> _manageLimitedLibrary() =>
      _refreshAccess(changeAccess: repository.presentLimitedLibraryPicker);

  Future<void> _saveEvaluation(
    MemoryCandidate candidate,
    List<String> labels,
  ) async {
    final evaluation = MemoryEvaluation.forCandidate(
      candidate,
      accuracy: labels.contains('不准确') ? 2 : 4,
      meaningfulness: labels.contains('有意义') || labels.contains('值得回看') ? 5 : 3,
      surprise: labels.contains('有惊喜') || labels.contains('没想到') ? 5 : 3,
      clarity: labels.contains('表达不舒服') || labels.contains('一般') ? 3 : 4,
      sensitivity:
          labels.contains('不希望看到') ||
              labels.contains('不想看到') ||
              labels.contains('太私人')
          ? 2
          : 5,
      labels: labels,
      createdAt: DateTime.now(),
    );
    await evaluationStore.save(evaluation);
    analytics.track('memory_candidate_feedback', {
      'rule': candidate.type.name,
      'feedbackType': labels.join('|'),
    });
  }

  void _openCandidate(MemoryCandidate candidate) {
    final library = _library;
    if (library == null ||
        !rankedCandidates.contains(candidate) ||
        library.isHidden(candidate)) {
      return;
    }
    if (_opened.add(candidate.id) && _opened.length == 2) {
      analytics.track('second_distinct_story_opened');
    }
    analytics.track('memory_candidate_opened', {
      'rule': candidate.type.name,
      'scoreBucket': (candidate.score ~/ 10) * 10,
    });
    analytics.track('memory_opened', {'rule': candidate.type.name});
    final assetsById = {for (final asset in indexedAssets) asset.id: asset};
    final mediaIds = candidate.representativeMediaIds.isEmpty
        ? candidate.mediaIds
        : candidate.representativeMediaIds;
    if (!mounted) return;
    Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (detailContext) => MemoryDetailPage(
          storyActions: StoryLibraryActions(
            library: library,
            candidate: candidate,
            onHidden: () => Navigator.of(detailContext).pop(),
          ),
          candidate: candidate,
          allAssets: candidate.mediaIds
              .map((id) => assetsById[id])
              .whereType<MediaAsset>()
              .toList(growable: false),
          representativeAssets: mediaIds
              .map((id) => assetsById[id])
              .whereType<MediaAsset>()
              .toList(growable: false),
          onBack: () => Navigator.of(context).pop(),
          ai: ai,
          repository: repository,
          ranker: ranker,
          contextAssets: indexedAssets,
          editStore: editStore,
        ),
      ),
    );
  }

  void _trackPermission(MediaPermissionStatus status) {
    switch (status) {
      case MediaPermissionStatus.authorized:
        analytics.track('photo_permission_full');
      case MediaPermissionStatus.limited:
        analytics.track('photo_permission_limited');
      case MediaPermissionStatus.denied:
        analytics.track('photo_permission_denied');
      case MediaPermissionStatus.restricted:
        analytics.track('photo_permission_denied', {'restricted': true});
      case MediaPermissionStatus.notDetermined:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (_failed) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.discoveryLoadFailed),
              TextButton(
                onPressed: _refreshAccess,
                child: Text(l10n.onboardingRetry),
              ),
            ],
          ),
        ),
      );
    }
    if (_checkingAccess) {
      return const LibraryAccessCheck();
    }
    if (!onboardingComplete) {
      return LibraryOnboarding(permission: permission, onStart: _start);
    }
    if (scanning) {
      return LibraryIndexingPage(progress: progress);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appTitle),
        actions: [
          IconButton(
            tooltip: l10n.storyLibraryTitle,
            icon: const Icon(Icons.bookmarks_outlined),
            onPressed: () => Navigator.of(context).push(
              CupertinoPageRoute(
                builder: (_) => StoryLibraryPage(
                  library: _library!,
                  onOpen: _openCandidate,
                ),
              ),
            ),
          ),
          if (permission == MediaPermissionStatus.limited)
            IconButton(
              tooltip: l10n.manageLimitedPhotos,
              onPressed: _manageLimitedLibrary,
              icon: const Icon(Icons.photo_library_outlined),
            ),
          if (kDebugMode)
            IconButton(
              tooltip: l10n.debugOpenLab,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => MemoryLabPage(
                    stats: stats,
                    rawCandidates: rawCandidates,
                    rankedCandidates: rankedCandidates,
                    feedCandidates: feedCandidates,
                    memoryContext: MemoryContext(assets: indexedAssets),
                    ranker: ranker,
                    sensitivityGuard: sensitivityGuard,
                    enabledRules: enabledRules,
                    config: intelligenceConfig,
                    onRulesChanged: (value) =>
                        setState(() => enabledRules = value),
                    onConfigChanged: (value) =>
                        setState(() => intelligenceConfig = value),
                    onRescan: _scan,
                    onSaveEvaluation: _saveEvaluation,
                    evaluationStore: evaluationStore,
                    session: (
                      visibleRanks:
                          _impressions.values
                              .where((rank) => rank <= 10)
                              .toSet()
                              .toList()
                            ..sort(),
                      distinctOpens: _opened.length,
                      firstCardMs: _firstCardClock.isRunning
                          ? null
                          : _firstCardClock.elapsedMilliseconds,
                    ),
                  ),
                ),
              ),
              icon: const Icon(Icons.science_outlined),
            ),
        ],
      ),
      body: IndexedStack(
        index: _tab,
        children: [
          DiscoveryHome(
            active: _tab == 0 && _privacyCover == null && !_backgrounded,
            onImpression: _onImpression,
            controller: discoveryController,
            repository: repository,
            placeLabels: placeLabels,
            stats: stats,
            onOpenCandidate: _openCandidate,
            onRetryScan: _scan,
            onFeedback: _saveEvaluation,
          ),
          TimelinePage(
            assets: indexedAssets,
            repository: repository,
            onOpenAssets: _openTimelineAssets,
          ),
          DiscoverySearchPage(
            placeLabels: placeLabels,
            controller: discoveryController,
            repository: repository,
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.auto_awesome_outlined),
            selectedIcon: const Icon(Icons.auto_awesome),
            label: l10n.navDiscover,
          ),
          NavigationDestination(
            icon: const Icon(Icons.history_outlined),
            selectedIcon: const Icon(Icons.history),
            label: l10n.navTimeline,
          ),
          NavigationDestination(
            icon: const Icon(Icons.search_outlined),
            selectedIcon: const Icon(Icons.search),
            label: l10n.navSearch,
          ),
        ],
      ),
    );
  }

  void _openTimelineAssets(
    List<MediaAsset> assets,
    int index,
    PhotoSourceKey source,
  ) => openPhotoViewer(
    context,
    assets: assets,
    index: index,
    source: source,
    repository: repository,
    editStore: editStore,
  );
}

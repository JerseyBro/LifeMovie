import 'package:flutter/material.dart' hide DateTimeRange;
import 'package:flutter_test/flutter_test.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_app/discovery/discovery_controller.dart';
import 'package:memory_app/discovery/discovery_home.dart';
import 'package:memory_app/discovery/place_label_resolver.dart';
import 'package:memory_app/discovery/visible_recommendation.dart';
import 'package:memory_app/l10n/app_localizations.dart';
import 'package:memory_app/widgets/memory_card.dart';
import 'package:memory_app/widgets/media_preview.dart';
import 'package:memory_app/widgets/story_year_pair.dart';
import 'package:memory_domain/memory_domain.dart';

void main() {
  testWidgets(
    'home opens the actual first story, labels both photo years, and returns from filters',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final assets = [
        for (final year in [2021, 2024, 2010])
          MediaAsset(
            id: 'photo-$year',
            type: MediaType.image,
            creationDate: DateTime(year),
            location: const GeoPoint(0, 0),
            personIds: const ['group'],
          ),
      ];
      final pair = MemoryCandidate(
        id: 'same-place',
        type: MemoryCandidateType.samePlaceAcrossYears,
        period: DateTimeRange(DateTime(2021), DateTime(2024)),
        mediaIds: const ['photo-2024', 'photo-2021'],
        representativeMediaIds: const ['photo-2024'],
      );
      final ordinary = MemoryCandidate(
        id: 'a-year',
        type: MemoryCandidateType.yearRecap,
        period: DateTimeRange(DateTime(2010), DateTime(2010, 12)),
        mediaIds: const ['photo-2010'],
      );
      final controller = DiscoveryController();
      void show(List<MemoryCandidate> feed) => controller.update(
        rankedCandidates: [ordinary, pair],
        feedCandidates: feed,
        assets: assets,
      );
      final repo = MockMediaRepository(assets);
      final opened = <String>[];
      show([pair, ordinary]);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: Scaffold(
            body: DiscoveryHome(
              controller: controller,
              repository: repo,
              placeLabels: PlaceLabelResolver(repo),
              stats: null,
              onFeedback: null,
              onOpenCandidate: (story) => opened.add(story.id),
              onRetryScan: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      final photos = find.descendant(
        of: find.byType(StoryYearPair),
        matching: find.byType(MediaPreview),
      );
      expect(tester.widgetList<MediaPreview>(photos).map((p) => p.assetId), [
        'photo-2021',
        'photo-2024',
      ]);
      expect(
        tester
            .widgetList<MediaPreview>(photos)
            .every((p) => p.size == feedPreviewSize && !p.usePreview),
        isTrue,
      );
      expect(find.text('2021 年').hitTestable(), findsOneWidget);
      expect(find.text('2024 年').hitTestable(), findsOneWidget);
      await tester.tap(find.text('2024 年'));
      expect(opened, ['same-place']);

      final yearChip = find.widgetWithText(ActionChip, '2021 · 1');
      await tester.scrollUntilVisible(
        yearChip,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(yearChip);
      await tester.pumpAndSettle();
      expect(find.byType(StoryYearPair), findsNothing);
      expect(find.byType(ActionChip), findsNothing);
      expect(find.text('人物'), findsNothing);
      expect(
        find.widgetWithText(InputChip, '2021').hitTestable(),
        findsOneWidget,
      );
      controller.setSort(DiscoverySortMode.oldest);
      await tester.pump();
      await tester.tap(find.text('清除全部'));
      await tester.pumpAndSettle();
      expect(controller.hasActiveFilters, isFalse);
      expect(find.text('2021 年').hitTestable(), findsOneWidget);

      show([ordinary, pair]);
      await tester.pump();
      expect(find.byType(StoryYearPair), findsNothing);
      final heroCard = find.ancestor(
        of: find.text('继续回看 →'),
        matching: find.byType(Card),
      );
      final cover = tester.widget<MediaPreview>(
        find.descendant(of: heroCard, matching: find.byType(MediaPreview)),
      );
      expect(
        (cover.assetId, cover.size, cover.usePreview),
        ('photo-2010', feedPreviewSize, false),
      );
    },
  );
  testWidgets('only a visible recommendation on the active route counts once', (
    tester,
  ) async {
    final impressions = <int>[];
    final navigator = GlobalKey<NavigatorState>();
    final scroll = ScrollController();
    final active = ValueNotifier(false);
    addTearDown(active.dispose);
    addTearDown(scroll.dispose);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 240,
            height: 100,
            child: ValueListenableBuilder<bool>(
              valueListenable: active,
              builder: (_, shown, _) => ListView(
                controller: scroll,
                children: [
                  for (var index = 0; index < 3; index++)
                    VisibleRecommendation(
                      active: shown,
                      onVisible: () => impressions.add(index),
                      child: const SizedBox(height: 100),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    expect(impressions, isEmpty);
    active.value = true;
    await tester.pump();
    expect(impressions, [0]);
    scroll.jumpTo(49);
    await tester.pump();
    expect(impressions, [0]);

    navigator.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Scaffold()),
    );
    await tester.pumpAndSettle();
    scroll.jumpTo(100);
    await tester.pump();
    expect(impressions, [0]);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(impressions, [0, 1]);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    scroll.jumpTo(200);
    await tester.pump();
    expect(impressions, [0, 1]);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(impressions, [0, 1, 2]);
    scroll.jumpTo(0);
    await tester.pump();
    expect(impressions, [0, 1, 2]);
  });

  testWidgets('the hero appears once and filtering still finds that story', (
    tester,
  ) async {
    final repo = MockMediaRepository();
    final hero = MemoryCandidate(
      id: 'hero',
      type: MemoryCandidateType.yearRecap,
      period: DateTimeRange(DateTime(2025), DateTime(2025, 12)),
      mediaIds: const [],
    );
    final controller = DiscoveryController()
      ..update(rankedCandidates: [hero], feedCandidates: [hero], assets: []);
    final impressions = <int>[];
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: Scaffold(
          body: DiscoveryHome(
            controller: controller,
            repository: repo,
            placeLabels: PlaceLabelResolver(repo),
            stats: null,
            onFeedback: null,
            onOpenCandidate: (_) {},
            onRetryScan: () {},
            onImpression: (_, rank) => impressions.add(rank),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(impressions, [1]);
    expect(find.byType(MemoryCard), findsNothing);
    controller.toggleMemoryType(MemoryCandidateType.yearRecap);
    await tester.pump();
    expect(find.byType(MemoryCard), findsOneWidget);
    expect(impressions, [1]);
    controller.clearFilters();
    await tester.pump();
    expect(impressions, [1]);
  });

  testWidgets('nested explore cards must be inside both scroll viewports', (
    tester,
  ) async {
    final vertical = ScrollController();
    final horizontal = ScrollController();
    final seen = <int>[];
    addTearDown(vertical.dispose);
    addTearDown(horizontal.dispose);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 160,
            height: 120,
            child: ListView(
              controller: vertical,
              children: [
                const SizedBox(height: 150),
                SizedBox(
                  height: 120,
                  child: ListView(
                    controller: horizontal,
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (var index = 0; index < 3; index++)
                        VisibleRecommendation(
                          active: true,
                          onVisible: () => seen.add(index),
                          child: const SizedBox(width: 160),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(seen, isEmpty);
    horizontal.jumpTo(160);
    await tester.pump();
    expect(seen, isEmpty);
    vertical.jumpTo(150);
    await tester.pump();
    expect(seen, [1]);
    horizontal.jumpTo(320);
    await tester.pump();
    expect(seen, [1, 2]);
  });

  testWidgets('evaluation records multiple labels in one submission', (
    tester,
  ) async {
    final submissions = <List<String>>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FirstWowFeedbackBar(
            onFeedback: (labels) async {
              submissions.add(labels);
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('记录本次评价'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('值得回看'));
    await tester.tap(find.text('没想到'));
    await tester.tap(find.text('地点不对'));
    await tester.pump();
    await tester.tap(find.text('保存评价'));
    await tester.pumpAndSettle();
    expect(submissions, [
      ['值得回看', '没想到', '地点不对'],
    ]);
  });
}

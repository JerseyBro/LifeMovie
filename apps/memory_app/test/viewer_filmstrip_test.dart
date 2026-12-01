import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_app/l10n/app_localizations.dart';
import 'package:memory_app/media_viewer/media_viewer_page.dart';
import 'package:memory_app/media_viewer/viewer_filmstrip.dart';
import 'package:memory_domain/memory_domain.dart';

void main() {
  testWidgets(
    'a large strip opens at the supplied index and only loads the nearby thumbnails',
    (tester) async {
      final repo = _Thumbnails();
      final current = ValueNotifier(9400);
      addTearDown(current.dispose);
      final selections = <int>[];
      await tester.pumpWidget(_viewer(repo, current, selections, count: 10000));
      await tester.pumpAndSettle();
      expect(_tile(9400, 10000).hitTestable(), findsOneWidget);
      final center = tester.getCenter(find.byType(ViewerFilmstrip)).dx;
      expect(tester.getCenter(_tile(9400, 10000)).dx, closeTo(center, 1));
      expect(repo.loads.length, lessThan(14));
      expect(repo.loads.keys, everyElement(greaterThan(9392)));
      expect(selections, isEmpty);

      current.value = 12;
      await tester.pumpAndSettle();
      expect(tester.getCenter(_tile(12, 10000)).dx, closeTo(center, 1));
      expect(selections, isEmpty);
      expect(
        repo.loads.keys.every((index) => index < 21 || index > 9392),
        isTrue,
      );
      final farRequests = repo.loads.entries.where((entry) => entry.key > 9392);
      for (final entry in farRequests) {
        expect(repo.cancelled, contains(entry.value));
      }
    },
  );

  testWidgets(
    'slow finger travel selects while held; reverse motion selects back without an echo',
    (tester) async {
      final current = ValueNotifier(5);
      addTearDown(current.dispose);
      final selections = <int>[];
      await tester.pumpWidget(_viewer(_Thumbnails(), current, selections));
      await tester.pumpAndSettle();
      final center = tester.getCenter(find.byType(ViewerFilmstrip));
      final gesture = await tester.startGesture(center);
      for (var i = 0; i < 25; i++) {
        await gesture.moveBy(const Offset(-6, 0));
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(selections, [6, 7, 8]);
      for (var i = 0; i < 16; i++) {
        await gesture.moveBy(const Offset(6, 0));
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(selections.last, 6);
      await tester.pump(const Duration(milliseconds: 300));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(selections, [6, 7, 8, 7, 6]);
      expect(tester.getCenter(_tile(6, 20)).dx, closeTo(center.dx, 1));
    },
  );

  testWidgets(
    'a tap or screen reader action selects and centers just one photo',
    (tester) async {
      final current = ValueNotifier(9);
      addTearDown(current.dispose);
      final selections = <int>[];
      await tester.pumpWidget(_viewer(_Thumbnails(), current, selections));
      await tester.pumpAndSettle();
      await tester.tap(_tile(12, 20));
      await tester.pumpAndSettle();
      expect(selections, [12]);
      final center = tester.getCenter(find.byType(ViewerFilmstrip)).dx;
      expect(tester.getCenter(_tile(12, 20)).dx, closeTo(center, 1));
      final thumb = tester.widget<Semantics>(_tile(12, 20));
      expect(thumb.properties.selected, isTrue);
      expect(thumb.properties.button, isTrue);
      final next = tester.getSemantics(_tile(13, 20));
      expect(next.label, '视频');
      tester.semantics.performAction(
        find.semantics.byValue('14 / 20'),
        SemanticsAction.tap,
      );
      await tester.pumpAndSettle();
      expect(selections, [12, 13]);
      expect(tester.getCenter(_tile(13, 20)).dx, closeTo(center, 1));
    },
  );

  testWidgets('a fast fling reaches the end and selection stays in range', (
    tester,
  ) async {
    final current = ValueNotifier(2);
    addTearDown(current.dispose);
    final selections = <int>[];
    await tester.pumpWidget(
      _viewer(_Thumbnails(), current, selections, count: 10),
    );
    await tester.pumpAndSettle();
    final strip = find.byType(ViewerFilmstrip);
    await tester.fling(strip, const Offset(-300, 0), 2300);
    await tester.pumpAndSettle();
    expect(current.value, 9);
    expect(selections, orderedEquals(selections.toSet().toList()..sort()));
    expect(
      tester.getCenter(_tile(9, 10)).dx,
      closeTo(tester.getCenter(strip).dx, 1),
    );
  });

  testWidgets('scrubbing and full-screen swipes keep one shared current item', (
    tester,
  ) async {
    final repo = _Thumbnails();
    final assets = List.generate(
      20,
      (index) => MediaAsset(id: '$index', type: MediaType.image),
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaViewerPage(
          repository: repo,
          assets: assets,
          initialIndex: 6,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(_tile(10, 20));
    await tester.pumpAndSettle();
    expect(find.text('11 / 20'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(-560, 0));
    await tester.pumpAndSettle();
    expect(find.text('12 / 20'), findsOneWidget);
    expect(tester.widget<Semantics>(_tile(11, 20)).properties.selected, isTrue);
    expect(
      tester.getCenter(_tile(11, 20)).dx,
      closeTo(tester.getCenter(find.byType(ViewerFilmstrip)).dx, 1),
    );
  });
}

Finder _tile(int index, int count) => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics && widget.properties.value == '${index + 1} / $count',
);

Widget _viewer(
  _Thumbnails repo,
  ValueNotifier<int> current,
  List<int> selected, {
  int count = 20,
}) {
  final assets = List.generate(
    count,
    (index) => MediaAsset(
      id: '$index',
      type: index.isOdd ? MediaType.video : MediaType.image,
    ),
  );
  return MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 390,
          child: ValueListenableBuilder<int>(
            valueListenable: current,
            builder: (context, index, _) => ViewerFilmstrip(
              repository: repo,
              assets: assets,
              currentIndex: index,
              onIndexSelected: (index) {
                selected.add(index);
                current.value = index;
              },
            ),
          ),
        ),
      ),
    ),
  );
}

class _Thumbnails extends MockMediaRepository {
  final loads = <int, String>{};
  final cancelled = <String>[];

  @override
  Future<Uint8List?> loadThumbnail(
    String assetId, {
    int size = 320,
    String? requestId,
  }) {
    loads[int.parse(assetId)] = requestId!;
    return Completer<Uint8List?>().future;
  }

  @override
  Future<void> cancelThumbnailRequest(String requestId) async =>
      cancelled.add(requestId);
}

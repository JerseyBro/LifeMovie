import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_app/l10n/app_localizations.dart';
import 'package:memory_app/media_viewer/media_viewer_page.dart';
import 'package:memory_app/media_viewer/open_photo_viewer.dart';
import 'package:memory_app/media_viewer/photo_open_transition.dart';
import 'package:memory_app/timeline/timeline_page.dart';
import 'package:memory_app/widgets/media_preview.dart';
import 'package:memory_domain/memory_domain.dart';

class _Album extends MockMediaRepository {
  final first = base64Decode(
    'R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7',
  );
  final second = base64Decode(
    'R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7',
  );

  @override
  Future<Uint8List?> loadThumbnail(
    String assetId, {
    int size = 320,
    String? requestId,
  }) async => assetId == '0' ? first : second;

  @override
  Future<Uint8List?> loadPreview(
    String assetId, {
    int? maxPixelSize,
    String? requestId,
  }) => loadThumbnail(assetId);
}

Widget _timeline(_Album album, {bool reduced = false, int count = 2}) =>
    MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => TimelinePage(
            repository: album,
            assets: List.generate(
              count,
              (index) => MediaAsset(
                id: '$index',
                creationDate: DateTime(2025, 2),
                width: 1024,
                height: 768,
                type: MediaType.image,
              ),
            ),
            onOpenAssets: (assets, index, source) => openPhotoViewer(
              context,
              source: source,
              assets: assets,
              index: index,
              repository: album,
            ),
          ),
        ),
      ),
    );

void main() {
  setUp(ThumbnailBytesCache.instance.clear);

  testWidgets('paging returns the displayed photo into its own timeline tile', (
    tester,
  ) async {
    final album = _Album();
    await tester.pumpWidget(_timeline(album));
    await tester.pumpAndSettle();
    final secondTile = tester.getRect(find.byKey(const ValueKey('1')));
    await tester.tap(find.byKey(const ValueKey('0')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.byKey(const ValueKey('flight-0')), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(PageView), const Offset(-620, 0));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(MediaViewerPage))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 202));
    final returning = find.byKey(const ValueKey('flight-1'));
    expect(returning, findsOneWidget);
    expect(
      (tester.widget<Image>(returning).image as MemoryImage).bytes,
      same(album.second),
    );
    expect(
      (tester.getRect(returning).center - secondTile.center).distance,
      lessThan(2),
    );
    expect(find.byKey(const ValueKey('flight-0')), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byType(TimelinePage), findsOneWidget);
  });

  testWidgets(
    'going back from a clipped tile fades the displayed photo in place',
    (tester) async {
      await tester.pumpWidget(_timeline(_Album(), count: 16));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('0')));
      await tester.pumpAndSettle();
      final pager = tester.widget<PageView>(find.byType(PageView)).controller!;
      pager.jumpToPage(15);
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(MediaViewerPage))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 70));
      expect(find.byKey(const ValueKey('flight-0')), findsNothing);
      expect(find.byKey(const ValueKey('flight-15')), findsNothing);
      expect(find.byType(MediaViewerPage), findsOneWidget);
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('0'))).dy,
        greaterThan(0),
      );
    },
  );

  testWidgets(
    'back during the opening transition reverses from the same frame',
    (tester) async {
      await tester.pumpWidget(_timeline(_Album()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('0')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 92));
      final photo = find.byKey(const ValueKey('flight-0'));
      final before = tester.getRect(photo);
      Navigator.of(tester.element(find.byType(MediaViewerPage))).pop();
      await tester.pump();
      final after = tester.getRect(photo);
      expect((before.center - after.center).distance, lessThan(1));
      expect((before.width - after.width).abs(), lessThan(1));
      await tester.pumpAndSettle();
      expect(find.byType(TimelinePage), findsOneWidget);
    },
  );

  testWidgets('downward release continues from the photo under the finger', (
    tester,
  ) async {
    await tester.pumpWidget(_timeline(_Album()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('1')));
    await tester.pumpAndSettle();
    final page = find.byType(PageView);
    final initialCenter = tester.getCenter(page);
    final drag = await tester.startGesture(initialCenter);
    await drag.moveBy(const Offset(0, 32));
    await tester.pump();
    await drag.moveBy(const Offset(0, 160));
    await tester.pump();
    final releasedCenter = tester.getCenter(page);
    expect(releasedCenter.dy, greaterThan(initialCenter.dy + 100));
    await drag.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2));
    final returning = find.byKey(const ValueKey('flight-1'));
    expect(returning, findsOneWidget);
    expect(
      (tester.getCenter(returning) - releasedCenter).distance,
      lessThan(15),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TimelinePage), findsOneWidget);
  });

  testWidgets('rotation while open uses the newly laid-out tile on return', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_timeline(_Album()));
    await tester.pumpAndSettle();
    final tile = find.byKey(const ValueKey('1'));
    final oldCenter = tester.getCenter(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    await tester.binding.setSurfaceSize(const Size(844, 390));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(MediaViewerPage))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 202));
    final flight = tester.getCenter(find.byKey(const ValueKey('flight-1')));
    await tester.pumpAndSettle();
    final newCenter = tester.getCenter(tile);
    expect((flight - newCenter).distance, lessThan(2));
    expect((flight - oldCenter).distance, greaterThan(50));
  });

  testWidgets('reduce motion opens and returns without a travelling image', (
    tester,
  ) async {
    await tester.pumpWidget(_timeline(_Album(), reduced: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('1')));
    await tester.pump();
    expect(find.byKey(const ValueKey('flight-1')), findsNothing);
    final context = tester.element(find.byType(MediaViewerPage));
    expect(PhotoViewerRoute.of(context)!.transitionDuration, Duration.zero);
    Navigator.of(context).pop();
    await tester.pumpAndSettle();
    expect(find.byType(MediaViewerPage), findsNothing);
  });
}

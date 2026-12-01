import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_app/l10n/app_localizations.dart';
import 'package:memory_app/media_viewer/viewer_media_loader.dart';
import 'package:memory_app/media_viewer/viewer_photo_view.dart';
import 'package:memory_domain/memory_domain.dart';

void main() {
  testWidgets(
    'a moving two-finger focus stays on the same pixel; one finger continues',
    (tester) async {
      final photo = await _mount(tester);
      final origin = tester.getTopLeft(find.byType(PageView));
      final left = await tester.startGesture(origin + const Offset(100, 150));
      await left.moveBy(const Offset(2, 0));
      final right = await tester.startGesture(origin + const Offset(202, 150));
      await left.moveBy(const Offset(-50, 0));
      await right.moveBy(const Offset(50, 0));
      await left.moveBy(const Offset(20, 15));
      await right.moveBy(const Offset(20, 15));
      await tester.pump();
      final matrix = _matrix(tester);
      final focus = MatrixUtils.transformPoint(matrix, const Offset(152, 150));
      expect(matrix.storage[0], closeTo(2, .001));
      expect(focus.dx, closeTo(172, .001));
      expect(focus.dy, closeTo(165, .001));
      await right.up();
      await tester.pump();
      expect(_matrix(tester), matrix);
      await left.moveBy(const Offset(8, 5));
      await tester.pump();
      expect(
        _matrix(tester).storage[12],
        closeTo(matrix.storage[12] + 8, .001),
      );
      expect(
        _matrix(tester).storage[13],
        closeTo(matrix.storage[13] + 5, .001),
      );
      await left.up();
      await tester.pumpAndSettle();
      expect(photo.taps, 0);
      expect(photo.dismiss, 0);
      expect(photo.currentPage, 0);
    },
  );

  testWidgets(
    'slow single-finger pan never pages; pinching to 1x unlocks only on lift',
    (tester) async {
      final photo = await _mount(tester);
      final c = tester.getCenter(find.byType(PageView));
      await _doubleTap(tester, c);
      final pan = await tester.startGesture(c);
      for (var i = 0; i < 30; i++) {
        await pan.moveBy(const Offset(-4, 3));
        await tester.pump(const Duration(milliseconds: 8));
      }
      await pan.up();
      await tester.pumpAndSettle();
      expect(_matrix(tester).storage[12], lessThan(-250));
      expect(photo.currentPage, 0);
      expect(photo.dismiss, 0);
      final a = await tester.startGesture(c - const Offset(100, 0));
      final b = await tester.startGesture(c + const Offset(100, 0));
      await a.moveBy(const Offset(65, 0));
      await b.moveBy(const Offset(-65, 0));
      await b.up();
      await a.moveBy(const Offset(-230, 0));
      await a.up();
      await tester.pumpAndSettle();
      expect(_matrix(tester), Matrix4.identity());
      expect(photo.currentPage, 0);
      await tester.dragFrom(c, const Offset(-240, 35));
      await tester.pumpAndSettle();
      expect(photo.currentPage, 1);
      expect(photo.dismiss, 0);
    },
  );

  testWidgets(
    'edges and letterboxing follow the rotated, cropped photo and a resized viewport',
    (tester) async {
      const recipe = EditRecipe(
        rotationQuarterTurns: 1,
        crop: EditCropRect(left: 0, top: 0, width: 1, height: .5),
      );
      final photo = await _mount(tester, width: 80, height: 20, recipe: recipe);
      // After the quarter turn and crop the original 4:1 photo is 1:2.
      final origin = tester.getTopLeft(find.byType(PageView));
      await _doubleTap(tester, origin + const Offset(2, 100));
      final matrix = _matrix(tester);
      // Fitted content x=80..240. Zoomed left edge cannot move past screen x=0.
      expect(80 * matrix.storage[0] + matrix.storage[12], closeTo(0, .001));
      photo.size.value = const Size(480, 200);
      await tester.pump();
      final resized = _matrix(tester);
      // In landscape it fits to 100x200 at 1x. At 2.4x x remains letterboxed.
      expect(
        240 * resized.storage[0] + resized.storage[12],
        closeTo(240, .001),
      );
      final c = tester.getCenter(find.byType(PageView));
      await tester.dragFrom(c, const Offset(-100, -150));
      await tester.pumpAndSettle();
      expect(
        240 * _matrix(tester).storage[0] + _matrix(tester).storage[12],
        closeTo(240, .001),
      );
      expect(photo.currentPage, 0);
    },
  );

  testWidgets(
    'a horizontal fling keeps moving along its only moving axis until the next touch',
    (tester) async {
      final photo = await _mount(tester);
      final c = tester.getCenter(find.byType(PageView));
      await _doubleTap(tester, c);
      final pan = await tester.createGesture();
      await pan.down(c, timeStamp: const Duration(milliseconds: 100));
      for (var i = 1; i <= 7; i++) {
        await pan.moveBy(
          const Offset(-6, 0),
          timeStamp: Duration(milliseconds: 100 + i * 8),
        );
        await tester.pump(const Duration(milliseconds: 8));
      }
      await pan.up(timeStamp: const Duration(milliseconds: 157));
      await tester.pump();
      final released = _matrix(tester).storage[12];
      await tester.pump(const Duration(milliseconds: 32));
      expect(_matrix(tester).storage[12], lessThan(released - 4));
      final stop = await tester.startGesture(c);
      final stopped = _matrix(tester).storage[12];
      await tester.pump(const Duration(milliseconds: 80));
      expect(_matrix(tester).storage[12], stopped);
      await stop.up();
      await tester.pumpAndSettle();
      expect(photo.currentPage, 0);
    },
  );

  testWidgets(
    'after paging wins, a second finger on the same photo cannot inspect, dismiss or zoom',
    (tester) async {
      final photo = await _mount(tester);
      final center = tester.getCenter(find.byType(PageView));
      final first = await tester.startGesture(center);
      await first.moveBy(const Offset(-34, 2));
      await first.moveBy(const Offset(-37, 1));
      await tester.pump();
      final pager = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      expect(pager.position.pixels, greaterThan(15));
      expect(photo.currentPage, 0);
      final second = await tester.startGesture(center - const Offset(45, 0));
      await second.moveBy(const Offset(2, -135));
      await tester.pump();
      expect(_matrix(tester), Matrix4.identity());
      await first.up();
      await second.moveBy(const Offset(1, 240));
      await tester.pump();
      expect(photo.dismiss, 0);
      expect(_matrix(tester), Matrix4.identity());
      await second.moveBy(const Offset(-220, 0));
      await second.up();
      await tester.pumpAndSettle();
      expect(photo.currentPage, 1);
      expect(photo.taps, 0);
      expect(photo.ended, 0);
      expect(photo.cancelled, 0);
    },
  );

  testWidgets(
    'a locked vertical drag cannot become a pinch; OS cancellation never completes dismissal',
    (tester) async {
      final photo = await _mount(tester);
      final c = tester.getCenter(find.byType(PageView));
      final first = await tester.startGesture(c);
      await first.moveBy(const Offset(5, 155));
      final second = await tester.startGesture(c - const Offset(100, 0));
      await second.moveBy(const Offset(-60, 0));
      await second.up();
      await first.cancel();
      await tester.pumpAndSettle();
      expect(photo.cancelled, 1);
      expect(photo.ended, 0);
      expect(photo.dismiss, 155);
      expect(photo.taps, 0);
      expect(_matrix(tester), Matrix4.identity());
    },
  );

  testWidgets(
    'only a held Live Photo plays; release, OS cancel and background remove playback',
    (tester) async {
      final photo = await _mount(tester, live: true);
      final c = tester.getCenter(find.byType(PageView));
      final live = find.byKey(const ValueKey('live-player'));
      final press = await tester.startGesture(c);
      await tester.pump(const Duration(milliseconds: 550));
      expect(live, findsOneWidget);
      await press.up();
      await tester.pump();
      expect(live, findsNothing);
      expect(photo.taps, 0);
      final cancelled = await tester.startGesture(c);
      await tester.pump(const Duration(milliseconds: 550));
      await cancelled.cancel();
      await tester.pump();
      expect(live, findsNothing);
      final backgrounded = await tester.startGesture(c);
      await tester.pump(const Duration(milliseconds: 550));
      expect(live, findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(live, findsNothing);
      await backgrounded.up();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(live, findsNothing);
      final a = await tester.startGesture(c - const Offset(40, 0));
      final b = await tester.startGesture(c + const Offset(40, 0));
      await tester.pump(const Duration(milliseconds: 550));
      expect(live, findsNothing);
      await b.up();
      await a.up();
      expect(photo.taps, 0);
      final swipe = await tester.startGesture(c);
      await swipe.moveBy(const Offset(-70, 3));
      await tester.pump(const Duration(milliseconds: 550));
      expect(live, findsNothing);
      await swipe.moveBy(const Offset(-180, 0));
      await swipe.up();
      await tester.pumpAndSettle();
      expect(photo.currentPage, 1);
    },
  );

  testWidgets(
    'the accessibility playback action starts a Live Photo once and offers a stop action',
    (tester) async {
      final photo = await _mount(tester, live: true);
      final node = find.semantics.byLabel('Live Photo');
      final live = find.byKey(const ValueKey('live-player'));
      void invoke(String label) => tester.semantics.performAction(
        node,
        SemanticsAction.customAction,
        args: CustomSemanticsAction.getIdentifier(
          CustomSemanticsAction(label: label),
        ),
      );
      invoke('播放实况');
      await tester.pump();
      expect(live, findsOneWidget);
      invoke('停止播放实况');
      await tester.pump();
      expect(live, findsNothing);
      expect(photo.taps, 0);
    },
  );

  testWidgets(
    'double tapping a panorama zooms into the tapped area up to the configured limit',
    (tester) async {
      await _mount(tester, width: 80, height: 20, maxZoom: 3.0);
      final origin = tester.getTopLeft(find.byType(PageView));
      const point = Offset(90, 160);
      await _doubleTap(tester, origin + point);
      final matrix = _matrix(tester);
      expect(matrix.storage[0], closeTo(3, .001));
      expect(MatrixUtils.transformPoint(matrix, point), point);
      await _doubleTap(tester, origin + point);
      expect(_matrix(tester), Matrix4.identity());
    },
  );

  testWidgets(
    'retry owns its tap, preserves the displayed photo and requests only a preview',
    (tester) async {
      final repository = _RetryMedia();
      final photo = await _mount(
        tester,
        width: 80,
        height: 20,
        repository: repository,
      );
      final button = find.text('重试');
      expect(button, findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(repository.requests, 2);
      expect(photo.taps, 0);
      expect(button, findsNothing);
      expect(photo.currentPage, 0);
    },
  );
}

Matrix4 _matrix(WidgetTester tester) => tester
    .widget<Transform>(find.byKey(const ValueKey('viewer-photo-transform')))
    .transform;
Future<void> _doubleTap(WidgetTester tester, Offset at) async {
  await tester.tapAt(at);
  await tester.pump(const Duration(milliseconds: 60));
  await tester.tapAt(at);
  await tester.pumpAndSettle();
}

class _Photo {
  final size = ValueNotifier(const Size(320, 320));
  int currentPage = 0;
  double dismiss = 0;
  int taps = 0;
  int cancelled = 0;
  int ended = 0;
}

class _RetryMedia extends MockMediaRepository {
  int requests = 0;
  @override
  Future<Uint8List?> loadPreview(
    String assetId, {
    int? maxPixelSize,
    String? requestId,
  }) async => ++requests == 1 ? null : _panorama;
}

// Synthetic 80x20 PNG with no user media or metadata.
final _panorama = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAFAAAAAUCAIAAACVui2AAAAANklEQVR4nO3PAQ0AMAgEMYThZp7Qi4wlT5MTcK1+c6r6fgAMDAwMDAx8JuD0gNMDTg84PeD0FvIui6qoSgEJAAAAAElFTkSuQmCC',
);
Future<_Photo> _mount(
  WidgetTester tester, {
  int width = 320,
  int height = 320,
  EditRecipe? recipe,
  bool live = false,
  double maxZoom = 5.0,
  MediaRepository? repository,
}) async {
  final photo = _Photo();
  final asset = MediaAsset(
    id: 'synthetic',
    type: MediaType.image,
    width: width,
    height: height,
  );
  final loader = ViewerMediaLoader(
    repository: repository ?? MockMediaRepository(),
    assets: [asset],
  );
  addTearDown(loader.dispose);
  addTearDown(photo.size.dispose);
  if (repository != null) loader.focus(0);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Center(
          child: ValueListenableBuilder<Size>(
            valueListenable: photo.size,
            builder: (_, size, _) => SizedBox.fromSize(
              size: size,
              child: PageView(
                physics: const PageScrollPhysics(),
                onPageChanged: (page) => photo.currentPage = page,
                children: [
                  ViewerPhotoView(
                    loader: loader,
                    maxZoom: maxZoom,
                    index: 0,
                    asset: asset,
                    isActive: true,
                    initialThumb: recipe == null ? null : _panorama,
                    recipe: recipe,
                    onZoomChanged: (_) {},
                    onDismissUpdate: (dy) => photo.dismiss += dy,
                    onDismissEnd: (_) => photo.ended++,
                    onDismissCancel: () => photo.cancelled++,
                    onTap: () => photo.taps++,
                    onDoubleTap: () {},
                    livePlaybackBuilder: live
                        ? (_) => const ColoredBox(
                            key: ValueKey('live-player'),
                            color: Colors.blue,
                          )
                        : null,
                  ),
                  const ColoredBox(color: Colors.black),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return photo;
}

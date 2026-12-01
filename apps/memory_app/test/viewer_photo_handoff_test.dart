import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_app/l10n/app_localizations.dart';
import 'package:memory_app/media_viewer/viewer_media_loader.dart';
import 'package:memory_app/media_viewer/viewer_photo_view.dart';
import 'package:memory_domain/memory_domain.dart';

final _thumb = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAIAAACQkWg2AAAAF0lEQVR4nGP4z8BAEiJN9aiGUQ1DSgMAkPn/Afnh+ngAAAAASUVORK5CYII=',
);
final _preview = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAFAAAAAUCAIAAACVui2AAAAANElEQVR4nO3PQQ0AMBDDsPInvbG4PmopAOK8ZKr+ATAwMDAwMPBM/QNgYGBgYGDgmfoHx31lvzobljYGDgAAAABJRU5ErkJggg==',
);

class _DelayedPreview extends MockMediaRepository {
  final ready = Completer<Uint8List?>();
  @override
  Future<Uint8List?> loadThumbnail(
    String assetId, {
    int size = 320,
    String? requestId,
  }) async => _thumb;
  @override
  Future<Uint8List?> loadPreview(
    String assetId, {
    int? maxPixelSize,
    String? requestId,
  }) => ready.future;
}

void main() {
  testWidgets(
    'a square grid thumbnail stays in the panorama frame until the wide preview arrives',
    (tester) async {
      final boundary = GlobalKey();
      final media = _DelayedPreview();
      const asset = MediaAsset(
        id: 'wide',
        type: MediaType.image,
        width: 800,
        height: 200,
      );
      final loader = ViewerMediaLoader(
        repository: media,
        assets: const [asset],
      );
      addTearDown(loader.dispose);
      loader.focus(0);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Center(
            child: RepaintBoundary(
              key: boundary,
              child: SizedBox(
                width: 320,
                height: 320,
                child: ColoredBox(
                  color: Colors.black,
                  child: ViewerPhotoView(
                    loader: loader,
                    index: 0,
                    asset: asset,
                    isActive: true,
                    onZoomChanged: (_) {},
                    onDismissUpdate: (_) {},
                    onDismissEnd: (_) {},
                    onTap: () {},
                    onDoubleTap: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      Future<List<int>> sample() async {
        final imageWidget = tester.widget<Image>(find.byType(Image).first);
        final context = tester.element(find.byType(ViewerPhotoView));
        await tester.runAsync(() => precacheImage(imageWidget.image, context));
        await tester.pumpAndSettle();
        return (await tester.runAsync(() async {
          final image =
              await (boundary.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage();
          final bytes = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          List<int> rgb(int y) {
            final offset = (y * image.width + 160) * 4;
            return [for (var i = 0; i < 3; ++i) bytes!.getUint8(offset + i)];
          }

          final pixels = [...rgb(35), ...rgb(160)];
          image.dispose();
          return pixels;
        }))!;
      }

      final before = await sample();
      media.ready.complete(_preview);
      await tester.pumpAndSettle();
      final after = await sample();
      expect(after, [0, 0, 0, 255, 0, 0]);
      expect(
        before,
        orderedEquals(after),
        reason:
            'letterbox and image should occupy identical positions before and after decoding',
      );
    },
  );
}

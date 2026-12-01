import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_app/widgets/media_preview.dart';

Uint8List _pixel() =>
    base64Decode('R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7');

class _DelayedMedia extends MockMediaRepository {
  final requests = <String, Completer<Uint8List?>>{};
  final cancelled = <String>[];
  final sizes = <int?>[];
  final previews = <String>[];

  Future<Uint8List?> _start(String requestId, int? size) {
    final result = Completer<Uint8List?>();
    requests[requestId] = result;
    sizes.add(size);
    return result.future;
  }

  @override
  Future<Uint8List?> loadThumbnail(
    String assetId, {
    int size = 320,
    String? requestId,
  }) => _start(requestId!, size);

  @override
  Future<Uint8List?> loadPreview(
    String assetId, {
    int? maxPixelSize,
    String? requestId,
  }) {
    previews.add(assetId);
    return _start(requestId!, maxPixelSize);
  }

  @override
  Future<void> cancelThumbnailRequest(String requestId) async =>
      cancelled.add(requestId);
}

Widget _view(
  _DelayedMedia repo,
  String? assetId, {
  bool preview = false,
  int size = 360,
}) => MaterialApp(
  home: Scaffold(
    body: MediaPreview(
      repository: repo,
      assetId: assetId,
      size: size,
      usePreview: preview,
    ),
  ),
);

void main() {
  final cache = ThumbnailBytesCache.instance;
  setUp(cache.clear);

  testWidgets(
    'A is never displayed or cached for B while B is pending or fails',
    (tester) async {
      final repo = _DelayedMedia();
      final a = _pixel();
      await tester.pumpWidget(_view(repo, 'A'));
      repo.requests.values.last.complete(a);
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);
      expect(cache.get('A'), same(a));

      await tester.pumpWidget(_view(repo, 'B'));
      expect(find.byType(Image), findsNothing);
      expect(cache.get('B'), isNull);
      repo.requests.values.last.completeError(StateError('unavailable'));
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNothing);
      expect(cache.get('B'), isNull);

      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pump();
      final b = _pixel();
      repo.requests.values.last.complete(b);
      await tester.pumpAndSettle();
      expect(
        (tester.widget<Image>(find.byType(Image)).image as MemoryImage).bytes,
        same(b),
      );
      expect(cache.get('B'), same(b));
    },
  );

  testWidgets(
    'late loads for replaced assets, quality and repositories are discarded',
    (tester) async {
      final one = _DelayedMedia();
      final two = _DelayedMedia();
      await tester.pumpWidget(_view(one, 'A'));
      final a = one.requests.keys.last;
      await tester.pumpWidget(_view(one, 'B'));
      final low = one.requests.keys.last;
      await tester.pumpWidget(_view(one, 'B', preview: true, size: 1200));
      final high = one.requests.keys.last;
      await tester.pumpWidget(_view(two, 'B', preview: true, size: 1200));
      expect(one.cancelled, [a, low, high]);
      expect(one.previews, ['B']);
      expect(two.previews, ['B']);
      expect(one.sizes, [360, 360, 1200]);
      final current = _pixel();
      two.requests.values.last.complete(current);
      for (final superseded in one.requests.values) {
        superseded.complete(_pixel());
      }
      await tester.pump();
      expect(cache.get('A'), isNull);
      expect(cache.get('B'), same(current));
      await tester.pumpWidget(_view(two, null));
      expect(find.byType(Image), findsNothing);
    },
  );

  testWidgets(
    'clearing access or disposing drops outstanding thumbnail responses',
    (tester) async {
      final repo = _DelayedMedia();
      await tester.pumpWidget(_view(repo, 'A'));
      cache.clear();
      repo.requests.values.last.complete(_pixel());
      await tester.pump();
      expect(cache.get('A'), isNull);
      expect(find.byType(Image), findsNothing);

      await tester.pumpWidget(_view(repo, 'B'));
      final pending = repo.requests.keys.last;
      await tester.pumpWidget(const SizedBox());
      repo.requests[pending]!.complete(_pixel());
      await tester.pump();
      expect(repo.cancelled, contains(pending));
      expect(cache.get('B'), isNull);
    },
  );
}

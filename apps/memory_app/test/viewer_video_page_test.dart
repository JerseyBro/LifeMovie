import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_app/l10n/app_localizations.dart';
import 'package:memory_app/media_viewer/viewer_video_page.dart';
import 'package:memory_domain/memory_domain.dart';
import 'package:video_player/video_player.dart';

class _Media extends MockMediaRepository {
  final requested = <String>[];
  final urls = <Completer<String?>>[];
  @override
  Future<String?> loadVideoPlaybackUrl(String assetId) {
    requested.add(assetId);
    final response = Completer<String?>();
    urls.add(response);
    return response.future;
  }
}

class _Player extends VideoPlayerController {
  _Player(super.uri) : super.networkUrl();

  final ready = Completer<void>();
  int releases = 0;
  int playCount = 0;

  @override
  Future<void> initialize() async {
    await ready.future;
    if (releases == 0) {
      value = const VideoPlayerValue(
        duration: Duration(seconds: 10),
        size: Size(16, 9),
        isInitialized: true,
      );
    }
  }

  @override
  Future<void> play() async {
    playCount++;
    value = value.copyWith(isPlaying: true);
  }

  @override
  Future<void> dispose() async {
    releases++;
    await super.dispose();
  }
}

Widget _page(
  _Media media,
  List<_Player> players,
  String id, {
  bool active = true,
  ValueChanged<double>? onDismiss,
}) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: ViewerVideoPage(
      asset: MediaAsset(id: id, type: MediaType.video),
      repository: media,
      isActive: active,
      createController: (uri) {
        final p = _Player(uri);
        players.add(p);
        return p;
      },
      onTap: () {},
      onDoubleTap: () {},
      onDismissUpdate: (_) {},
      onDismissEnd: onDismiss ?? (_) {},
    ),
  ),
);

void main() {
  testWidgets(
    'inactive poster skips video access and stale URL cannot start a player',
    (tester) async {
      final media = _Media();
      final players = <_Player>[];
      await tester.pumpWidget(_page(media, players, 'A', active: false));
      expect(media.requested, isEmpty);
      await tester.pumpWidget(_page(media, players, 'A'));
      await tester.pumpWidget(_page(media, players, 'B'));
      expect(media.requested, ['A', 'B']);
      media.urls[0].complete('file:///old.mov');
      await tester.pumpAndSettle();
      expect(players, isEmpty);
      await tester.pumpWidget(_page(media, players, 'B', active: false));
      media.urls[1].completeError(StateError('old access'));
      await tester.pumpAndSettle();
      expect(find.text('该视频暂时无法播放'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'null and thrown URL failures allow dismiss and only one retry at a time',
    (tester) async {
      final media = _Media();
      var dismissed = false;
      await tester.pumpWidget(
        _page(media, [], 'A', onDismiss: (_) => dismissed = true),
      );
      media.urls.single.complete(null);
      await tester.pumpAndSettle();
      expect(find.text('该视频暂时无法播放'), findsOneWidget);
      await tester.dragFrom(const Offset(60, 70), const Offset(0, 160));
      expect(dismissed, isTrue);
      final retry = find.text('重试');
      await tester.tap(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(media.requested, ['A', 'A']);
      media.urls.last.completeError(StateError('permission changed'));
      await tester.pumpAndSettle();
      expect(retry, findsOneWidget);
      expect(find.text('该视频暂时无法播放'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a failed player is released and an active retry can play then leave',
    (tester) async {
      final media = _Media();
      final players = <_Player>[];
      await tester.pumpWidget(_page(media, players, 'A'));
      media.urls.single.complete('file:///video.mov');
      await tester.pump();
      players.single.ready.completeError(StateError('decoder unavailable'));
      await tester.pumpAndSettle();
      expect(players.single.releases, 1);
      await tester.tap(find.text('重试'));
      media.urls.last.complete('file:///video.mov');
      await tester.pump();
      final player = players.last;
      player.ready.complete();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('播放'));
      expect(player.playCount, 1);
      await tester.pumpWidget(_page(media, players, 'A', active: false));
      await tester.pumpAndSettle();
      expect(player.releases, 1);
      expect(find.byType(VideoPlayer), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a late initialization from the prior page cannot replace the current video',
    (tester) async {
      final media = _Media();
      final players = <_Player>[];
      await tester.pumpWidget(_page(media, players, 'A'));
      media.urls.single.complete('file:///old.mov');
      await tester.pump();
      final old = players.single;
      await tester.pumpWidget(_page(media, players, 'B'));
      media.urls.last.complete('file:///new.mov');
      await tester.pump();
      final current = players.last;
      current.ready.complete();
      old.ready.completeError(StateError('late init error'));
      await tester.pumpAndSettle();
      expect(old.releases, 1);
      expect(find.text('该视频暂时无法播放'), findsNothing);
      expect(
        tester.widget<VideoPlayer>(find.byType(VideoPlayer)).controller,
        same(current),
      );
      expect(tester.takeException(), isNull);
    },
  );
}

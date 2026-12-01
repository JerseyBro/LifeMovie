import 'dart:async';

import 'package:analytics/analytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_app/app/memory_app_root.dart';
import 'package:memory_app/l10n/app_localizations.dart';
import 'package:memory_app/story_library/story_library.dart';
import 'package:memory_domain/memory_domain.dart';

Widget _app(_Library repository, {Analytics? analytics}) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: MemoryAppRoot(
    repository: repository,
    storyLibrary: StoryLibrary.inMemory(),
    analytics: analytics,
  ),
);

void resumeAfterBackground(WidgetTester tester) {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });
  testWidgets(
    'first launch explains access before asking; a return checks silently',
    (tester) async {
      final repository = _Library(MediaPermissionStatus.notDetermined);
      final events = <String>[];
      await tester.pumpWidget(
        _app(
          repository,
          analytics: DebugAnalytics(onEvent: (name, _) => events.add(name)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('发现相册里那些你已经忘记的故事'), findsOneWidget);
      expect(find.textContaining('你的照片留在设备里'), findsOneWidget);
      expect(repository.requests, 0);
      expect(repository.fetches, 0);
      await tester.tap(find.text('开始看看'));
      await tester.pumpAndSettle();
      expect(repository.requests, 1);
      expect(find.text('发现'), findsOneWidget);
      expect(
        events.where((e) => e == 'first_story_card_visible'),
        hasLength(1),
      );
      expect(
        events.where((e) => e == 'memory_candidate_impression'),
        isNotEmpty,
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();
      expect(find.text('发现'), findsOneWidget);
      expect(repository.requests, 1);
    },
  );

  testWidgets(
    'an unchanged authorized library keeps the current detail after backgrounding',
    (tester) async {
      final repository = _Library(MediaPermissionStatus.authorized);
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('继续回看').first);
      await tester.pumpAndSettle();
      resumeAfterBackground(tester);
      await tester.pumpAndSettle();
      expect(find.text('这段记忆'), findsOneWidget);
      expect(repository.requests, 0);
    },
  );

  testWidgets(
    'revoking permission closes open routes before displaying any stories',
    (tester) async {
      final repository = _Library(MediaPermissionStatus.limited);
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('继续回看').first);
      await tester.pumpAndSettle();
      expect(find.text('这段记忆'), findsOneWidget);
      repository.permissionStatus = MediaPermissionStatus.denied;
      resumeAfterBackground(tester);
      await tester.pumpAndSettle();
      expect(find.text('这段记忆'), findsNothing);
      expect(find.text('发现'), findsNothing);
      expect(find.textContaining('当前无法访问照片'), findsOneWidget);
      expect(repository.requests, 0);
    },
  );

  testWidgets('a revoked, slow scan cannot republish media on resume', (
    tester,
  ) async {
    final repository = _Library(MediaPermissionStatus.authorized)
      ..hold = Completer<List<MediaAsset>>();
    await tester.pumpWidget(_app(repository));
    await tester.pump();
    expect(repository.fetches, 1);
    repository.permissionStatus = MediaPermissionStatus.restricted;
    resumeAfterBackground(tester);
    await tester.pump();
    repository.hold!.complete(repository.assets);
    await tester.pumpAndSettle();
    expect(find.text('发现'), findsNothing);
    expect(find.textContaining('当前无法访问照片'), findsOneWidget);
    expect(repository.requests, 0);
  });

  testWidgets(
    'a limited selection completed after a background check still refreshes access',
    (tester) async {
      final repository = _Library(MediaPermissionStatus.limited)
        ..picker = Completer<void>();
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('管理已选择的照片'));
      await tester.pump();
      resumeAfterBackground(tester);
      await tester.pumpAndSettle();
      repository.picker!.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('继续回看'), findsNothing);
      expect(repository.requests, 0);
    },
  );

  testWidgets(
    'limited picker reconstructs saved stories only from current access',
    (tester) async {
      final repository = _Library(MediaPermissionStatus.limited);
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('继续回看').first);
      await tester.pumpAndSettle();
      final save = find.text('留下这段');
      await tester.scrollUntilVisible(
        save,
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('取消保存'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('管理已选择的照片'));
      await tester.pumpAndSettle();
      expect(find.textContaining('继续回看'), findsNothing);
      await tester.tap(find.byTooltip('我的回忆'));
      await tester.pumpAndSettle();
      expect(find.text('保存一段回忆后，可以在这里找到它。'), findsOneWidget);
      expect(repository.requests, 0);
    },
  );
}

class _Library extends MockMediaRepository {
  _Library(MediaPermissionStatus status)
    : super(MockMediaRepository.sampleAssets(), status);

  int requests = 0;
  int fetches = 0;
  Completer<List<MediaAsset>>? hold;
  bool empty = false;
  Completer<void>? picker;

  @override
  Future<MediaPermissionStatus> requestPermission() async {
    requests++;
    return permissionStatus = MediaPermissionStatus.authorized;
  }

  @override
  Future<List<MediaAsset>> fetchAssets({
    int offset = 0,
    int limit = 200,
    MediaTypeFilter filter = MediaTypeFilter.all,
  }) {
    fetches++;
    if (empty) return Future.value([]);
    return hold?.future ??
        super.fetchAssets(offset: offset, limit: limit, filter: filter);
  }

  @override
  Future<MediaPermissionStatus> presentLimitedLibraryPicker() async {
    await picker?.future;
    empty = true;
    return permissionStatus;
  }
}

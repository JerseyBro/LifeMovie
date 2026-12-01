import 'dart:io';

import 'package:flutter/material.dart' hide DateTimeRange;
import 'package:flutter_test/flutter_test.dart';
import 'package:memory_app/l10n/app_localizations.dart';
import 'package:memory_app/story_library/story_library.dart';
import 'package:memory_app/story_library/story_library_page.dart';
import 'package:memory_domain/memory_domain.dart';

MemoryCandidate _story(
  String id,
  List<String> media, {
  List<String> people = const [],
}) => MemoryCandidate(
  id: id,
  type: MemoryCandidateType.samePlaceAcrossYears,
  period: DateTimeRange(DateTime(2020), DateTime(2023)),
  mediaIds: media,
  personIds: people,
  placeIds: [id],
);

void main() {
  late Directory directory;
  late File file;
  final story = _story('place-sensitive-gps', [
    'private/a',
    'private/b',
    'private/c',
  ]);

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('lifemovie-story-test');
    file = File('${directory.path}/choices.json');
  });
  tearDown(() => directory.delete(recursive: true));

  test(
    'saved and hidden choices survive relaunch and undo independently',
    () async {
      final library = StoryLibrary(file)..updateCandidates([story]);
      await Future.wait([
        library.setSaved(story, true),
        library.setHidden(story, true),
      ]);
      expect(library.hiddenCandidates, [story]);
      expect(library.savedCandidates, isEmpty);
      final json = await file.readAsString();
      expect(json, isNot(contains('private/')));
      expect(json, isNot(contains('sensitive-gps')));

      final reopened = StoryLibrary(file)..updateCandidates([story]);
      await reopened.load();
      expect(reopened.hiddenCandidates, [story]);
      await reopened.setHidden(story, false);
      expect(reopened.savedCandidates, [story]);
      await reopened.setSaved(story, false);
      final again = StoryLibrary(file)..updateCandidates([story]);
      await again.load();
      expect(again.savedCandidates, isEmpty);
      expect(again.hiddenCandidates, isEmpty);
    },
  );

  test(
    'renumbered place stays hidden while a reused cluster ID stays visible',
    () async {
      final library = StoryLibrary.inMemory()..updateCandidates([story]);
      await library.setHidden(story, true);
      final reused = _story(story.id, [
        'different/a',
        'different/b',
        'different/c',
      ]);
      final relocated = _story('place-renumbered', [
        'private/c',
        'private/a',
        'new',
      ]);
      library.updateCandidates([reused, relocated]);
      expect(library.isHidden(reused), isFalse);
      expect(library.hiddenCandidates, [relocated]);
      library.updateCandidates([]);
      expect(library.hiddenCandidates, isEmpty);
      await expectLater(library.setHidden(relocated, false), throwsStateError);
      library.updateCandidates([story]);
      expect(library.hiddenCandidates, [story]);
    },
  );

  test(
    'matching does not transfer across people or ambiguous split stories',
    () async {
      final library = StoryLibrary.inMemory()..updateCandidates([story]);
      await library.setSaved(story, true);
      final a = _story('a', ['private/a', 'private/b']);
      final b = _story('b', ['private/c', 'private/b']);
      final person = _story(
        story.id,
        story.mediaIds,
        people: ['different-person'],
      );
      library.updateCandidates([a, b, person]);
      expect(library.savedCandidates, isEmpty);
      library.updateCandidates([a, person]);
      expect(library.savedCandidates, [a]);
    },
  );

  test(
    'read errors preserve existing data and failed writes are retryable',
    () async {
      await file.writeAsString('damaged');
      final library = StoryLibrary(file)..updateCandidates([story]);
      await expectLater(library.setSaved(story, true), throwsFormatException);
      expect(await file.readAsString(), 'damaged');
      expect(library.savedCandidates, isEmpty);
      await file.delete();
      await library.load();
      final obstruction = await Directory('${file.path}.tmp').create();
      await expectLater(
        library.setSaved(story, true),
        throwsA(isA<FileSystemException>()),
      );
      expect(library.isSaved(story), isFalse);
      await obstruction.delete();
      await library.setSaved(story, true);
      expect(library.savedCandidates, [story]);
    },
  );

  test('undo still restores the saved memory after a new scan', () async {
    final library = StoryLibrary(file)..updateCandidates([story]);
    await library.setSaved(story, true);
    final undo = await library.hideWithUndo(story);
    final current = _story('new-id', story.mediaIds.reversed.toList());
    library.updateCandidates([current]);
    expect(library.hiddenCandidates, [current]);
    await undo();
    final again = StoryLibrary(file)..updateCandidates([current]);
    await again.load();
    expect(again.savedCandidates, [current]);
  });

  testWidgets('a user can save, hide and undo from the detail actions', (
    tester,
  ) async {
    final library = StoryLibrary.inMemory()..updateCandidates([story]);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (detail) => Scaffold(
                    body: StoryLibraryActions(
                      library: library,
                      candidate: story,
                      onHidden: () => Navigator.of(detail).pop(),
                    ),
                  ),
                ),
              ),
              child: const Text('detail'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('detail'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('留下这段'));
    await tester.pumpAndSettle();
    expect(find.text('取消保存'), findsOneWidget);
    await tester.tap(find.text('隐藏这段'));
    await tester.pumpAndSettle();
    expect(find.text('detail'), findsOneWidget);
    expect(library.hiddenCandidates, [story]);
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(library.savedCandidates, [story]);
  });

  testWidgets('saved stories open and a hidden story can be recovered', (
    tester,
  ) async {
    final library = StoryLibrary.inMemory()..updateCandidates([story]);
    await library.setSaved(story, true);
    await library.setHidden(story, true);
    MemoryCandidate? opened;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: StoryLibraryPage(
          library: library,
          onOpen: (story) => opened = story,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('保存一段回忆后，可以在这里找到它。'), findsOneWidget);
    await tester.tap(find.text('已隐藏'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('恢复显示'));
    await tester.pumpAndSettle();
    expect(find.text('当前没有可恢复的回忆。'), findsOneWidget);
    await tester.tap(find.text('已保存'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ListTile));
    expect(opened, story);
  });
}

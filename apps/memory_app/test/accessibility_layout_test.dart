import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_app/app/library_access_page.dart';
import 'package:memory_app/l10n/app_localizations.dart';
import 'package:memory_app/media_viewer/viewer_info_sheet.dart';
import 'package:memory_domain/memory_domain.dart';

Widget _largeTextApp(Widget home) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(2)),
    child: child!,
  ),
  home: home,
);

void main() {
  testWidgets(
    'large text keeps the permission action reachable in a short viewport',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(844, 390));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var tapped = false;
      await tester.pumpWidget(
        _largeTextApp(
          LibraryOnboarding(
            permission: MediaPermissionStatus.denied,
            onStart: () => tapped = true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final retry = find.text('再试一次');
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -320));
      await tester.pumpAndSettle();
      expect(retry.hitTestable(), findsOneWidget);
      await tester.tap(retry);
      expect(tapped, isTrue);
    },
  );

  testWidgets(
    'photo information stays readable when city lookup fails with large text',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(844, 390));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _largeTextApp(
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showViewerInfoSheet(
                  context,
                  asset: MediaAsset(
                    id: 'test',
                    type: MediaType.video,
                    creationDate: DateTime(2025, 3, 1),
                    duration: const Duration(seconds: 18),
                    width: 1920,
                    height: 1080,
                    location: const GeoPoint(0, 0),
                  ),
                  repository: _Offline(),
                  memoryScopeLabel: '测试故事',
                ),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final title = find.text('测试故事');
      await tester.ensureVisible(title);
      expect(title.hitTestable(), findsOneWidget);
      expect(find.text('1920 × 1080'), findsOneWidget);
    },
  );
}

class _Offline extends MockMediaRepository {
  @override
  Future<String?> loadPlaceLabel(GeoPoint location) async =>
      throw const MediaFailure('offline', 'unavailable');
}

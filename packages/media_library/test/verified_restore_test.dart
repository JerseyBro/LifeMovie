import 'package:media_library/media_library.dart';
import 'package:test/test.dart';

void main() {
  test(
    'only a complete index matching the current grant is restored',
    () async {
      final index = PersistentMediaIndex.memory();
      addTearDown(index.close);
      final photos = MockMediaRepository.sampleAssets();
      final full = MockMediaRepository(photos);
      expect(await index.restoreVerifiedAssets(full), isNull);
      await index.reconcile(full);
      expect(
        (await index.restoreVerifiedAssets(full))!.map((a) => a.id),
        unorderedEquals(photos.map((a) => a.id)),
      );

      final selection = MockMediaRepository(
        photos.take(2).toList(),
        MediaPermissionStatus.limited,
      );
      expect(await index.restoreVerifiedAssets(selection), isNull);
      final cancelled = ScanCancellationToken()..cancel();
      await index.reconcile(selection, cancellationToken: cancelled);
      expect(await index.restoreVerifiedAssets(full), isNull);
      await index.reconcile(selection);
      expect(await index.restoreVerifiedAssets(selection), hasLength(2));
    },
  );
}

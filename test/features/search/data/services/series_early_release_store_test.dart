import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/features/search/data/services/series_early_release_store.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<SeriesEarlyReleaseStore> storeWith(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return SeriesEarlyReleaseStore(await SharedPreferences.getInstance());
  }

  group('SeriesEarlyReleaseStore', () {
    test('should read a lead back and default to 0 when absent', () async {
      final store = await storeWith({
        '${SeriesEarlyReleaseStore.keyPrefix}100': 7,
      });

      expect(store.get(100), 7);
      expect(store.get(200), 0);
    });

    test('should store a lead as an int and remove it when set to 0', () async {
      final store = await storeWith({});

      await store.set(100, 7);
      expect(store.get(100), 7);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('${SeriesEarlyReleaseStore.keyPrefix}100'), 7);

      await store.set(100, 0);
      expect(store.get(100), 0);
      expect(prefs.getInt('${SeriesEarlyReleaseStore.keyPrefix}100'), isNull);

      // A negative lead removes the key too.
      await store.set(200, 7);
      await store.set(200, -3);
      expect(store.get(200), 0);
    });

    test('should read every lead, skipping invalid entries', () async {
      final store = await storeWith({
        '${SeriesEarlyReleaseStore.keyPrefix}100': 7,
        '${SeriesEarlyReleaseStore.keyPrefix}200': 3,
        // Non-positive values and unparsable ids are skipped.
        '${SeriesEarlyReleaseStore.keyPrefix}300': 0,
        '${SeriesEarlyReleaseStore.keyPrefix}400': -2,
        '${SeriesEarlyReleaseStore.keyPrefix}abc': 5,
        '${SeriesEarlyReleaseStore.keyPrefix}500': 'not-an-int',
        // A key without the prefix is left alone.
        'somethingElse': 9,
      });

      expect(store.getAll(), {100: 7, 200: 3});
    });

    test('should replace every stored lead in replace mode', () async {
      final store = await storeWith({
        '${SeriesEarlyReleaseStore.keyPrefix}100': 7,
        '${SeriesEarlyReleaseStore.keyPrefix}200': 3,
      });

      await store.replaceOrMerge({100: 10, 300: 5}, mode: ImportMode.replace);

      expect(store.getAll(), {100: 10, 300: 5});
    });

    test(
      'should keep the imported lead over the stored one in merge mode',
      () async {
        final store = await storeWith({
          '${SeriesEarlyReleaseStore.keyPrefix}100': 7,
          '${SeriesEarlyReleaseStore.keyPrefix}200': 3,
        });

        // Imported 100 overrides the local 7; 200 keeps its local lead, 300 is
        // new.
        await store.replaceOrMerge({100: 2, 300: 5}, mode: ImportMode.merge);

        expect(store.getAll(), {100: 2, 200: 3, 300: 5});
      },
    );

    test(
      'should keep the imported lead over the stored one in append mode too',
      () async {
        final store = await storeWith({
          '${SeriesEarlyReleaseStore.keyPrefix}100': 7,
        });

        await store.replaceOrMerge({100: 14}, mode: ImportMode.append);

        expect(store.get(100), 14);
      },
    );
  });
}

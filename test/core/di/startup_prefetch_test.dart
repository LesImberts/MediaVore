// StartupPrefetch: opens prefs, the documents dir, Isar and the secure stores
// in parallel so the bootstrap does not wait for them one after the other.
import 'dart:async';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mediavore/core/database/app_database.dart';
import 'package:mediavore/core/di/injection.dart';
import 'package:mediavore/core/di/startup_prefetch.dart';
import 'package:mediavore/core/security/google_books_key_store.dart';
import 'package:mediavore/core/security/tmdb_credential_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void>? _isarCore;

/// Loads the Isar native library once per test process.
Future<void> _initializeIsarCore() => _isarCore ??=
    Isar.initializeIsarCore(download: true).catchError((Object e) {
      _isarCore = null;
      throw e;
    });

/// A fresh scratch directory for one test's Isar database.
Directory _scratchDir() => Directory(
  '${Directory.systemTemp.path}/tmp_startup_prefetch_'
  '${DateTime.now().microsecondsSinceEpoch}',
)..createSync(recursive: true);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  tearDown(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('StartupPrefetch', () {
    test('should open prefs, the documents dir, Isar and the secure stores '
        'with the real loaders', () async {
      await _initializeIsarCore();
      final scratch = _scratchDir();
      final prefetch = StartupPrefetch.start(
        loadPrefs: loadSharedPreferences,
        loadDocumentsDir: () async => scratch.path,
        loadIsar: openAppIsar,
        loadTmdb: loadTmdbCredentialStore,
        loadBooks: loadGoogleBooksKeyStore,
      );

      final values = await (
        prefetch.prefs,
        prefetch.documentsDir,
        prefetch.isar,
        prefetch.tmdb,
        prefetch.books,
      ).wait;
      addTearDown(() async {
        await values.$3.close();
        scratch.deleteSync(recursive: true);
      });

      expect(values.$1, isA<SharedPreferences>());
      expect(values.$2, scratch.path);
      expect(values.$3.isOpen, isTrue);
      expect(values.$4, isA<TmdbCredentialStore>());
      expect(values.$5, isA<GoogleBooksKeyStore>());
    });

    test(
      'should chain Isar after the documents dir and the stores after prefs',
      () async {
        await _initializeIsarCore();
        final scratch = _scratchDir();
        final prefs = await SharedPreferences.getInstance();
        final order = <String>[];
        final prefetch = StartupPrefetch.start(
          loadPrefs: () async {
            order.add('prefs');
            return prefs;
          },
          loadDocumentsDir: () async {
            order.add('documents-dir');
            return scratch.path;
          },
          loadIsar: (path) async {
            order.add('isar:$path');
            return openAppIsar(path);
          },
          loadTmdb: (secureStorage, loaded) async {
            order.add('tmdb:${identical(loaded, prefs)}');
            return TmdbCredentialStore.load(
              secureStorage: secureStorage,
              prefs: loaded,
            );
          },
          loadBooks: (secureStorage) async {
            order.add('books');
            return GoogleBooksKeyStore.load(secureStorage: secureStorage);
          },
        );

        final isar = await prefetch.isar;
        addTearDown(() async {
          if (isar.isOpen) await isar.close();
          scratch.deleteSync(recursive: true);
        });
        await Future.wait([
          prefetch.prefs,
          prefetch.documentsDir,
          prefetch.tmdb,
          prefetch.books,
        ]);

        final isarIndex = order.indexWhere(
          (entry) => entry.startsWith('isar:'),
        );
        final documentsIndex = order.indexOf('documents-dir');
        final prefsIndex = order.indexOf('prefs');
        final tmdbIndex = order.indexWhere(
          (entry) => entry.startsWith('tmdb:'),
        );
        final booksIndex = order.indexOf('books');
        expect(isarIndex, greaterThan(documentsIndex));
        expect(order[isarIndex], 'isar:${scratch.path}');
        expect(tmdbIndex, greaterThan(prefsIndex));
        expect(order[tmdbIndex], 'tmdb:true');
        expect(booksIndex, greaterThan(tmdbIndex));
      },
    );

    test(
      'should open Isar in parallel with prefs and the secure stores',
      () async {
        final prefs = await SharedPreferences.getInstance();
        final documentsDir = Completer<String>();
        final isarStarted = Completer<String>();
        final booksGate = Completer<void>();
        var booksDone = false;
        final prefetch = StartupPrefetch.start(
          loadPrefs: () async => prefs,
          loadDocumentsDir: () => documentsDir.future,
          loadIsar: (path) {
            isarStarted.complete(path);
            return Completer<Isar>().future;
          },
          loadTmdb: loadTmdbCredentialStore,
          loadBooks: (secureStorage) async {
            await booksGate.future;
            final store = await GoogleBooksKeyStore.load(
              secureStorage: secureStorage,
            );
            booksDone = true;
            return store;
          },
        );

        // The documents dir is still pending: prefs and the TMDB store load
        // anyway, they do not wait for Isar.
        await prefetch.tmdb.timeout(const Duration(seconds: 5));
        expect(isarStarted.isCompleted, isFalse);

        // The secure stores are still pending: Isar starts opening anyway.
        documentsDir.complete('/docs');
        expect(
          await isarStarted.future.timeout(const Duration(seconds: 5)),
          '/docs',
        );
        expect(booksDone, isFalse);

        booksGate.complete();
        await prefetch.books;
        expect(booksDone, isTrue);
      },
    );

    test(
      'should migrate a legacy TMDB key from prefs into secure storage',
      () async {
        SharedPreferences.setMockInitialValues({
          TmdbCredentialStore.legacyPrefsKey: 'legacy-tmdb-key',
        });
        final prefetch = StartupPrefetch.start(
          loadPrefs: SharedPreferences.getInstance,
          loadDocumentsDir: () async => '/unused',
          loadIsar: (path) async => throw StateError('not opened'),
          loadTmdb: loadTmdbCredentialStore,
          loadBooks: loadGoogleBooksKeyStore,
        );

        final store = await prefetch.tmdb;
        expect(store.credential, 'legacy-tmdb-key');
        expect(
          await const FlutterSecureStorage().read(
            key: TmdbCredentialStore.secureStorageKey,
          ),
          'legacy-tmdb-key',
        );
        expect(
          (await SharedPreferences.getInstance()).getString(
            TmdbCredentialStore.legacyPrefsKey,
          ),
          isNull,
        );
      },
    );

    test(
      'should surface a failing loader when awaited, without an unhandled async error',
      () async {
        final prefetch = StartupPrefetch.start(
          loadPrefs: () async => throw StateError('prefs boom'),
          loadDocumentsDir: () async => '/unused',
          loadIsar: (path) async => throw StateError('not reached'),
          loadTmdb: (secureStorage, prefs) async =>
              throw StateError('not reached'),
          loadBooks: (secureStorage) async => throw StateError('not reached'),
        );

        await expectLater(prefetch.prefs, throwsA(isA<StateError>()));
      },
    );

    test(
      'should not run the next chain step after a dependency fails',
      () async {
        var booksCalled = false;
        final prefetch = StartupPrefetch.start(
          loadPrefs: () async => throw StateError('prefs boom'),
          loadDocumentsDir: () async => '/unused',
          loadIsar: (path) async => throw StateError('not reached'),
          loadTmdb: (secureStorage, prefs) async =>
              throw StateError('not reached'),
          loadBooks: (secureStorage) async {
            booksCalled = true;
            throw StateError('not reached');
          },
        );

        await expectLater(prefetch.tmdb, throwsA(isA<StateError>()));
        await expectLater(prefetch.books, throwsA(isA<StateError>()));
        expect(booksCalled, isFalse);
      },
    );
  });
}

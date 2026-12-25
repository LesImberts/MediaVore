import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:isar_community/isar.dart';
import 'package:mediavore/core/security/google_books_key_store.dart';
import 'package:mediavore/core/security/tmdb_credential_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Starts the storage-backed bootstrap loads in parallel, before DI consumes
/// them one by one, so none of them stacks on the critical path.
///
/// The loaders are injectable so tests can substitute fakes. Each future is
/// awaited exactly once by DI (`init`), which surfaces failures; the futures
/// are also subscribed at [start] so a failure in one parallel branch cannot
/// crash the process as an unhandled async error.
class StartupPrefetch {
  StartupPrefetch._({
    required this.prefs,
    required this.documentsDir,
    required this.isar,
    required this.tmdb,
    required this.books,
  });

  /// The prefetch started by the current bootstrap, or null at any other time
  /// (background-task wakeups, direct `init` calls in tests).
  ///
  /// `RegisterModule` and `DatabaseModule` resolve their futures from here and
  /// fall back to loading directly when it is null; `bootstrapServices` clears
  /// it once the prefetched instances have been handed to DI (or on failure).
  static StartupPrefetch? active;

  final Future<SharedPreferences> prefs;
  final Future<String> documentsDir;
  final Future<Isar> isar;
  final Future<TmdbCredentialStore> tmdb;
  final Future<GoogleBooksKeyStore> books;

  /// Runs every loader immediately: prefs and the documents directory in
  /// parallel, then Isar once the documents directory is known, and the TMDB
  /// store once prefs are (its legacy migration reads and writes them), with
  /// the Google Books store right after — both write the secure storage, so
  /// the TMDB migration must land first.
  static StartupPrefetch start({
    required Future<SharedPreferences> Function() loadPrefs,
    required Future<String> Function() loadDocumentsDir,
    required Future<Isar> Function(String documentsPath) loadIsar,
    required Future<TmdbCredentialStore> Function(
      FlutterSecureStorage secureStorage,
      SharedPreferences prefs,
    )
    loadTmdb,
    required Future<GoogleBooksKeyStore> Function(
      FlutterSecureStorage secureStorage,
    )
    loadBooks,
  }) {
    const secureStorage = FlutterSecureStorage();
    final prefs = loadPrefs();
    final documentsDir = loadDocumentsDir();
    final isar = documentsDir.then(loadIsar);
    final tmdb = prefs.then((p) => loadTmdb(secureStorage, p));
    final books = tmdb.then((_) => loadBooks(secureStorage));
    final prefetch = StartupPrefetch._(
      prefs: prefs,
      documentsDir: documentsDir,
      isar: isar,
      tmdb: tmdb,
      books: books,
    );
    // Errors are reported where DI awaits the future; subscribing here keeps
    // a failing parallel branch from bubbling up as an unhandled async error.
    for (final future in <Future<Object?>>[
      prefs,
      documentsDir,
      isar,
      tmdb,
      books,
    ]) {
      unawaited(future.then((_) {}, onError: (_) {}));
    }
    return prefetch;
  }
}

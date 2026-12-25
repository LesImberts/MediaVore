import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/features/books/data/datasources/adaptation_cache.dart';
import 'package:mediavore/features/books/data/models/wikidata_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late DateTime now;
  late AdaptationCache cache;
  late SharedPreferences prefs;

  setUp(() async {
    now = DateTime(2026, 12, 1, 12);
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    cache = AdaptationCache(prefs, clock: () => now);
  });

  test('should build the source books key from tmdb id and type', () {
    expect(
      AdaptationCache.sourceBooksKey(841, MediaType.movie),
      'wikidata_adaptation_media_movie_841',
    );
    expect(
      AdaptationCache.sourceBooksKey(19566, MediaType.tv),
      'wikidata_adaptation_media_tv_19566',
    );
  });

  test('should build the adaptations key from work id and ISBN-13', () {
    expect(
      AdaptationCache.adaptationsKey(workId: 'OL893415W'),
      'wikidata_adaptation_book_OL893415W_none',
    );
    expect(
      AdaptationCache.adaptationsKey(
        workId: 'OL893415W',
        isbn13: '9780441172719',
      ),
      'wikidata_adaptation_book_OL893415W_9780441172719',
    );
    expect(
      AdaptationCache.adaptationsKey(),
      'wikidata_adaptation_book_none_none',
    );
  });

  test('should round-trip source books through the preferences', () async {
    const books = [
      WikidataBook(
        label: 'Dune',
        openLibraryWorkId: 'OL893415W',
        openLibraryEditionId: 'OL893527M',
        isbn13: '9780441172719',
        year: 1965,
      ),
    ];
    const key = 'wikidata_adaptation_media_movie_841';

    await cache.writeSourceBooks(key, books);

    final cached = cache.readSourceBooks(key);
    expect(cached, isNotNull);
    expect(cached!.books, books);
    expect(cached.failed, isFalse);
    expect(prefs.getString(key), isNotNull);
  });

  test(
    'should rebuild the value from preferences when memory is empty',
    () async {
      const book = WikidataBook(label: 'Dune', openLibraryWorkId: 'OL893415W');
      const key = 'wikidata_adaptation_media_movie_841';

      await cache.writeSourceBooks(key, const [book]);
      // A fresh cache instance has no memory entries and must read the prefs.
      final second = AdaptationCache(prefs, clock: () => now);

      final cached = second.readSourceBooks(key);
      expect(cached!.books, const [book]);
    },
  );

  test('should clear the cached value when the books list is empty', () {
    final cached = cache.readSourceBooks('wikidata_adaptation_media_movie_841');
    expect(cached, isNull);
  });

  test('should mark a failed source books request', () async {
    const key = 'wikidata_adaptation_media_movie_841';

    await cache.writeSourceBooksFailure(key);

    final cached = cache.readSourceBooks(key);
    expect(cached, isNotNull);
    expect(cached!.books, isEmpty);
    expect(cached.failed, isTrue);
  });

  test('should round-trip adaptations and their failure flag', () async {
    const key = 'wikidata_adaptation_book_OL893415W_none';
    const adaptations = [
      WikidataAdaptation(tmdbId: 841, isTv: false, label: 'Dune', year: 1984),
      WikidataAdaptation(
        tmdbId: 19566,
        isTv: true,
        label: 'Frank Herbert\'s Dune',
      ),
    ];

    await cache.writeAdaptations(key, adaptations);
    final cached = cache.readAdaptations(key);
    expect(cached!.adaptations, adaptations);
    expect(cached.failed, isFalse);

    await cache.writeAdaptationsFailure(key);
    final failed = cache.readAdaptations(key);
    expect(failed!.adaptations, isEmpty);
    expect(failed.failed, isTrue);
  });

  test('should expose hits within the 30-day TTL only', () async {
    const key = 'wikidata_adaptation_media_movie_841';
    await cache.writeSourceBooks(key, const [
      WikidataBook(label: 'Dune', openLibraryWorkId: 'OL893415W'),
    ]);

    now = now.add(const Duration(days: 29, hours: 23));
    expect(cache.readSourceBooks(key), isNotNull);

    now = now.add(const Duration(hours: 2)); // 30 days later
    expect(cache.readSourceBooks(key), isNull);
  });

  test('should expose misses within the 1-day TTL only', () async {
    const adaptationsKey = 'wikidata_adaptation_book_OL893415W_none';

    await cache.writeAdaptations(adaptationsKey, const []);

    now = now.add(const Duration(hours: 23));
    expect(cache.readAdaptations(adaptationsKey), isNotNull);

    now = now.add(const Duration(hours: 2)); // 1 day later
    expect(cache.readAdaptations(adaptationsKey), isNull);
  });

  test('should expose failures within the 10-minute TTL only', () async {
    const booksKey = 'wikidata_adaptation_media_movie_841';
    await cache.writeSourceBooksFailure(booksKey);

    now = now.add(const Duration(minutes: 9));
    expect(cache.readSourceBooks(booksKey)!.failed, isTrue);

    now = now.add(const Duration(minutes: 1)); // 10 minutes later
    expect(cache.readSourceBooks(booksKey), isNull);
  });

  test(
    'should expire an old persisted failure entry after 10 minutes',
    () async {
      const key = 'wikidata_adaptation_media_movie_841';
      final writtenAt = now.subtract(const Duration(minutes: 9));
      await prefs.setString(
        key,
        jsonEncode({
          'at': writtenAt.millisecondsSinceEpoch,
          'failed': true,
          'items': <Object>[],
        }),
      );

      expect(cache.readSourceBooks(key)!.failed, isTrue);

      now = now.add(const Duration(minutes: 1)); // 10 minutes after the write
      expect(cache.readSourceBooks(key), isNull);
    },
  );

  test('should drop an expired entry from the preferences', () async {
    const key = 'wikidata_adaptation_media_movie_841';
    await cache.writeSourceBooks(key, const [
      WikidataBook(label: 'Dune', openLibraryWorkId: 'OL893415W'),
    ]);
    expect(prefs.getString(key), isNotNull);

    now = now.add(const Duration(days: 31));
    final second = AdaptationCache(prefs, clock: () => now);
    expect(second.readSourceBooks(key), isNull);

    // The read removes the expired entry from the preferences.
    await Future<void>.delayed(Duration.zero);
    expect(prefs.getString(key), isNull);
  });

  test('should ignore corrupted preference values', () async {
    const key = 'wikidata_adaptation_media_movie_841';
    await prefs.setString(key, 'not json');

    expect(cache.readSourceBooks(key), isNull);

    await prefs.setString(key, jsonEncode({'at': 'nope', 'items': 'wrong'}));
    expect(cache.readSourceBooks(key), isNull);
  });
}

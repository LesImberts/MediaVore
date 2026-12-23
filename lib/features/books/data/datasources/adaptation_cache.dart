import 'dart:async';
import 'dart:convert';

import 'package:injectable/injectable.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/utils/json_maps.dart';
import 'package:mediavore/features/books/data/models/wikidata_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A cached Wikidata answer: an empty list is a recorded miss, [failed] marks
/// a failed request that must not be retried before
/// [AdaptationCache.failureTtl].
class CachedSourceBooks {
  const CachedSourceBooks(this.books, {this.failed = false});

  final List<WikidataBook> books;
  final bool failed;
}

/// See [CachedSourceBooks].
class CachedAdaptations {
  const CachedAdaptations(this.adaptations, {this.failed = false});

  final List<WikidataAdaptation> adaptations;
  final bool failed;
}

/// Persists Wikidata adaptation results in [SharedPreferences].
///
/// Hits are kept for [hitTtl] days, misses (no result) for [missTtl] day and
/// failures for [failureTtl], so an offline device does not hammer a failing
/// query in a loop yet retries soon after connectivity comes back. The TTL is
/// evaluated at read time, so entries persisted as failed by older versions
/// expire under the new [failureTtl] too. A session-level memory map avoids
/// re-reading the preferences.
@lazySingleton
class AdaptationCache {
  static const String keyPrefix = 'wikidata_adaptation_';
  static const Duration hitTtl = Duration(days: 30);
  static const Duration missTtl = Duration(days: 1);
  static const Duration failureTtl = Duration(minutes: 10);

  final SharedPreferences _prefs;
  final DateTime Function() _now;
  final Map<String, _CacheEntry> _memory = {};

  AdaptationCache(
    SharedPreferences prefs, {
    @ignoreParam DateTime Function()? clock,
  }) : _prefs = prefs,
       _now = clock ?? DateTime.now;

  /// Key of the source books of a film or series.
  static String sourceBooksKey(int tmdbId, MediaType type) =>
      '${keyPrefix}media_${type.name}_$tmdbId';

  /// Key of the adaptations of a book, matched by work id or ISBN-13.
  static String adaptationsKey({String? workId, String? isbn13}) =>
      '${keyPrefix}book_${workId ?? 'none'}_${isbn13 ?? 'none'}';

  CachedSourceBooks? readSourceBooks(String key) {
    final entry = _read(key);
    if (entry == null) return null;
    return CachedSourceBooks([
      for (final item in entry.items)
        if (item.isNotEmpty) WikidataBook.fromJson(item),
    ], failed: entry.failed);
  }

  Future<void> writeSourceBooks(String key, List<WikidataBook> books) =>
      _write(key, items: [for (final book in books) book.toJson()]);

  Future<void> writeSourceBooksFailure(String key) =>
      _write(key, items: const [], failed: true);

  CachedAdaptations? readAdaptations(String key) {
    final entry = _read(key);
    if (entry == null) return null;
    return CachedAdaptations([
      for (final item in entry.items)
        if (item.isNotEmpty) WikidataAdaptation.fromJson(item),
    ], failed: entry.failed);
  }

  Future<void> writeAdaptations(
    String key,
    List<WikidataAdaptation> adaptations,
  ) => _write(key, items: [for (final a in adaptations) a.toJson()]);

  Future<void> writeAdaptationsFailure(String key) =>
      _write(key, items: const [], failed: true);

  _CacheEntry? _read(String key) {
    final inMemory = _memory[key];
    if (inMemory != null) {
      if (!_isExpired(inMemory)) return inMemory;
      _memory.remove(key);
      unawaited(_prefs.remove(key));
      return null;
    }

    final raw = _prefs.getString(key);
    if (raw == null) return null;
    final entry = _decode(raw);
    if (entry == null || _isExpired(entry)) {
      unawaited(_prefs.remove(key));
      return null;
    }
    _memory[key] = entry;
    return entry;
  }

  Future<void> _write(
    String key, {
    required List<Map<String, dynamic>> items,
    bool failed = false,
  }) async {
    final entry = _CacheEntry(fetchedAt: _now(), items: items, failed: failed);
    _memory[key] = entry;
    await _prefs.setString(
      key,
      jsonEncode({
        'at': entry.fetchedAt.millisecondsSinceEpoch,
        'failed': entry.failed,
        'items': entry.items,
      }),
    );
  }

  bool _isExpired(_CacheEntry entry) {
    final ttl = entry.failed
        ? failureTtl
        : entry.items.isEmpty
        ? missTtl
        : hitTtl;
    return _now().difference(entry.fetchedAt) >= ttl;
  }

  static _CacheEntry? _decode(String raw) {
    try {
      final data = jsonObject(jsonDecode(raw));
      if (data == null) return null;
      final at = data['at'];
      if (at is! int) return null;
      return _CacheEntry(
        fetchedAt: DateTime.fromMillisecondsSinceEpoch(at),
        items: jsonObjectList(data['items']),
        failed: data['failed'] == true,
      );
    } catch (_) {
      return null;
    }
  }
}

class _CacheEntry {
  const _CacheEntry({
    required this.fetchedAt,
    required this.items,
    required this.failed,
  });

  final DateTime fetchedAt;
  final List<Map<String, dynamic>> items;
  final bool failed;
}

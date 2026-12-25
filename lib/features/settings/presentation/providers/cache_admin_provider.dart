import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:mediavore/core/domain/entities/media_details.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/l10n/app_language.dart';
import 'package:mediavore/core/l10n/locale_service.dart';
import 'package:mediavore/core/utils/json_maps.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:mediavore/l10n/generated/app_localizations.dart';

/// Result of the last storage operation (data import or missing-data refetch).
enum StorageOperationResult { none, success, failure }

/// Cache and storage actions of the data settings page, offered by
/// [CacheAdminProvider] and, as a facade over it, by `SearchProvider`.
abstract interface class CacheAdminActions {
  int get cacheSize;
  int get seenDbSize;
  bool get isCacheLoading;
  bool get isDbSizeLoading;
  bool get isImporting;
  double get importProgress;
  String get importStatus;
  StorageOperationResult get lastOperationResult;
  String? get lastOperationError;
  ValueListenable<CacheWarmupProgress?> get cacheWarmupProgress;

  Future<void> updateCacheSize();
  Future<void> updateSeenDbSize();
  Future<void> clearCache({required bool complete});
  Future<void> fillCache();
  void cancelCacheFill();
  Future<void> refetchMissingData();
  Future<List<int>> exportAllData();
  Future<void> importAllData(List<int> zipBytes, {ImportMode mode});
}

/// Provider dedicated to local TMDB cache and database storage administration.
class CacheAdminProvider with ChangeNotifier implements CacheAdminActions {
  CacheAdminProvider(this.repository, {this.localeService}) {
    unawaited(init());
  }

  final MediaRepository repository;
  final LocaleService? localeService;

  int _cacheSize = 0;
  int _seenDbSize = 0;
  bool _isCacheLoading = false;
  bool _isDbSizeLoading = false;
  bool _isImporting = false;
  double _importProgress = 0.0;
  String _importStatus = '';
  StorageOperationResult _lastOperationResult = StorageOperationResult.none;
  String? _lastOperationError;

  @override
  int get cacheSize => _cacheSize;
  @override
  int get seenDbSize => _seenDbSize;
  @override
  bool get isCacheLoading => _isCacheLoading;
  @override
  bool get isDbSizeLoading => _isDbSizeLoading;
  @override
  bool get isImporting => _isImporting;
  @override
  double get importProgress => _importProgress;
  @override
  String get importStatus => _importStatus;
  @override
  StorageOperationResult get lastOperationResult => _lastOperationResult;
  @override
  String? get lastOperationError => _lastOperationError;
  @override
  ValueListenable<CacheWarmupProgress?> get cacheWarmupProgress =>
      repository.cacheWarmupProgress;

  @override
  void cancelCacheFill() => repository.cancelCacheWarmup();

  AppLocalizations get _l10n => lookupAppLocalizations(
    (localeService?.current ?? fallbackAppLanguage).locale,
  );

  Future<void> init() async {
    try {
      await updateCacheSize();
      await updateSeenDbSize();
    } catch (e) {
      // The constructor fires init() unawaited: an error here must not become
      // an uncaught async error.
      debugPrint('[CacheAdminProvider] init failed: $e');
    }
  }

  @override
  Future<void> updateCacheSize() async {
    _isCacheLoading = true;
    notifyListeners();
    try {
      _cacheSize = await repository.getCacheSize();
    } finally {
      _isCacheLoading = false;
      notifyListeners();
    }
  }

  @override
  Future<void> updateSeenDbSize() async {
    _isDbSizeLoading = true;
    notifyListeners();
    try {
      _seenDbSize = await repository.getSeenDbSize();
    } finally {
      _isDbSizeLoading = false;
      notifyListeners();
    }
  }

  @override
  Future<void> clearCache({required bool complete}) async {
    _isCacheLoading = true;
    notifyListeners();
    try {
      await repository.clearCache(complete: complete);
      _cacheSize = await repository.getCacheSize();
    } finally {
      _isCacheLoading = false;
      notifyListeners();
    }
  }

  @override
  Future<void> fillCache() async {
    _isCacheLoading = true;
    notifyListeners();
    try {
      await repository.fillCache();
      _cacheSize = await repository.getCacheSize();
    } finally {
      _isCacheLoading = false;
      notifyListeners();
    }
  }

  @override
  Future<List<int>> exportAllData() {
    return repository.exportAllData();
  }

  Future<void> clearQuickAddItems() async {
    await repository.clearQuickAddItems();
  }

  Future<void> populateQuickAddFromSeenHistory() async {
    await repository.populateQuickAddFromSeenHistory();
  }

  /// Imports [zipBytes]; [onImported] runs after a successful import, while
  /// [isImporting] is still true. [lastOperationResult] is `success` only once
  /// [onImported] (the post-import cache reload) completed, `failure` when the
  /// repository import or [onImported] threw.
  @override
  Future<void> importAllData(
    List<int> zipBytes, {
    ImportMode mode = ImportMode.append,
    Future<void> Function()? onImported,
  }) async {
    _isImporting = true;
    _importProgress = 0.0;
    _importStatus = _l10n.progressImportingAll;
    _lastOperationResult = StorageOperationResult.none;
    _lastOperationError = null;
    notifyListeners();

    try {
      await repository.importAllData(
        zipBytes,
        mode: mode,
        onProgress: (p, s) {
          _importProgress = p;
          _importStatus = s;
          notifyListeners();
        },
      );
      // The post-import cache reload is part of the import: keep reporting
      // progress ("done" only once the reload finished).
      _importStatus = _l10n.progressReloadingCache;
      notifyListeners();
      await onImported?.call();

      _importProgress = 1.0;
      _importStatus = _l10n.progressDone;
      _lastOperationResult = StorageOperationResult.success;
    } catch (e) {
      _lastOperationResult = StorageOperationResult.failure;
      _lastOperationError = '$e';
      _importStatus = _l10n.progressError('$e');
    } finally {
      await updateCacheSize();
      await updateSeenDbSize();
      _isImporting = false;
      notifyListeners();
    }
  }

  @override
  Future<void> refetchMissingData() async {
    _isImporting = true;
    _importProgress = 0.0;
    _importStatus = _l10n.progressRefetchingRuntimes;
    _lastOperationResult = StorageOperationResult.none;
    _lastOperationError = null;
    notifyListeners();

    try {
      final seenItems = await repository.getSeenItems();
      final itemsToUpdate = seenItems
          .where((i) => i.id != null && (i.runtime == null || i.runtime == 0))
          .toList();

      // One lookup per show/season and per show, not per seen entry: several
      // watched episodes of the same season share one season fetch, and the
      // show details (whole-series items and the episode fallback) one fetch
      // per (tmdbId, type), since a movie and a show can share a TMDB id. A
      // failing future stays cached: each following item of the same key
      // rethrows it and is handled by its own catch below.
      final seasons = <(int, int), Future<Map<String, dynamic>>>{};
      final mediaDetails = <(int, MediaType), Future<MediaDetails>>{};
      Future<Map<String, dynamic>> seasonOf(int tmdbId, int seasonNumber) =>
          seasons.putIfAbsent((
            tmdbId,
            seasonNumber,
          ), () => repository.getSeasonDetails(tmdbId, seasonNumber));
      Future<MediaDetails> detailsOf(int tmdbId, MediaType type) =>
          mediaDetails.putIfAbsent((
            tmdbId,
            type,
          ), () => repository.getMediaDetails(tmdbId, type: type));

      int processed = 0;
      for (final item in itemsToUpdate) {
        _importProgress = processed / itemsToUpdate.length;
        _importStatus = _l10n.progressRefetchingItem(item.title);
        notifyListeners();

        try {
          int? runtime;
          if (item.type == MediaType.tv &&
              item.seasonNumber != null &&
              item.episodeNumber != null) {
            try {
              final season = await seasonOf(item.tmdbId, item.seasonNumber!);
              final episode = jsonObjectList(season['episodes'])
                  .where((e) => e['episode_number'] == item.episodeNumber)
                  .firstOrNull;
              if (episode != null) {
                runtime = episode['runtime'] as int?;
              }
            } catch (e) {
              // The show runtime below stays a better estimate than nothing.
              debugPrint(
                '[CacheAdminProvider] season lookup for ${item.title} '
                'failed: $e',
              );
            }
            if (runtime == null || runtime <= 0) {
              final details = await detailsOf(item.tmdbId, item.type);
              runtime = details.item.runtime;
            }
          } else {
            final details = await detailsOf(item.tmdbId, item.type);
            runtime = details.item.runtime;
          }
          if (runtime != null && runtime > 0) {
            final updated = item.copyWith(runtime: runtime);
            await repository.updateSeenEntry(updated);
          }
        } catch (e) {
          debugPrint(
            '[CacheAdminProvider] refetch runtime for ${item.title} failed: $e',
          );
        }

        processed++;
      }

      _importProgress = 1.0;
      _importStatus = _l10n.progressDone;
      _lastOperationResult = StorageOperationResult.success;
    } catch (e) {
      _lastOperationResult = StorageOperationResult.failure;
      _lastOperationError = '$e';
      _importStatus = _l10n.progressError('$e');
    } finally {
      await updateSeenDbSize();
      _isImporting = false;
      notifyListeners();
    }
  }
}

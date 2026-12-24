import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:isar_community/isar.dart';
import 'package:mediavore/core/cache/media_cache.dart';
import 'package:mediavore/core/domain/entities/liked_item_info.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/domain/entities/person_summary.dart';
import 'package:mediavore/core/domain/entities/seen_item.dart';
import 'package:mediavore/core/l10n/app_language.dart';
import 'package:mediavore/core/l10n/locale_service.dart';
import 'package:mediavore/core/security/google_books_key_store.dart';
import 'package:mediavore/core/security/tmdb_credential_store.dart';
import 'package:mediavore/features/achievements/domain/repositories/achievement_repository.dart';
import 'package:mediavore/features/achievements/presentation/providers/achievement_provider.dart';
import 'package:mediavore/features/books/data/datasources/adaptation_cache.dart';
import 'package:mediavore/features/books/data/datasources/book_link_resolver.dart';
import 'package:mediavore/features/books/data/datasources/book_local_data_source.dart';
import 'package:mediavore/features/books/data/datasources/google_books_data_source.dart';
import 'package:mediavore/features/books/data/datasources/wikidata_data_source.dart';
import 'package:mediavore/features/books/domain/repositories/adaptation_repository.dart';
import 'package:mediavore/features/books/domain/repositories/book_library_repository.dart';
import 'package:mediavore/features/books/domain/repositories/book_repository.dart';
import 'package:mediavore/features/media_details/data/datasources/manual_media_local_data_source.dart';
import 'package:mediavore/features/media_details/data/datasources/media_list_local_data_source.dart';
import 'package:mediavore/features/media_details/data/datasources/video_link_resolver.dart';
import 'package:mediavore/features/media_details/data/models/swipe_decision_model.dart';
import 'package:mediavore/features/search/data/datasources/media_remote_data_source.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MockDio extends Mock implements Dio {}

class MockVideoLinkResolver extends Mock implements VideoLinkResolver {}

class MockManualMediaLocalDataSource extends Mock
    implements ManualMediaLocalDataSource {}

class MockMediaRepository extends Mock implements MediaRepository {
  final Map<int, DateTime> _rewatchStarts = {};
  final Map<int, int> _earlyReleaseDays = {};

  @override
  DateTime? getSeriesRewatchStart(int tmdbId) {
    try {
      return super.noSuchMethod(
            Invocation.method(#getSeriesRewatchStart, [tmdbId]),
          )
          as DateTime?;
    } catch (_) {
      return _rewatchStarts[tmdbId];
    }
  }

  @override
  int getSeriesEarlyReleaseDays(int tmdbId) {
    try {
      return super.noSuchMethod(
            Invocation.method(#getSeriesEarlyReleaseDays, [tmdbId]),
          )
          as int;
    } catch (_) {
      return _earlyReleaseDays[tmdbId] ?? 0;
    }
  }

  @override
  Future<void> setSeriesEarlyReleaseDays(int tmdbId, int leadDays) {
    try {
      return super.noSuchMethod(
            Invocation.method(#setSeriesEarlyReleaseDays, [tmdbId, leadDays]),
          )
          as Future<void>;
    } catch (_) {
      _earlyReleaseDays[tmdbId] = leadDays;
      return Future.value();
    }
  }

  @override
  Future<void> reanchorSeries(int tmdbId) {
    try {
      return super.noSuchMethod(Invocation.method(#reanchorSeries, [tmdbId]))
          as Future<void>;
    } catch (_) {
      return Future.value();
    }
  }

  @override
  Future<void> setSeriesRewatchStart(int tmdbId, DateTime date) {
    try {
      return super.noSuchMethod(
            Invocation.method(#setSeriesRewatchStart, [tmdbId, date]),
          )
          as Future<void>;
    } catch (_) {
      _rewatchStarts[tmdbId] = date;
      return Future.value();
    }
  }

  @override
  Future<void> clearSeriesRewatchStart(int tmdbId) {
    try {
      return super.noSuchMethod(
            Invocation.method(#clearSeriesRewatchStart, [tmdbId]),
          )
          as Future<void>;
    } catch (_) {
      _rewatchStarts.remove(tmdbId);
      return Future.value();
    }
  }

  @override
  Future<void> prefetchSeasons(int tvId, Iterable<int> seasonNumbers) {
    try {
      return super.noSuchMethod(
            Invocation.method(#prefetchSeasons, [tvId, seasonNumbers]),
          )
          as Future<void>;
    } catch (_) {
      return Future.value();
    }
  }

  final ValueNotifier<CacheWarmupProgress?> _cacheWarmupProgress =
      ValueNotifier(null);

  @override
  ValueListenable<CacheWarmupProgress?> get cacheWarmupProgress {
    try {
      return super.noSuchMethod(Invocation.getter(#cacheWarmupProgress))
          as ValueListenable<CacheWarmupProgress?>;
    } catch (_) {
      return _cacheWarmupProgress;
    }
  }

  @override
  void cancelCacheWarmup() {
    try {
      super.noSuchMethod(Invocation.method(#cancelCacheWarmup, []));
    } catch (_) {}
  }

  @override
  Future<List<QuickAddItem>> getQuickAddItems() {
    try {
      return super.noSuchMethod(Invocation.method(#getQuickAddItems, []))
          as Future<List<QuickAddItem>>;
    } catch (_) {
      return Future.value(<QuickAddItem>[]);
    }
  }

  @override
  Future<List<InProgressItem>> getInProgressItems() {
    try {
      return super.noSuchMethod(Invocation.method(#getInProgressItems, []))
          as Future<List<InProgressItem>>;
    } catch (_) {
      return Future.value(<InProgressItem>[]);
    }
  }

  @override
  Future<List<QuickAddOptOut>> getQuickAddOptOuts() {
    try {
      return super.noSuchMethod(Invocation.method(#getQuickAddOptOuts, []))
          as Future<List<QuickAddOptOut>>;
    } catch (_) {
      return Future.value(<QuickAddOptOut>[]);
    }
  }

  @override
  Future<List<LikedItemInfo>> getLikedItems() {
    try {
      return super.noSuchMethod(Invocation.method(#getLikedItems, []))
          as Future<List<LikedItemInfo>>;
    } catch (_) {
      return Future.value(<LikedItemInfo>[]);
    }
  }

  @override
  Future<List<MediaItem>> getListMediaItems(String listName) {
    try {
      return super.noSuchMethod(
            Invocation.method(#getListMediaItems, [listName]),
          )
          as Future<List<MediaItem>>;
    } catch (_) {
      return Future.value(<MediaItem>[]);
    }
  }

  @override
  Future<List<MediaItem>> getRecommendedMedia(int id, MediaType type) {
    try {
      return super.noSuchMethod(
            Invocation.method(#getRecommendedMedia, [id, type]),
          )
          as Future<List<MediaItem>>;
    } catch (_) {
      return Future.value(<MediaItem>[]);
    }
  }

  @override
  Future<List<PersonSummary>> searchPeople(String query, {int page = 1}) {
    try {
      return super.noSuchMethod(
            Invocation.method(#searchPeople, [query], {#page: page}),
          )
          as Future<List<PersonSummary>>;
    } catch (_) {
      return Future.value(<PersonSummary>[]);
    }
  }

  @override
  Future<void> removeQuickAddItemById(int isarId) {
    try {
      return super.noSuchMethod(
            Invocation.method(#removeQuickAddItemById, [isarId]),
          )
          as Future<void>;
    } catch (_) {
      return Future.value();
    }
  }

  @override
  Future<void> optOutSeries(
    int tmdbId, {
    int? seasonNumber,
    int? episodeNumber,
  }) {
    try {
      return super.noSuchMethod(
            Invocation.method(
              #optOutSeries,
              [tmdbId],
              {#seasonNumber: seasonNumber, #episodeNumber: episodeNumber},
            ),
          )
          as Future<void>;
    } catch (_) {
      return Future.value();
    }
  }

  @override
  Future<void> clearOptOutSeries(
    int tmdbId, {
    int? seasonNumber,
    int? episodeNumber,
  }) {
    try {
      return super.noSuchMethod(
            Invocation.method(
              #clearOptOutSeries,
              [tmdbId],
              {#seasonNumber: seasonNumber, #episodeNumber: episodeNumber},
            ),
          )
          as Future<void>;
    } catch (_) {
      return Future.value();
    }
  }

  @override
  Future<void> populateQuickAddFromSeenHistory({
    int? tmdbId,
    int? tailSeason,
    int? tailEpisode,
  }) {
    try {
      return super.noSuchMethod(
            Invocation.method(#populateQuickAddFromSeenHistory, [], {
              #tmdbId: tmdbId,
              #tailSeason: tailSeason,
              #tailEpisode: tailEpisode,
            }),
          )
          as Future<void>;
    } catch (_) {
      return Future.value();
    }
  }

  @override
  Future<void> updateSeenEntry(SeenItem item) {
    try {
      return super.noSuchMethod(Invocation.method(#updateSeenEntry, [item]))
          as Future<void>;
    } catch (_) {
      return Future.value();
    }
  }

  @override
  Future<Set<int>> getDecidedTmdbIds() {
    try {
      return super.noSuchMethod(Invocation.method(#getDecidedTmdbIds, []))
          as Future<Set<int>>;
    } catch (_) {
      return Future.value(<int>{});
    }
  }

  @override
  Future<List<SwipeDecisionModel>> getSwipeDecisions() {
    try {
      return super.noSuchMethod(Invocation.method(#getSwipeDecisions, []))
          as Future<List<SwipeDecisionModel>>;
    } catch (_) {
      return Future.value(<SwipeDecisionModel>[]);
    }
  }

  @override
  Future<void> recordSwipeDecision(SwipeDecisionModel decision) {
    try {
      return super.noSuchMethod(
            Invocation.method(#recordSwipeDecision, [decision]),
          )
          as Future<void>;
    } catch (_) {
      return Future.value();
    }
  }

  @override
  Future<void> recordSwipeDecisions(List<SwipeDecisionModel> decisions) {
    try {
      return super.noSuchMethod(
            Invocation.method(#recordSwipeDecisions, [decisions]),
          )
          as Future<void>;
    } catch (_) {
      return Future.value();
    }
  }

  @override
  Future<SwipeDecisionModel?> undoLastSwipeDecision() {
    try {
      return super.noSuchMethod(Invocation.method(#undoLastSwipeDecision, []))
          as Future<SwipeDecisionModel?>;
    } catch (_) {
      return Future.value();
    }
  }

  @override
  Future<void> clearAllSwipeDecisions() {
    try {
      return super.noSuchMethod(Invocation.method(#clearAllSwipeDecisions, []))
          as Future<void>;
    } catch (_) {
      return Future.value();
    }
  }

  @override
  Stream<void> watchNotifiedItems() {
    try {
      return super.noSuchMethod(Invocation.method(#watchNotifiedItems, []))
          as Stream<void>;
    } catch (_) {
      return const Stream.empty();
    }
  }

  @override
  Future<List<MediaItem?>> getCachedMediaItems(List<(int, MediaType)> keys) {
    try {
      return super.noSuchMethod(Invocation.method(#getCachedMediaItems, [keys]))
          as Future<List<MediaItem?>>;
    } catch (_) {
      return Future.value(<MediaItem?>[]);
    }
  }
}

class MockSharedPreferences extends Mock implements SharedPreferences {}

class MockMediaRemoteDataSource extends Mock implements MediaRemoteDataSource {}

class MockMediaListLocalDataSource extends Mock
    implements MediaListLocalDataSource {}

class MockIsar extends Mock implements Isar {}

class MockMediaCache extends Mock implements MediaCache {}

class MockAchievementRepository extends Mock implements AchievementRepository {}

class MockAchievementProvider extends Mock implements AchievementProvider {}

class FakeSeenItem extends Fake implements SeenItem {}

class FakeMediaItem extends Fake implements MediaItem {}

class FakeQuickAddItem extends Fake implements QuickAddItem {}

class MockFlutterSecureStorage extends Mock implements FlutterSecureStorage {}

class MockBookRepository extends Mock implements BookRepository {}

class MockBookLinkResolver extends Mock implements BookLinkResolver {}

class MockBookLibraryRepository extends Mock implements BookLibraryRepository {}

class MockGoogleBooksDataSource extends Mock implements GoogleBooksDataSource {}

class MockBookLocalDataSource extends Mock implements BookLocalDataSource {}

class MockWikidataDataSource extends Mock implements WikidataDataSource {}

class MockAdaptationCache extends Mock implements AdaptationCache {}

class MockAdaptationRepository extends Mock implements AdaptationRepository {}

/// In-memory stand-in for [TmdbCredentialStore].
class FakeTmdbCredentialStore extends Fake implements TmdbCredentialStore {
  FakeTmdbCredentialStore([this._credential = '']);

  String _credential;

  @override
  String get credential => _credential;

  @override
  Future<void> save(String value) async => _credential = value.trim();
}

/// In-memory stand-in for [GoogleBooksKeyStore].
class FakeGoogleBooksKeyStore extends Fake implements GoogleBooksKeyStore {
  FakeGoogleBooksKeyStore([this._key = '']);

  String _key;

  @override
  String get value => _key;

  @override
  bool get hasValue => _key.trim().isNotEmpty;

  @override
  Future<void> save(String value) async => _key = value.trim();
}

/// [LocaleService] stand-in exposing a fixed TMDB language and app language.
class FakeLocaleService extends Fake implements LocaleService {
  FakeLocaleService([this.tmdbLanguage = 'en-US']);

  @override
  String tmdbLanguage;

  @override
  AppLanguage get current =>
      appLanguageForCode(tmdbLanguage.split('-').first) ?? englishLanguage;
}

/// A [MediaDetailsBundle] holding [item] and empty optional parts, as
/// returned by `MediaRemoteDataSource.getMediaDetailsBundle`.
MediaDetailsBundle bundleOf(MediaItem item) => MediaDetailsBundle(
  item: item,
  credits: const {'cast': <dynamic>[], 'crew': <dynamic>[]},
  similar: const [],
  recommendations: const [],
  watchProviders: const {},
  videos: const [],
);

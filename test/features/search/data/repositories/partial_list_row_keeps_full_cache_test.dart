import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mediavore/core/cache/cached_media.dart';
import 'package:mediavore/core/cache/media_cache.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/domain/entities/seen_item.dart';
import 'package:mediavore/core/network/tmdb_dio.dart';
import 'package:mediavore/features/media_details/data/datasources/media_list_local_data_source.dart';
import 'package:mediavore/features/media_details/data/models/liked_item.dart';
import 'package:mediavore/features/media_details/data/models/media_list_item.dart';
import 'package:mediavore/features/media_details/data/models/notified_item_model.dart';
import 'package:mediavore/features/media_details/data/models/quick_add_item_model.dart';
import 'package:mediavore/features/media_details/data/models/quick_add_opt_out_model.dart';
import 'package:mediavore/features/media_details/data/models/seen_item_model.dart';
import 'package:mediavore/features/media_details/data/models/swipe_decision_model.dart';
import 'package:mediavore/features/media_details/data/models/user_list.dart';
import 'package:mediavore/features/search/data/datasources/media_remote_data_source.dart';
import 'package:mediavore/features/search/data/repositories/media_repository_impl.dart';

import '../../../../helpers/fake_tmdb.dart';
import '../../../../helpers/mocks.dart';

/// Regression test for #613: a partial TMDB list row (e.g. from /similar)
/// cached in between must not erase the series details (seasons, episode
/// counts, status) that Quick Add and "En cours" read through the cache.
void main() {
  late Isar isar;
  late String tempPath;

  setUpAll(() async {
    await Isar.initializeIsarCore(download: true);
    tempPath = '${Directory.current.path}/test/tmp_cache_partial_row';
    if (!Directory(tempPath).existsSync()) {
      Directory(tempPath).createSync(recursive: true);
    }
  });

  setUp(() async {
    isar = await Isar.open(
      [
        UserListSchema,
        MediaListItemSchema,
        SeenItemModelSchema,
        LikedItemSchema,
        NotifiedItemModelSchema,
        QuickAddItemModelSchema,
        QuickAddOptOutModelSchema,
        SwipeDecisionModelSchema,
        CachedMediaSchema,
        CachedActorProfileSchema,
        CachedSeasonSchema,
      ],
      directory: tempPath,
      name: 'test_cache_partial_row_${DateTime.now().microsecondsSinceEpoch}',
    );
  });

  tearDown(() async {
    await isar.close(deleteFromDisk: true);
  });

  MediaRepositoryImpl buildRepo(FakeTmdb tmdb) {
    final dio = createTmdbDio()..httpClientAdapter = tmdb;
    final remote = MediaRemoteDataSource(
      dio: dio,
      credentials: FakeTmdbCredentialStore('0123456789abcdef0123456789abcdef'),
      locale: FakeLocaleService(),
    );
    return MediaRepositoryImpl(
      remoteDataSource: remote,
      localDataSource: MediaListLocalDataSource(isar),
      cache: MediaCache(isar),
      autoInit: false,
    );
  }

  SeenItem seenEpisode1() => SeenItem(
    tmdbId: 7001,
    type: MediaType.tv,
    title: 'Show',
    seenDate: DateTime.now(),
    seasonNumber: 1,
    episodeNumber: 1,
  );

  /// A /similar row for 7001 exactly as TMDB serves it: country, votes and
  /// language are present, seasons (and status) are not.
  Map<String, dynamic> partialSimilarRow() => {
    'id': 7001,
    'name': 'Show',
    'overview': '',
    'first_air_date': '2020-01-01',
    'genre_ids': <int>[],
    'origin_country': ['US'],
    'vote_count': 123,
    'original_language': 'en',
    'vote_average': 8.5,
  };

  test(
    'similar row of a followed series must not lose its Quick Add and episode total',
    () async {
      final tmdb = FakeTmdb(
        shows: {7001: const FakeShow(seasons: 1, episodesPerSeason: 3)},
      );
      final repo = buildRepo(tmdb);

      // Full details are cached first (seasons, episode count, status).
      await repo.getMediaDetails(7001, type: MediaType.tv);

      // The series shows up in a similar list: a partial row is cached.
      tmdb.respond('tv/9/similar', {
        'page': 1,
        'total_pages': 1,
        'results': [partialSimilarRow()],
      });
      expect((await repo.getSimilarMedia(9, MediaType.tv)).single.id, 7001);

      await repo.markAsSeen(seenEpisode1());

      final quickAdd = await repo.getQuickAddItems();
      final inProgress = await repo.getInProgressItems();
      expect(
        '${quickAdd.map((e) => e.episodeNumber).toList()} '
            '${inProgress.map((e) => e.totalEpisodes).toList()}',
        '[2] [3]',
      );
      expect(tmdb.unhandled, isEmpty);
    },
  );

  test(
    'a title-only shell added to a list must not erase the cached series details',
    () async {
      final tmdb = FakeTmdb(
        shows: {7001: const FakeShow(seasons: 1, episodesPerSeason: 3)},
      );
      final repo = buildRepo(tmdb);

      await repo.getMediaDetails(7001, type: MediaType.tv);

      // addToList caches the object received from the screen — often a shell
      // holding only the id and the title.
      await repo.addToList(
        const MediaItem(
          id: 7001,
          title: 'Show',
          overview: '',
          releaseDate: '',
          mediaType: MediaType.tv,
        ),
        'watchlist',
      );
      // The shell's background details prefetch is not awaited by addToList.
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final cached = await repo.getCachedMediaItems([(7001, MediaType.tv)]);
      expect(cached.single, isNotNull);
      expect(cached.single!.seasons, isNotNull);
      expect(cached.single!.numberOfEpisodes, 3);

      await repo.markAsSeen(seenEpisode1());

      final quickAdd = await repo.getQuickAddItems();
      final inProgress = await repo.getInProgressItems();
      expect(
        '${quickAdd.map((e) => e.episodeNumber).toList()} '
            '${inProgress.map((e) => e.totalEpisodes).toList()}',
        '[2] [3]',
      );
      expect(tmdb.unhandled, isEmpty);
    },
  );
}

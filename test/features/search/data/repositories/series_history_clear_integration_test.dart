import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mediavore/core/cache/cached_media.dart';
import 'package:mediavore/core/cache/media_cache.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/features/media_details/data/datasources/media_list_local_data_source.dart';
import 'package:mediavore/features/media_details/data/models/liked_item.dart';
import 'package:mediavore/features/media_details/data/models/media_list_item.dart';
import 'package:mediavore/features/media_details/data/models/notified_item_model.dart';
import 'package:mediavore/features/media_details/data/models/quick_add_item_model.dart';
import 'package:mediavore/features/media_details/data/models/seen_item_model.dart';
import 'package:mediavore/features/media_details/data/models/user_list.dart';
import 'package:mediavore/features/search/data/datasources/media_remote_data_source.dart';
import 'package:mediavore/features/search/data/repositories/media_repository_impl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/mocks.dart';

void main() {
  late Isar isar;
  late MediaListLocalDataSource local;
  late MediaCache cache;
  late MediaRepositoryImpl repo;
  late String tempPath;

  setUpAll(() async {
    await Isar.initializeIsarCore(download: true);
    tempPath = '${Directory.current.path}/test/tmp_repo_series_history';
    if (!Directory(tempPath).existsSync()) {
      Directory(tempPath).createSync(recursive: true);
    }
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    isar = await Isar.open(
      [
        MediaListItemSchema,
        UserListSchema,
        SeenItemModelSchema,
        LikedItemSchema,
        NotifiedItemModelSchema,
        QuickAddItemModelSchema,
        CachedMediaSchema,
        CachedActorProfileSchema,
        CachedSeasonSchema,
      ],
      directory: tempPath,
      name: 'test_repo_series_history_db',
    );
    local = MediaListLocalDataSource(isar);
    cache = MediaCache(isar);
    final remote = MediaRemoteDataSource(
      dio: Dio(),
      credentials: FakeTmdbCredentialStore('mock_token'),
      locale: FakeLocaleService(),
    );
    repo = MediaRepositoryImpl(
      remoteDataSource: remote,
      localDataSource: local,
      cache: cache,
      prefs: await SharedPreferences.getInstance(),
      autoInit: false,
    );
  });

  tearDown(() async {
    await isar.close(deleteFromDisk: true);
  });

  test('clearing a series history removes its viewings, Quick Add queue, '
      'rewatch start and in-progress entry, keeping the movie with the same id '
      'and other series', () async {
    // Seen rows: the series (two episodes), a movie sharing its id and an
    // unrelated series must all be present before the clear.
    await local.markAsSeen(
      SeenItemModel(
        tmdbId: 7001,
        type: 'tv',
        title: 'Series',
        seenDate: DateTime.utc(2026, 12),
        seasonNumber: 1,
        episodeNumber: 1,
      ),
    );
    await local.markAsSeen(
      SeenItemModel(
        tmdbId: 7001,
        type: 'tv',
        title: 'Series',
        seenDate: DateTime.utc(2026, 12, 2),
        seasonNumber: 1,
        episodeNumber: 2,
      ),
    );
    await local.markAsSeen(
      SeenItemModel(
        tmdbId: 7001,
        type: 'movie',
        title: 'Movie',
        seenDate: DateTime.utc(2026, 12, 3),
      ),
    );
    await local.markAsSeen(
      SeenItemModel(
        tmdbId: 7002,
        type: 'tv',
        title: 'Other Series',
        seenDate: DateTime.utc(2026, 12, 4),
        seasonNumber: 1,
        episodeNumber: 1,
      ),
    );

    // Quick Add queue: the series' next episode, plus a movie with the same
    // id and another series that must survive the clear.
    await local.addQuickAddItem(
      QuickAddItemModel(
        tmdbId: 7001,
        type: 'tv',
        seasonNumber: 2,
        episodeNumber: 1,
        insertedAt: DateTime.utc(2026, 12, 5),
        title: 'Series',
      ),
    );
    await local.addQuickAddItem(
      QuickAddItemModel(
        tmdbId: 7001,
        type: 'movie',
        insertedAt: DateTime.utc(2026, 12, 6),
        title: 'Movie',
      ),
    );
    await local.addQuickAddItem(
      QuickAddItemModel(
        tmdbId: 7002,
        type: 'tv',
        seasonNumber: 1,
        episodeNumber: 2,
        insertedAt: DateTime.utc(2026, 12, 7),
        title: 'Other Series',
      ),
    );

    // A cached item keeps the background notification refresh offline.
    await cache.cacheItem(
      const MediaItem(
        id: 7001,
        title: 'Series',
        overview: '',
        releaseDate: '2020-01-01',
        mediaType: MediaType.tv,
      ),
    );

    final rewatchStart = DateTime.utc(2026, 11);
    await repo.setSeriesRewatchStart(7001, rewatchStart);
    expect(repo.getSeriesRewatchStart(7001), rewatchStart);

    final inProgressBefore = await repo.getInProgressItems();
    expect(
      inProgressBefore.map((e) => e.next.tmdbId),
      containsAll([7001, 7002]),
    );

    await repo.removeFromSeen(7001, MediaType.tv);

    // The series' viewings are gone, its Quick Add queue entry is gone and
    // there is no rewatch start anymore.
    final remainingSeen = await local.getAllSeenItems();
    expect(
      remainingSeen.map((e) => '${e.type}:${e.tmdbId}'),
      containsAll(['movie:7001', 'tv:7002']),
    );
    expect(
      remainingSeen.where((e) => e.tmdbId == 7001 && e.type == 'tv'),
      isEmpty,
    );
    final quickAdd = await local.getQuickAddItems();
    expect(
      quickAdd.map((e) => '${e.type}:${e.tmdbId}'),
      containsAll(['movie:7001', 'tv:7002']),
    );
    expect(quickAdd.where((e) => e.tmdbId == 7001 && e.type == 'tv'), isEmpty);
    expect(repo.getSeriesRewatchStart(7001), isNull);

    // The series no longer appears on the Home screen "In progress".
    final inProgress = await repo.getInProgressItems();
    expect(inProgress.map((e) => e.next.tmdbId), isNot(contains(7001)));
    expect(inProgress.map((e) => e.next.tmdbId), contains(7002));
  });
}

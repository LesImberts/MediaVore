import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_details.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/domain/entities/person_summary.dart';
import 'package:mediavore/core/domain/entities/seen_item.dart';
import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/features/media_details/data/models/notified_item_model.dart';
import 'package:mediavore/features/media_details/data/models/quick_add_item_model.dart';
import 'package:mediavore/features/media_details/data/models/seen_item_model.dart';
import 'package:mediavore/features/search/data/datasources/media_remote_data_source.dart';
import 'package:mediavore/features/search/data/repositories/media_repository_impl.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/mocks.dart';

void main() {
  late MediaRepositoryImpl repository;
  late MockMediaRemoteDataSource mockRemoteDataSource;
  late MockMediaListLocalDataSource mockLocalDataSource;
  late MockMediaCache mockCache;

  setUpAll(() {
    registerFallbackValue(MediaType.movie);
    registerFallbackValue(<MediaItem>[]);
    registerFallbackValue(<(int, MediaType)>[]);
    registerFallbackValue(
      SeenItemModel(
        tmdbId: 1,
        type: 'movie',
        title: 'T',
        seenDate: DateTime(2000),
      ),
    );
    registerFallbackValue(
      const MediaItem(id: 0, title: '', overview: '', releaseDate: ''),
    );
    registerFallbackValue(
      MediaDetails(
        item: const MediaItem(id: 0, title: '', overview: '', releaseDate: ''),
        cast: const [],
      ),
    );
    registerFallbackValue(Duration.zero);
    registerFallbackValue(ImportMode.append);
    registerFallbackValue(DateTime(2000));
    registerFallbackValue(
      QuickAddItemModel(tmdbId: 1, type: 'tv', insertedAt: DateTime(2000)),
    );
  });

  setUp(() async {
    mockRemoteDataSource = MockMediaRemoteDataSource();
    mockLocalDataSource = MockMediaListLocalDataSource();
    mockCache = MockMediaCache();

    // Mock cache and data source setup
    when(() => mockCache.init()).thenAnswer((_) async {});
    when(
      () => mockCache.cleanup(
        keepKeys: any(named: 'keepKeys'),
        olderThan: any(named: 'olderThan'),
      ),
    ).thenAnswer((_) async {});
    when(() => mockCache.cacheItem(any())).thenAnswer((_) async {});
    when(() => mockCache.cacheDetails(any())).thenAnswer((_) async {});
    when(
      () => mockCache.cacheActorProfile(any(), any()),
    ).thenAnswer((_) async {});
    when(() => mockCache.clearAll()).thenAnswer((_) async {});
    when(() => mockCache.getCacheSize()).thenAnswer((_) async => 1024);
    when(
      () => mockCache.cacheSeason(any(), any(), any()),
    ).thenAnswer((_) async {});
    when(() => mockCache.getItem(any(), any())).thenAnswer((_) async => null);
    when(() => mockCache.cacheItems(any())).thenAnswer((_) async {});
    when(() => mockCache.getItems(any())).thenAnswer(
      (inv) async => List<MediaItem?>.filled(
        (inv.positionalArguments.first as List).length,
        null,
      ),
    );
    when(
      () => mockCache.getDetails(any(), any()),
    ).thenAnswer((_) async => null);
    when(() => mockCache.getSeason(any(), any())).thenAnswer((_) async => null);
    when(
      () => mockCache.getSeasonUpdateDate(any(), any()),
    ).thenAnswer((_) async => null);

    when(
      () => mockLocalDataSource.getAllListNames(),
    ).thenAnswer((_) async => ['watchlist']);
    when(
      () => mockLocalDataSource.getListItems(any()),
    ).thenAnswer((_) async => []);
    when(
      () => mockLocalDataSource.getAllSeenItems(),
    ).thenAnswer((_) async => []);
    when(() => mockLocalDataSource.getLikedItems()).thenAnswer((_) async => []);
    when(
      () => mockLocalDataSource.getNotifiedItems(),
    ).thenAnswer((_) async => []);
    when(
      () => mockLocalDataSource.isNotified(any(), any()),
    ).thenAnswer((_) async => false);
    when(
      () => mockLocalDataSource.toggleNotification(
        tmdbId: any(named: 'tmdbId'),
        type: any(named: 'type'),
        title: any(named: 'title'),
        posterPath: any(named: 'posterPath'),
        releaseDate: any(named: 'releaseDate'),
        seasonNumber: any(named: 'seasonNumber'),
        episodeNumber: any(named: 'episodeNumber'),
        autoNotify: any(named: 'autoNotify'),
      ),
    ).thenAnswer((_) async => Future.value());

    repository = MediaRepositoryImpl(
      remoteDataSource: mockRemoteDataSource,
      localDataSource: mockLocalDataSource,
      cache: mockCache,
    );

    // Wait for the background initialization to complete
    await repository.getAllListNames();

    clearInteractions(mockRemoteDataSource);
    clearInteractions(mockLocalDataSource);
    clearInteractions(mockCache);
  });

  const tMediaItem = MediaItem(
    id: 1,
    title: 'Inception',
    posterPath: '/path.jpg',
    overview: 'Overview...',
    releaseDate: '2010-07-16',
  );

  group('searchMedia with Filters', () {
    const tQuery = 'Batman';
    final tMediaItems = [tMediaItem];

    test(
      'should return list of media items and pass filters to remote data source',
      () async {
        when(
          () => mockRemoteDataSource.searchMedia(
            tQuery,
            genreIds: [28],
            releaseYear: 2022,
            minRating: 7.0,
            type: MediaType.movie,
          ),
        ).thenAnswer((_) async => tMediaItems);

        final result = await repository.searchMedia(
          tQuery,
          genreIds: [28],
          releaseYear: 2022,
          minRating: 7.0,
          type: MediaType.movie,
        );

        expect(result, equals(tMediaItems));
        verify(
          () => mockRemoteDataSource.searchMedia(
            tQuery,
            genreIds: [28],
            releaseYear: 2022,
            minRating: 7.0,
            type: MediaType.movie,
          ),
        ).called(1);
      },
    );
  });

  group('discoverMedia', () {
    final tMediaItems = [tMediaItem];

    test('should return list of media items from discovery endpoint', () async {
      when(
        () => mockRemoteDataSource.discoverMedia(genreIds: [28]),
      ).thenAnswer((_) async => tMediaItems);

      final result = await repository.discoverMedia(genreIds: [28]);

      expect(result, equals(tMediaItems));
      verify(
        () => mockRemoteDataSource.discoverMedia(genreIds: [28]),
      ).called(1);
    });
  });

  group('getTrendingMedia', () {
    test('should return and cache the trends of the week', () async {
      when(
        () => mockRemoteDataSource.getTrendingMedia(page: 2),
      ).thenAnswer((_) async => [tMediaItem]);

      final result = await repository.getTrendingMedia(page: 2);

      expect(result, equals([tMediaItem]));
      verify(() => mockRemoteDataSource.getTrendingMedia(page: 2)).called(1);
      verify(() => mockCache.cacheItems(any())).called(1);
    });

    test('should propagate a network failure', () async {
      when(
        () => mockRemoteDataSource.getTrendingMedia(),
      ).thenThrow(const NetworkException('offline'));

      expect(
        () => repository.getTrendingMedia(),
        throwsA(isA<NetworkException>()),
      );
    });
  });

  group('searchMedia / discoverMedia error propagation', () {
    test('should rethrow ConfigurationException from searchMedia', () async {
      when(
        () => mockRemoteDataSource.searchMedia(any(), page: any(named: 'page')),
      ).thenThrow(const ConfigurationException('missing key'));

      await expectLater(
        repository.searchMedia('Batman'),
        throwsA(isA<ConfigurationException>()),
      );
    });

    test('should rethrow NetworkException from discoverMedia', () async {
      when(
        () => mockRemoteDataSource.discoverMedia(
          page: any(named: 'page'),
          type: any(named: 'type'),
        ),
      ).thenThrow(const NetworkException('offline'));

      await expectLater(
        repository.discoverMedia(),
        throwsA(isA<NetworkException>()),
      );
    });

    test('should rethrow ServerException (401) from discoverMedia', () async {
      when(
        () => mockRemoteDataSource.discoverMedia(
          page: any(named: 'page'),
          type: any(named: 'type'),
        ),
      ).thenThrow(const ServerException('unauthorized', 401));

      await expectLater(
        repository.discoverMedia(),
        throwsA(
          isA<ServerException>().having((e) => e.statusCode, 'code', 401),
        ),
      );
    });

    test('should still return results when caching fails', () async {
      when(
        () => mockRemoteDataSource.searchMedia(any(), page: any(named: 'page')),
      ).thenAnswer((_) async => [tMediaItem]);
      when(() => mockCache.cacheItem(any())).thenThrow(Exception('disk full'));

      final result = await repository.searchMedia('Inception');

      expect(result, equals([tMediaItem]));
    });
  });

  group('getMediaDetails Enrichment', () {
    const tId = 1;

    test(
      'should fetch the item and its parts in one request and cache them',
      () async {
        when(
          () => mockRemoteDataSource.getMediaDetailsBundle(
            tId,
            type: any(named: 'type'),
          ),
        ).thenAnswer(
          (_) async => const MediaDetailsBundle(
            item: tMediaItem,
            credits: {
              'cast': [
                {
                  'id': 1,
                  'name': 'Leonardo DiCaprio',
                  'character': 'Cobb',
                  'profile_path': '/leo.jpg',
                },
              ],
              'crew': [
                {'name': 'Christopher Nolan', 'job': 'Director'},
              ],
            },
            similar: [],
            recommendations: [],
            watchProviders: {'FR': <String, dynamic>{}},
            videos: [],
          ),
        );

        final result = await repository.getMediaDetails(tId);

        expect(result.item, equals(tMediaItem));
        expect(result.cast.single.name, 'Leonardo DiCaprio');
        expect(result.director?.name, 'Christopher Nolan');
        expect(result.watchProviders, contains('FR'));
        verify(
          () => mockRemoteDataSource.getMediaDetailsBundle(
            tId,
            type: any(named: 'type'),
          ),
        ).called(1);
        verifyNever(
          () => mockRemoteDataSource.getMediaItem(
            any(),
            type: any(named: 'type'),
          ),
        );
        verify(() => mockCache.cacheDetails(any())).called(1);
      },
    );

    test('should rethrow the item error without caching anything', () async {
      when(
        () => mockRemoteDataSource.getMediaDetailsBundle(
          tId,
          type: any(named: 'type'),
        ),
      ).thenAnswer((_) async => throw Exception('item failure'));

      await expectLater(repository.getMediaDetails(tId), throwsException);
      verifyNever(() => mockCache.cacheDetails(any()));
    });

    test(
      'should share one in-flight request between concurrent callers',
      () async {
        final bundle = Completer<MediaDetailsBundle>();
        when(
          () => mockRemoteDataSource.getMediaDetailsBundle(
            tId,
            type: any(named: 'type'),
          ),
        ).thenAnswer((_) => bundle.future);

        final first = repository.getMediaDetails(tId);
        final second = repository.getMediaDetails(tId);
        // Let both callers pass initialization and the cache check.
        await Future<void>.delayed(Duration.zero);
        bundle.complete(bundleOf(tMediaItem));

        final results = await Future.wait([first, second]);

        expect(identical(results[0], results[1]), isTrue);
        verify(
          () => mockRemoteDataSource.getMediaDetailsBundle(
            tId,
            type: any(named: 'type'),
          ),
        ).called(1);
      },
    );

    test(
      'should issue a new request once the previous one has completed',
      () async {
        when(
          () => mockRemoteDataSource.getMediaDetailsBundle(
            tId,
            type: any(named: 'type'),
          ),
        ).thenAnswer((_) async => bundleOf(tMediaItem));

        await repository.getMediaDetails(tId);
        await repository.getMediaDetails(tId);

        verify(
          () => mockRemoteDataSource.getMediaDetailsBundle(
            tId,
            type: any(named: 'type'),
          ),
        ).called(2);
      },
    );
  });

  group('markAsSeen', () {
    final tSeenItem = SeenItem(
      tmdbId: 1,
      type: MediaType.movie,
      title: 'Inception',
      seenDate: DateTime.now(),
    );

    test(
      'should mark as seen and remove from watchlist if it is a movie',
      () async {
        when(
          () => mockLocalDataSource.markAsSeen(any()),
        ).thenAnswer((_) async => Future.value());
        when(
          () => mockLocalDataSource.removeFromList(any(), any(), any()),
        ).thenAnswer((_) async => Future.value());
        when(
          () => mockCache.getItem(any(), any()),
        ).thenAnswer((_) async => tMediaItem);

        await repository.markAsSeen(tSeenItem);

        verify(() => mockLocalDataSource.markAsSeen(any())).called(1);
        verify(
          () => mockLocalDataSource.removeFromList(
            tSeenItem.tmdbId,
            'movie',
            'watchlist',
          ),
        ).called(1);
      },
    );

    test(
      'should NOT remove from watchlist if it is a TV show (episode seen)',
      () async {
        final tSeenTVItem = SeenItem(
          tmdbId: 1,
          type: MediaType.tv,
          title: 'Breaking Bad',
          seenDate: DateTime.now(),
          seasonNumber: 1,
          episodeNumber: 1,
        );
        when(
          () => mockLocalDataSource.markAsSeen(any()),
        ).thenAnswer((_) async => Future.value());
        when(
          () => mockCache.getItem(any(), any()),
        ).thenAnswer((_) async => null);
        when(
          () => mockRemoteDataSource.getMediaItem(any(), type: MediaType.tv),
        ).thenAnswer((_) async => tMediaItem.copyWith(mediaType: MediaType.tv));

        await repository.markAsSeen(tSeenTVItem);

        verify(() => mockLocalDataSource.markAsSeen(any())).called(1);
        verifyNever(
          () => mockLocalDataSource.removeFromList(any(), any(), 'watchlist'),
        );
      },
    );
  });

  group('Additional Enrichment Methods', () {
    test('getSimilarMedia should call remote and cache items', () async {
      when(
        () => mockRemoteDataSource.getSimilarMedia(1, MediaType.movie),
      ).thenAnswer((_) async => [tMediaItem]);

      final result = await repository.getSimilarMedia(1, MediaType.movie);

      expect(result, contains(tMediaItem));
      verify(() => mockCache.cacheItems([tMediaItem])).called(1);
    });

    test('getWatchProviders should return map from remote', () async {
      final tProviders = {
        'US': {'flatrate': <dynamic>[]},
      };
      when(
        () => mockRemoteDataSource.getWatchProviders(1, MediaType.movie),
      ).thenAnswer((_) async => tProviders);

      final result = await repository.getWatchProviders(1, MediaType.movie);

      expect(result, equals(tProviders));
    });

    test('getVideos should return list from remote', () async {
      final tVideos = [
        {'key': 'xyz'},
      ];
      when(
        () => mockRemoteDataSource.getVideos(1, MediaType.movie),
      ).thenAnswer((_) async => tVideos);

      final result = await repository.getVideos(1, MediaType.movie);

      expect(result, equals(tVideos));
    });
  });

  group('refreshNotificationForSeries (latest streak)', () {
    MediaItem tvItem({String? status, required List<TVSeason> seasons}) {
      return MediaItem(
        id: 1,
        title: 'Show',
        overview: '',
        releaseDate: '2020-01-01',
        mediaType: MediaType.tv,
        status: status,
        seasons: seasons,
      );
    }

    Map<String, dynamic> season(List<Map<String, dynamic>> episodes) => {
      'episodes': episodes,
    };

    Map<String, dynamic> ep(int n, {String? airDate, int? runtime}) => {
      'episode_number': n,
      'air_date': airDate,
      'runtime': runtime,
    };

    SeenItemModel seen(int season, int episode, DateTime date) => SeenItemModel(
      tmdbId: 1,
      type: 'tv',
      title: 'Show',
      seenDate: date,
      seasonNumber: season,
      episodeNumber: episode,
    );

    void stubNotified({DateTime? lastRefreshedAt}) {
      when(() => mockLocalDataSource.getNotifiedItem(1, 'tv')).thenAnswer(
        (_) async => NotifiedItemModel(
          tmdbId: 1,
          type: 'tv',
          title: 'Show',
          releaseDate: DateTime(2024),
          seasonNumber: 4,
          episodeNumber: 5,
          lastRefreshedAt: lastRefreshedAt,
        ),
      );
      when(
        () => mockLocalDataSource.isNotified(1, 'tv'),
      ).thenAnswer((_) async => true);
      when(
        () => mockLocalDataSource.setNotificationEpisode(
          any(),
          any(),
          seasonNumber: any(named: 'seasonNumber'),
          episodeNumber: any(named: 'episodeNumber'),
          releaseDate: any(named: 'releaseDate'),
          runtime: any(named: 'runtime'),
        ),
      ).thenAnswer((_) async {});
      when(
        () => mockLocalDataSource.markNotificationAsReturning(any(), any()),
      ).thenAnswer((_) async {});
      when(
        () => mockLocalDataSource.markNotifiedRefreshed(any(), any(), any()),
      ).thenAnswer((_) async {});
      when(
        () => mockCache.getSeason(any(), any()),
      ).thenAnswer((_) async => null);
    }

    test('should point to the next episode after the latest streak', () async {
      stubNotified();
      when(
        () => mockRemoteDataSource.getMediaItem(1, type: MediaType.tv),
      ).thenAnswer(
        (_) async => tvItem(
          status: 'Returning Series',
          seasons: const [TVSeason(id: 4, seasonNumber: 4, episodeCount: 6)],
        ),
      );
      when(
        () => mockCache.getItem(1, MediaType.tv),
      ).thenAnswer((_) async => null);
      when(
        () => mockLocalDataSource.getSeenStatus(1, 'tv'),
      ).thenAnswer((_) async => [seen(4, 5, DateTime(2024, 5))]);
      when(() => mockRemoteDataSource.getSeasonDetails(1, 4)).thenAnswer(
        (_) async => season([
          ep(5, airDate: '2024-05-01'),
          ep(6, airDate: '2024-06-08', runtime: 42),
        ]),
      );

      await repository.refreshNotificationForSeries(
        1,
        MediaType.tv,
        force: true,
      );

      final captured = verify(
        () => mockLocalDataSource.setNotificationEpisode(
          1,
          'tv',
          seasonNumber: captureAny(named: 'seasonNumber'),
          episodeNumber: captureAny(named: 'episodeNumber'),
          releaseDate: captureAny(named: 'releaseDate'),
          runtime: captureAny(named: 'runtime'),
        ),
      ).captured;
      expect(captured[0], 4);
      expect(captured[1], 6);
      expect(captured[2], DateTime(2024, 6, 8));
      expect(captured[3], 42);
    });

    test('should not look at seasons before the latest streak', () async {
      stubNotified();
      when(
        () => mockRemoteDataSource.getMediaItem(1, type: MediaType.tv),
      ).thenAnswer(
        (_) async => tvItem(
          seasons: const [
            TVSeason(id: 1, seasonNumber: 1, episodeCount: 2),
            TVSeason(id: 4, seasonNumber: 4, episodeCount: 6),
          ],
        ),
      );
      when(
        () => mockCache.getItem(1, MediaType.tv),
      ).thenAnswer((_) async => null);
      when(
        () => mockLocalDataSource.getSeenStatus(1, 'tv'),
      ).thenAnswer((_) async => [seen(4, 5, DateTime(2024, 5))]);
      when(
        () => mockRemoteDataSource.getSeasonDetails(1, 4),
      ).thenAnswer((_) async => season([ep(6, airDate: '2024-06-08')]));

      await repository.refreshNotificationForSeries(
        1,
        MediaType.tv,
        force: true,
      );

      verifyNever(() => mockRemoteDataSource.getSeasonDetails(1, 1));
      verify(() => mockRemoteDataSource.getSeasonDetails(1, 4)).called(1);
    });

    test(
      'should anchor a series without watch history to its first aired unseen episode',
      () async {
        stubNotified();
        const media = MediaItem(
          id: 1,
          title: 'Show',
          overview: '',
          releaseDate: '2020-01-01',
          mediaType: MediaType.tv,
          status: 'Returning Series',
          seasons: [TVSeason(id: 2, seasonNumber: 2, episodeCount: 4)],
          lastSeasonNumber: 2,
          lastEpisodeNumber: 3,
          lastEpisodeAirDate: '2024-05-15',
          nextSeasonNumber: 2,
          nextEpisodeNumber: 4,
          nextEpisodeAirDate: '2999-01-01',
        );
        when(
          () => mockRemoteDataSource.getMediaItem(1, type: MediaType.tv),
        ).thenAnswer((_) async => media);
        when(
          () => mockCache.getItem(1, MediaType.tv),
        ).thenAnswer((_) async => media);
        when(
          () => mockLocalDataSource.getSeenStatus(1, 'tv'),
        ).thenAnswer((_) async => []);
        when(() => mockRemoteDataSource.getSeasonDetails(1, 2)).thenAnswer(
          (_) async => season([
            ep(1, airDate: '2024-05-01'),
            ep(2, airDate: '2024-05-08'),
            ep(3, airDate: '2024-05-15'),
            ep(4, airDate: '2999-01-01'),
          ]),
        );

        await repository.refreshNotificationForSeries(
          1,
          MediaType.tv,
          force: true,
        );

        final captured = verify(
          () => mockLocalDataSource.setNotificationEpisode(
            1,
            'tv',
            seasonNumber: captureAny(named: 'seasonNumber'),
            episodeNumber: captureAny(named: 'episodeNumber'),
            releaseDate: captureAny(named: 'releaseDate'),
            runtime: captureAny(named: 'runtime'),
          ),
        ).captured;
        expect(captured[0], 2);
        expect(captured[1], 1);
        expect(captured[2], DateTime(2024, 5));
      },
    );

    test(
      'should prefer an aired unseen episode over the next announcement',
      () async {
        stubNotified();
        when(
          () => mockRemoteDataSource.getMediaItem(1, type: MediaType.tv),
        ).thenAnswer(
          (_) async => tvItem(
            status: 'Returning Series',
            seasons: const [TVSeason(id: 4, seasonNumber: 4, episodeCount: 6)],
          ),
        );
        when(
          () => mockCache.getItem(1, MediaType.tv),
        ).thenAnswer((_) async => null);
        when(
          () => mockLocalDataSource.getSeenStatus(1, 'tv'),
        ).thenAnswer((_) async => [seen(4, 5, DateTime(2024, 5))]);
        when(() => mockRemoteDataSource.getSeasonDetails(1, 4)).thenAnswer(
          (_) async => season([
            ep(6, airDate: '2024-06-08'),
            ep(7, airDate: '2999-01-01'),
          ]),
        );

        await repository.refreshNotificationForSeries(
          1,
          MediaType.tv,
          force: true,
        );

        final captured = verify(
          () => mockLocalDataSource.setNotificationEpisode(
            1,
            'tv',
            seasonNumber: captureAny(named: 'seasonNumber'),
            episodeNumber: captureAny(named: 'episodeNumber'),
            releaseDate: captureAny(named: 'releaseDate'),
            runtime: captureAny(named: 'runtime'),
          ),
        ).captured;
        expect(captured[1], 6);
        expect(captured[2], DateTime(2024, 6, 8));
      },
    );

    test(
      'should keep the announced episode when everything aired is seen',
      () async {
        stubNotified();
        when(
          () => mockRemoteDataSource.getMediaItem(1, type: MediaType.tv),
        ).thenAnswer(
          (_) async => const MediaItem(
            id: 1,
            title: 'Show',
            overview: '',
            releaseDate: '2020-01-01',
            mediaType: MediaType.tv,
            status: 'Returning Series',
            seasons: [TVSeason(id: 4, seasonNumber: 4, episodeCount: 6)],
            nextSeasonNumber: 4,
            nextEpisodeNumber: 6,
            nextEpisodeAirDate: '2999-01-01',
          ),
        );
        when(
          () => mockCache.getItem(1, MediaType.tv),
        ).thenAnswer((_) async => null);
        when(
          () => mockLocalDataSource.getSeenStatus(1, 'tv'),
        ).thenAnswer((_) async => [seen(4, 5, DateTime(2024, 5))]);
        when(
          () => mockRemoteDataSource.getSeasonDetails(1, 4),
        ).thenAnswer((_) async => season([ep(5, airDate: '2024-05-01')]));

        await repository.refreshNotificationForSeries(
          1,
          MediaType.tv,
          force: true,
        );

        final captured = verify(
          () => mockLocalDataSource.setNotificationEpisode(
            1,
            'tv',
            seasonNumber: captureAny(named: 'seasonNumber'),
            episodeNumber: captureAny(named: 'episodeNumber'),
            releaseDate: captureAny(named: 'releaseDate'),
            runtime: captureAny(named: 'runtime'),
          ),
        ).captured;
        expect(captured[1], 6);
        expect(captured[2], DateTime(2999));
      },
    );

    test(
      'should rescan from the network when the cached season hides aired episodes',
      () async {
        stubNotified();
        when(
          () => mockRemoteDataSource.getMediaItem(1, type: MediaType.tv),
        ).thenAnswer(
          (_) async => const MediaItem(
            id: 1,
            title: 'Show',
            overview: '',
            releaseDate: '2020-01-01',
            mediaType: MediaType.tv,
            status: 'Returning Series',
            seasons: [TVSeason(id: 4, seasonNumber: 4, episodeCount: 6)],
            lastSeasonNumber: 4,
            lastEpisodeNumber: 6,
            lastEpisodeAirDate: '2024-05-01',
            nextSeasonNumber: 4,
            nextEpisodeNumber: 7,
            nextEpisodeAirDate: '2999-01-01',
          ),
        );
        when(
          () => mockCache.getItem(1, MediaType.tv),
        ).thenAnswer((_) async => null);
        when(
          () => mockLocalDataSource.getSeenStatus(1, 'tv'),
        ).thenAnswer((_) async => [seen(4, 5, DateTime(2024, 4))]);
        final staleSeason = season([ep(5, airDate: '2024-04-01')]);
        // The cache still holds the payload from before episode 6 aired.
        when(
          () => mockCache.getSeason(1, 4),
        ).thenAnswer((_) async => staleSeason);
        when(() => mockRemoteDataSource.getSeasonDetails(1, 4)).thenAnswer(
          (_) async => season([
            ep(5, airDate: '2024-04-01'),
            ep(6, airDate: '2024-05-01'),
            ep(7, airDate: '2999-01-01'),
          ]),
        );

        await repository.refreshNotificationForSeries(1, MediaType.tv);

        final captured = verify(
          () => mockLocalDataSource.setNotificationEpisode(
            1,
            'tv',
            seasonNumber: captureAny(named: 'seasonNumber'),
            episodeNumber: captureAny(named: 'episodeNumber'),
            releaseDate: captureAny(named: 'releaseDate'),
            runtime: captureAny(named: 'runtime'),
          ),
        ).captured;
        expect(captured[1], 6);
        expect(captured[2], DateTime(2024, 5));
      },
    );

    test(
      'should keep a pending undated episode as date TBA when nothing aired is unseen',
      () async {
        stubNotified();
        when(
          () => mockRemoteDataSource.getMediaItem(1, type: MediaType.tv),
        ).thenAnswer(
          (_) async => const MediaItem(
            id: 1,
            title: 'Show',
            overview: '',
            releaseDate: '2020-01-01',
            mediaType: MediaType.tv,
            status: 'Returning Series',
            seasons: [TVSeason(id: 4, seasonNumber: 4, episodeCount: 7)],
            lastSeasonNumber: 4,
            lastEpisodeNumber: 6,
            lastEpisodeAirDate: '2024-05-01',
          ),
        );
        when(
          () => mockCache.getItem(1, MediaType.tv),
        ).thenAnswer((_) async => null);
        when(
          () => mockLocalDataSource.getSeenStatus(1, 'tv'),
        ).thenAnswer((_) async => [seen(4, 6, DateTime(2024, 5))]);
        when(() => mockRemoteDataSource.getSeasonDetails(1, 4)).thenAnswer(
          (_) async => season([ep(6, airDate: '2024-05-01'), ep(7)]),
        );

        await repository.refreshNotificationForSeries(
          1,
          MediaType.tv,
          force: true,
        );

        verify(
          () => mockLocalDataSource.setNotificationEpisode(
            1,
            'tv',
            seasonNumber: 4,
            episodeNumber: 7,
            releaseDate: null,
          ),
        ).called(1);
      },
    );

    test(
      'should refresh a future-dated entry when the cached show has aired unseen episodes',
      () async {
        stubNotified(
          lastRefreshedAt: DateTime.now().subtract(const Duration(days: 2)),
        );
        // The stored entry points at the announcement, hiding the aired backlog.
        when(() => mockLocalDataSource.getNotifiedItem(1, 'tv')).thenAnswer(
          (_) async => NotifiedItemModel(
            tmdbId: 1,
            type: 'tv',
            title: 'Show',
            releaseDate: DateTime(2999),
            seasonNumber: 4,
            episodeNumber: 7,
            lastRefreshedAt: DateTime.now().subtract(const Duration(days: 2)),
          ),
        );
        const media = MediaItem(
          id: 1,
          title: 'Show',
          overview: '',
          releaseDate: '2020-01-01',
          mediaType: MediaType.tv,
          status: 'Returning Series',
          seasons: [TVSeason(id: 4, seasonNumber: 4, episodeCount: 7)],
          lastSeasonNumber: 4,
          lastEpisodeNumber: 6,
          lastEpisodeAirDate: '2024-05-01',
          nextSeasonNumber: 4,
          nextEpisodeNumber: 7,
          nextEpisodeAirDate: '2999-01-01',
        );
        when(() => mockLocalDataSource.getNotifiedItems()).thenAnswer(
          (_) async => [
            NotifiedItemModel(
              tmdbId: 1,
              type: 'tv',
              title: 'Show',
              releaseDate: DateTime(2999),
              seasonNumber: 4,
              episodeNumber: 7,
              lastRefreshedAt: DateTime.now().subtract(const Duration(days: 2)),
            ),
          ],
        );
        when(
          () => mockRemoteDataSource.getMediaItem(1, type: MediaType.tv),
        ).thenAnswer((_) async => media);
        when(
          () => mockCache.getItem(1, MediaType.tv),
        ).thenAnswer((_) async => media);
        when(
          () => mockLocalDataSource.getSeenStatus(1, 'tv'),
        ).thenAnswer((_) async => [seen(4, 5, DateTime(2024, 4))]);
        when(() => mockRemoteDataSource.getSeasonDetails(1, 4)).thenAnswer(
          (_) async => season([
            ep(5, airDate: '2024-04-01'),
            ep(6, airDate: '2024-05-01'),
            ep(7, airDate: '2999-01-01'),
          ]),
        );

        await repository.refreshNotifiedItems();

        final captured = verify(
          () => mockLocalDataSource.setNotificationEpisode(
            1,
            'tv',
            seasonNumber: captureAny(named: 'seasonNumber'),
            episodeNumber: captureAny(named: 'episodeNumber'),
            releaseDate: captureAny(named: 'releaseDate'),
            runtime: captureAny(named: 'runtime'),
          ),
        ).captured;
        expect(captured[1], 6);
        expect(captured[2], DateTime(2024, 5));
      },
    );

    test(
      'should skip a future-dated entry when every aired episode is seen',
      () async {
        stubNotified(
          lastRefreshedAt: DateTime.now().subtract(const Duration(days: 2)),
        );
        when(() => mockLocalDataSource.getNotifiedItem(1, 'tv')).thenAnswer(
          (_) async => NotifiedItemModel(
            tmdbId: 1,
            type: 'tv',
            title: 'Show',
            releaseDate: DateTime(2999),
            seasonNumber: 4,
            episodeNumber: 7,
            lastRefreshedAt: DateTime.now().subtract(const Duration(days: 2)),
          ),
        );
        when(() => mockLocalDataSource.getNotifiedItems()).thenAnswer(
          (_) async => [
            NotifiedItemModel(
              tmdbId: 1,
              type: 'tv',
              title: 'Show',
              releaseDate: DateTime(2999),
              seasonNumber: 4,
              episodeNumber: 7,
              lastRefreshedAt: DateTime.now().subtract(const Duration(days: 2)),
            ),
          ],
        );
        when(() => mockCache.getItem(1, MediaType.tv)).thenAnswer(
          (_) async => const MediaItem(
            id: 1,
            title: 'Show',
            overview: '',
            releaseDate: '2020-01-01',
            mediaType: MediaType.tv,
            status: 'Returning Series',
            seasons: [TVSeason(id: 4, seasonNumber: 4, episodeCount: 7)],
            lastSeasonNumber: 4,
            lastEpisodeNumber: 6,
            lastEpisodeAirDate: '2024-05-01',
          ),
        );
        when(
          () => mockLocalDataSource.getSeenStatus(1, 'tv'),
        ).thenAnswer((_) async => [seen(4, 6, DateTime(2024, 5))]);

        await repository.refreshNotifiedItems();

        verifyNever(
          () => mockRemoteDataSource.getMediaItem(
            any(),
            type: any(named: 'type'),
          ),
        );
      },
    );

    test('should remove a finished, fully watched series', () async {
      stubNotified();
      when(
        () => mockRemoteDataSource.getMediaItem(1, type: MediaType.tv),
      ).thenAnswer(
        (_) async => tvItem(
          status: 'Ended',
          seasons: const [TVSeason(id: 1, seasonNumber: 1, episodeCount: 2)],
        ),
      );
      when(
        () => mockCache.getItem(1, MediaType.tv),
      ).thenAnswer((_) async => null);
      when(() => mockLocalDataSource.getSeenStatus(1, 'tv')).thenAnswer(
        (_) async => [
          seen(1, 1, DateTime(2024)),
          seen(1, 2, DateTime(2024, 1, 8)),
        ],
      );
      when(() => mockRemoteDataSource.getSeasonDetails(1, 1)).thenAnswer(
        (_) async => season([
          ep(1, airDate: '2024-01-01'),
          ep(2, airDate: '2024-01-08'),
        ]),
      );

      await repository.refreshNotificationForSeries(
        1,
        MediaType.tv,
        force: true,
      );

      verify(
        () => mockLocalDataSource.toggleNotification(
          tmdbId: 1,
          type: 'tv',
          title: 'Show',
        ),
      ).called(1);
    });

    test(
      'should downgrade a caught-up returning series to Returning',
      () async {
        stubNotified();
        when(
          () => mockRemoteDataSource.getMediaItem(1, type: MediaType.tv),
        ).thenAnswer(
          (_) async => tvItem(
            status: 'Returning Series',
            seasons: const [TVSeason(id: 1, seasonNumber: 1, episodeCount: 2)],
          ),
        );
        when(
          () => mockCache.getItem(1, MediaType.tv),
        ).thenAnswer((_) async => null);
        when(
          () => mockLocalDataSource.getSeenStatus(1, 'tv'),
        ).thenAnswer((_) async => [seen(1, 2, DateTime(2024, 1, 8))]);
        when(() => mockRemoteDataSource.getSeasonDetails(1, 1)).thenAnswer(
          (_) async => season([
            ep(1, airDate: '2024-01-01'),
            ep(2, airDate: '2024-01-08'),
          ]),
        );

        await repository.refreshNotificationForSeries(
          1,
          MediaType.tv,
          force: true,
        );

        verify(
          () => mockLocalDataSource.markNotificationAsReturning(1, 'tv'),
        ).called(1);
      },
    );

    test('should store an undated next episode as date TBA', () async {
      stubNotified();
      when(
        () => mockRemoteDataSource.getMediaItem(1, type: MediaType.tv),
      ).thenAnswer(
        (_) async => tvItem(
          seasons: const [TVSeason(id: 4, seasonNumber: 4, episodeCount: 6)],
        ),
      );
      when(
        () => mockCache.getItem(1, MediaType.tv),
      ).thenAnswer((_) async => null);
      when(
        () => mockLocalDataSource.getSeenStatus(1, 'tv'),
      ).thenAnswer((_) async => [seen(4, 5, DateTime(2024, 5))]);
      when(
        () => mockRemoteDataSource.getSeasonDetails(1, 4),
      ).thenAnswer((_) async => season([ep(6)]));

      await repository.refreshNotificationForSeries(
        1,
        MediaType.tv,
        force: true,
      );

      verify(
        () => mockLocalDataSource.setNotificationEpisode(
          1,
          'tv',
          seasonNumber: 4,
          episodeNumber: 6,
          releaseDate: null,
        ),
      ).called(1);
    });

    test('should skip a series refreshed within the last day', () async {
      stubNotified(lastRefreshedAt: DateTime.now());

      await repository.refreshNotificationForSeries(1, MediaType.tv);

      verifyNever(
        () =>
            mockRemoteDataSource.getMediaItem(any(), type: any(named: 'type')),
      );
      verifyNever(
        () => mockLocalDataSource.markNotifiedRefreshed(any(), any(), any()),
      );
    });

    test('should refresh when forced even if refreshed recently', () async {
      stubNotified(lastRefreshedAt: DateTime.now());
      when(
        () => mockRemoteDataSource.getMediaItem(1, type: MediaType.tv),
      ).thenAnswer(
        (_) async => tvItem(
          status: 'Ended',
          seasons: const [TVSeason(id: 1, seasonNumber: 1, episodeCount: 1)],
        ),
      );
      when(
        () => mockCache.getItem(1, MediaType.tv),
      ).thenAnswer((_) async => null);
      when(
        () => mockLocalDataSource.getSeenStatus(1, 'tv'),
      ).thenAnswer((_) async => []);

      await repository.refreshNotificationForSeries(
        1,
        MediaType.tv,
        force: true,
      );

      verify(
        () => mockRemoteDataSource.getMediaItem(1, type: MediaType.tv),
      ).called(1);
      verify(
        () => mockLocalDataSource.markNotifiedRefreshed(1, 'tv', any()),
      ).called(1);
    });

    test(
      'should discover a new episode without force despite a stale season cache',
      () async {
        stubNotified();
        final media = tvItem(
          status: 'Returning Series',
          seasons: const [TVSeason(id: 4, seasonNumber: 4, episodeCount: 5)],
        );
        when(
          () => mockRemoteDataSource.getMediaItem(1, type: MediaType.tv),
        ).thenAnswer((_) async => media);
        when(
          () => mockCache.getItem(1, MediaType.tv),
        ).thenAnswer((_) async => media);
        when(
          () => mockLocalDataSource.getSeenStatus(1, 'tv'),
        ).thenAnswer((_) async => [seen(4, 5, DateTime(2024, 5))]);
        // The cache only knows episode 5; episode 6 was published since.
        when(
          () => mockCache.getSeason(1, 4),
        ).thenAnswer((_) async => season([ep(5, airDate: '2024-05-01')]));
        when(() => mockRemoteDataSource.getSeasonDetails(1, 4)).thenAnswer(
          (_) async => season([
            ep(5, airDate: '2024-05-01'),
            ep(6, airDate: '2024-06-08', runtime: 42),
          ]),
        );

        await repository.refreshNotificationForSeries(1, MediaType.tv);

        final captured = verify(
          () => mockLocalDataSource.setNotificationEpisode(
            1,
            'tv',
            seasonNumber: captureAny(named: 'seasonNumber'),
            episodeNumber: captureAny(named: 'episodeNumber'),
            releaseDate: any(named: 'releaseDate'),
            runtime: any(named: 'runtime'),
          ),
        ).captured;
        expect(captured, [4, 6]);
      },
    );

    test('should repopulate Quick Add for newly aired episodes', () async {
      stubNotified();
      final media = tvItem(
        status: 'Returning Series',
        seasons: const [TVSeason(id: 1, seasonNumber: 1, episodeCount: 2)],
      );
      when(
        () => mockRemoteDataSource.getMediaItem(1, type: MediaType.tv),
      ).thenAnswer((_) async => media);
      // Simulate the item cached by the preceding refresh step.
      when(
        () => mockCache.getItem(1, MediaType.tv),
      ).thenAnswer((_) async => media);

      final seenItems = [seen(1, 1, DateTime(2024))];
      when(
        () => mockLocalDataSource.getSeenStatus(1, 'tv'),
      ).thenAnswer((_) async => seenItems);
      when(
        () => mockLocalDataSource.getAllSeenItems(),
      ).thenAnswer((_) async => seenItems);
      when(
        () => mockLocalDataSource.getQuickAddItems(),
      ).thenAnswer((_) async => <QuickAddItemModel>[]);
      when(
        () => mockLocalDataSource.isOptedOut(
          any(),
          seasonNumber: any(named: 'seasonNumber'),
          episodeNumber: any(named: 'episodeNumber'),
        ),
      ).thenAnswer((_) async => false);
      when(() => mockRemoteDataSource.getSeasonDetails(1, 1)).thenAnswer(
        (_) async => season([
          ep(1, airDate: '2024-01-01'),
          ep(2, airDate: '2024-01-08', runtime: 43),
        ]),
      );
      when(
        () => mockLocalDataSource.addQuickAddItem(any()),
      ).thenAnswer((_) async {});

      await repository.refreshNotificationForSeries(
        1,
        MediaType.tv,
        force: true,
      );

      final captured = verify(
        () => mockLocalDataSource.addQuickAddItem(captureAny()),
      ).captured;
      expect(captured, hasLength(1));
      final quick = captured.first as QuickAddItemModel;
      expect(quick.seasonNumber, 1);
      expect(quick.episodeNumber, 2);
      expect(quick.airDate, DateTime(2024, 1, 8));
      expect(quick.runtime, 43);
    });

    test(
      'should downgrade to Returning when an announced next season has no episodes',
      () async {
        stubNotified();
        when(
          () => mockRemoteDataSource.getMediaItem(1, type: MediaType.tv),
        ).thenAnswer(
          (_) async => tvItem(
            status: 'Returning Series',
            seasons: const [
              TVSeason(id: 1, seasonNumber: 1, episodeCount: 1),
              // Announced but unscheduled: TMDB reports no episodes.
              TVSeason(id: 2, seasonNumber: 2, episodeCount: 0),
            ],
          ),
        );
        when(
          () => mockCache.getItem(1, MediaType.tv),
        ).thenAnswer((_) async => null);
        when(
          () => mockLocalDataSource.getSeenStatus(1, 'tv'),
        ).thenAnswer((_) async => [seen(1, 1, DateTime(2024))]);
        when(
          () => mockRemoteDataSource.getSeasonDetails(1, 1),
        ).thenAnswer((_) async => season([ep(1, airDate: '2024-01-01')]));
        when(
          () => mockRemoteDataSource.getSeasonDetails(1, 2),
        ).thenThrow(Exception('season not found'));

        await repository.refreshNotificationForSeries(
          1,
          MediaType.tv,
          force: true,
        );

        verify(
          () => mockLocalDataSource.markNotificationAsReturning(1, 'tv'),
        ).called(1);
      },
    );

    test(
      'should downgrade a partial scan when the record points at a seen episode',
      () async {
        stubNotified();
        // The stored record still points at the episode the user just watched.
        when(() => mockLocalDataSource.getNotifiedItem(1, 'tv')).thenAnswer(
          (_) async => NotifiedItemModel(
            tmdbId: 1,
            type: 'tv',
            title: 'Show',
            releaseDate: DateTime(2024),
            seasonNumber: 1,
            episodeNumber: 1,
          ),
        );
        when(
          () => mockRemoteDataSource.getMediaItem(1, type: MediaType.tv),
        ).thenAnswer(
          (_) async => tvItem(
            status: 'Returning Series',
            seasons: const [TVSeason(id: 1, seasonNumber: 1, episodeCount: 2)],
          ),
        );
        when(
          () => mockCache.getItem(1, MediaType.tv),
        ).thenAnswer((_) async => null);
        when(
          () => mockLocalDataSource.getSeenStatus(1, 'tv'),
        ).thenAnswer((_) async => [seen(1, 1, DateTime(2024))]);
        when(
          () => mockRemoteDataSource.getSeasonDetails(1, 1),
        ).thenThrow(Exception('network'));

        await repository.refreshNotificationForSeries(
          1,
          MediaType.tv,
          force: true,
        );

        verify(
          () => mockLocalDataSource.markNotificationAsReturning(1, 'tv'),
        ).called(1);
      },
    );

    test(
      'should leave the record untouched when a partial scan points at an unseen episode',
      () async {
        stubNotified();
        when(() => mockLocalDataSource.getNotifiedItem(1, 'tv')).thenAnswer(
          (_) async => NotifiedItemModel(
            tmdbId: 1,
            type: 'tv',
            title: 'Show',
            releaseDate: DateTime(2024),
            seasonNumber: 1,
            episodeNumber: 2, // not seen
          ),
        );
        when(
          () => mockRemoteDataSource.getMediaItem(1, type: MediaType.tv),
        ).thenAnswer(
          (_) async => tvItem(
            status: 'Returning Series',
            seasons: const [TVSeason(id: 1, seasonNumber: 1, episodeCount: 2)],
          ),
        );
        when(
          () => mockCache.getItem(1, MediaType.tv),
        ).thenAnswer((_) async => null);
        when(
          () => mockLocalDataSource.getSeenStatus(1, 'tv'),
        ).thenAnswer((_) async => [seen(1, 1, DateTime(2024))]);
        when(
          () => mockRemoteDataSource.getSeasonDetails(1, 1),
        ).thenThrow(Exception('network'));

        await repository.refreshNotificationForSeries(
          1,
          MediaType.tv,
          force: true,
        );

        verifyNever(
          () => mockLocalDataSource.markNotificationAsReturning(any(), any()),
        );
        verifyNever(
          () => mockLocalDataSource.setNotificationEpisode(
            any(),
            any(),
            seasonNumber: any(named: 'seasonNumber'),
            episodeNumber: any(named: 'episodeNumber'),
            releaseDate: any(named: 'releaseDate'),
            runtime: any(named: 'runtime'),
          ),
        );
      },
    );

    group('manual refresh offline (#471)', () {
      setUp(() {
        stubNotified();
        final film = NotifiedItemModel(
          tmdbId: 2,
          type: 'movie',
          title: 'Film',
          releaseDate: DateTime(2024),
        );
        when(() => mockLocalDataSource.getNotifiedItems()).thenAnswer(
          (_) async => [
            NotifiedItemModel(
              tmdbId: 1,
              type: 'tv',
              title: 'Show',
              releaseDate: DateTime(2024),
            ),
            film,
          ],
        );
        when(
          () => mockLocalDataSource.getNotifiedItem(2, 'movie'),
        ).thenAnswer((_) async => film);
      });

      void stubFailure(AppException error) => when(
        () => mockRemoteDataSource.getMediaItem(1, type: MediaType.tv),
      ).thenThrow(error);

      test(
        'should stop at a lost connection and rethrow it when forced',
        () async {
          stubFailure(const NetworkException('Network error'));

          await expectLater(
            repository.refreshNotifiedItems(force: true),
            throwsA(isA<NetworkException>()),
          );
          // Every title would fail the same way: the film is never tried.
          verifyNever(() => mockRemoteDataSource.getMediaItem(2));
        },
      );

      test(
        'should stop at a rejected key and rethrow it when forced',
        () async {
          stubFailure(const ServerException('Unauthorized', 401));

          await expectLater(
            repository.refreshNotifiedItems(force: true),
            throwsA(
              isA<ServerException>().having((e) => e.statusCode, 'status', 401),
            ),
          );
          verifyNever(() => mockRemoteDataSource.getMediaItem(2));
        },
      );

      test('should stop silently when not forced', () async {
        stubFailure(const NetworkException('Network error'));

        await expectLater(repository.refreshNotifiedItems(), completes);
        verifyNever(() => mockRemoteDataSource.getMediaItem(2));
      });

      test('should skip a title-specific failure and go on', () async {
        stubFailure(const ServerException('Internal error', 500));
        when(
          () => mockRemoteDataSource.getMediaItem(2),
        ).thenThrow(const ServerException('Internal error', 500));

        await expectLater(
          repository.refreshNotifiedItems(force: true),
          completes,
        );
        // Tried by the startup warm-up and by the manual refresh.
        verify(() => mockRemoteDataSource.getMediaItem(2)).called(2);
      });
    });
  });

  group('markAsSeen next Quick Add', () {
    const show = MediaItem(
      id: 1,
      title: 'Show',
      overview: '',
      releaseDate: '2020-01-01',
      mediaType: MediaType.tv,
      posterPath: '/show.jpg',
      seasons: [
        TVSeason(id: 1, seasonNumber: 1, episodeCount: 4),
        TVSeason(id: 2, seasonNumber: 2, episodeCount: 2),
      ],
    );
    final markedAt = DateTime(2024, 6, 1, 20);
    final future = DateTime.now().add(const Duration(days: 30));
    String day(DateTime d) => d.toIso8601String().substring(0, 10);

    Map<String, dynamic> ep(int n, {String? airDate, int? runtime}) => {
      'episode_number': n,
      'air_date': airDate,
      'runtime': runtime,
    };

    SeenItemModel seen(int season, int episode, DateTime date) => SeenItemModel(
      tmdbId: 1,
      type: 'tv',
      title: 'Show',
      seenDate: date,
      seasonNumber: season,
      episodeNumber: episode,
    );

    SeenItem marked(int season, int episode) => SeenItem(
      tmdbId: 1,
      type: MediaType.tv,
      title: 'Show',
      seenDate: markedAt,
      seasonNumber: season,
      episodeNumber: episode,
      runtime: 45,
      genres: const ['Drama'],
    );

    void stubShow({
      required List<SeenItemModel> seenItems,
      required Map<int, List<Map<String, dynamic>>> seasons,
      bool optedOut = false,
    }) {
      when(
        () => mockLocalDataSource.markAsSeen(any()),
      ).thenAnswer((_) async {});
      when(
        () => mockCache.getItem(1, MediaType.tv),
      ).thenAnswer((_) async => show);
      when(
        () => mockLocalDataSource.getSeenStatus(1, 'tv'),
      ).thenAnswer((_) async => seenItems);
      when(
        () => mockLocalDataSource.removeQuickAddItemByTmdbSeasonEpisode(
          any(),
          seasonNumber: any(named: 'seasonNumber'),
          episodeNumber: any(named: 'episodeNumber'),
        ),
      ).thenAnswer((_) async {});
      when(
        () => mockLocalDataSource.isOptedOut(
          any(),
          seasonNumber: any(named: 'seasonNumber'),
          episodeNumber: any(named: 'episodeNumber'),
        ),
      ).thenAnswer((_) async => optedOut);
      when(
        () => mockLocalDataSource.addQuickAddItem(any()),
      ).thenAnswer((_) async {});
      for (final entry in seasons.entries) {
        when(
          () => mockRemoteDataSource.getSeasonDetails(1, entry.key),
        ).thenAnswer((_) async => {'episodes': entry.value});
      }
    }

    test(
      'should queue the next episode of the streak, skipping ones seen after it',
      () async {
        stubShow(
          seenItems: [
            seen(1, 1, markedAt),
            // Seen after the mark: part of this streak, so skipped.
            seen(1, 2, markedAt.add(const Duration(hours: 1))),
            // Seen before the mark (older viewing): still proposed.
            seen(1, 3, DateTime(2024)),
          ],
          seasons: {
            1: [
              ep(1, airDate: '2024-01-01'),
              ep(2, airDate: '2024-01-08'),
              ep(3, airDate: '2024-01-15', runtime: 47),
              ep(4, airDate: '2024-01-22'),
            ],
          },
        );

        await repository.markAsSeen(marked(1, 1));

        final captured = verify(
          () => mockLocalDataSource.addQuickAddItem(captureAny()),
        ).captured;
        expect(captured, hasLength(1));
        final quick = captured.single as QuickAddItemModel;
        expect((quick.seasonNumber, quick.episodeNumber), (1, 3));
        expect(quick.airDate, DateTime(2024, 1, 15));
        expect(quick.runtime, 47);
        expect(quick.insertedAt, markedAt);
        expect(quick.title, 'Show');
        expect(quick.posterPath, '/show.jpg');
        verify(
          () => mockLocalDataSource.removeQuickAddItemByTmdbSeasonEpisode(
            1,
            seasonNumber: 1,
            episodeNumber: 1,
          ),
        ).called(1);
      },
    );

    test(
      'should skip episodes without air date or airing in the future',
      () async {
        stubShow(
          seenItems: [
            seen(1, 1, markedAt),
            seen(2, 2, markedAt.add(const Duration(days: 1))),
          ],
          seasons: {
            1: [
              ep(1, airDate: '2024-01-01'),
              ep(2),
              ep(3, airDate: day(future)),
            ],
            2: [ep(1, airDate: '2024-03-01'), ep(2, airDate: '2024-03-08')],
          },
        );

        await repository.markAsSeen(marked(1, 1));

        final quick =
            verify(
                  () => mockLocalDataSource.addQuickAddItem(captureAny()),
                ).captured.single
                as QuickAddItemModel;
        expect((quick.seasonNumber, quick.episodeNumber), (2, 1));
      },
    );

    test('should not queue an episode the user opted out of', () async {
      stubShow(
        seenItems: [seen(1, 1, markedAt)],
        seasons: {
          1: [ep(1, airDate: '2024-01-01'), ep(2, airDate: '2024-01-08')],
        },
        optedOut: true,
      );

      await repository.markAsSeen(marked(1, 1));

      verify(
        () => mockLocalDataSource.isOptedOut(
          1,
          seasonNumber: 1,
          episodeNumber: 2,
        ),
      ).called(1);
      verifyNever(() => mockLocalDataSource.addQuickAddItem(any()));
    });
  });

  group('reanchorSeries with early-release lead', () {
    const show = MediaItem(
      id: 1,
      title: 'Show',
      overview: '',
      releaseDate: '2020-01-01',
      mediaType: MediaType.tv,
      posterPath: '/show.jpg',
      seasons: [
        TVSeason(id: 1, seasonNumber: 1, episodeCount: 4),
        TVSeason(id: 2, seasonNumber: 2, episodeCount: 2),
      ],
    );
    final markedAt = DateTime(2024, 6, 1, 20);
    late MediaRepositoryImpl earlyRepo;

    String day(DateTime d) => d.toIso8601String().substring(0, 10);

    Map<String, dynamic> ep(int n, {String? airDate, int? runtime}) => {
      'episode_number': n,
      'air_date': airDate,
      'runtime': runtime,
    };

    SeenItemModel seen(int season, int episode) => SeenItemModel(
      tmdbId: 1,
      type: 'tv',
      title: 'Show',
      seenDate: markedAt,
      seasonNumber: season,
      episodeNumber: episode,
    );

    setUp(() async {
      // A repository with the real SharedPreferences-backed early-release
      // store, so setSeriesEarlyReleaseDays then reanchorSeries exercise the
      // full path through the store.
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      earlyRepo = MediaRepositoryImpl(
        remoteDataSource: mockRemoteDataSource,
        localDataSource: mockLocalDataSource,
        cache: mockCache,
        prefs: prefs,
      );
      await earlyRepo.getAllListNames();
      clearInteractions(mockRemoteDataSource);
      clearInteractions(mockLocalDataSource);
      clearInteractions(mockCache);
    });

    void stubReanchor({required String ep4AirDate}) {
      when(
        () => mockCache.getItem(1, MediaType.tv),
      ).thenAnswer((_) async => show);
      when(
        () => mockLocalDataSource.removeQuickAddItemByTmdbSeasonEpisode(
          any(),
          seasonNumber: any(named: 'seasonNumber'),
          episodeNumber: any(named: 'episodeNumber'),
        ),
      ).thenAnswer((_) async {});
      when(
        () => mockLocalDataSource.isOptedOut(
          any(),
          seasonNumber: any(named: 'seasonNumber'),
          episodeNumber: any(named: 'episodeNumber'),
        ),
      ).thenAnswer((_) async => false);
      when(
        () => mockLocalDataSource.addQuickAddItem(any()),
      ).thenAnswer((_) async {});
      when(() => mockRemoteDataSource.getSeasonDetails(1, 1)).thenAnswer(
        (_) async => {
          'episodes': [
            ep(1, airDate: '2024-05-20'),
            ep(2, airDate: '2024-05-27'),
            ep(3, airDate: '2024-06-03'),
            ep(4, airDate: ep4AirDate),
          ],
        },
      );
      when(
        () => mockRemoteDataSource.getSeasonDetails(1, 2),
      ).thenAnswer((_) async => {'episodes': const <Map<String, dynamic>>[]});
    }

    test(
      'should re-queue an episode airing within the lead for a caught-up series',
      () async {
        final future = DateTime.now().add(const Duration(days: 5));
        when(
          () => mockLocalDataSource.getSeenStatus(1, 'tv'),
        ).thenAnswer((_) async => [seen(1, 1), seen(1, 2), seen(1, 3)]);
        when(
          () => mockLocalDataSource.getQuickAddItems(),
        ).thenAnswer((_) async => []);
        stubReanchor(ep4AirDate: day(future));

        await earlyRepo.setSeriesEarlyReleaseDays(1, 7);
        await earlyRepo.reanchorSeries(1);

        final captured = verify(
          () => mockLocalDataSource.addQuickAddItem(captureAny()),
        ).captured;
        expect(captured, hasLength(1));
        final quick = captured.single as QuickAddItemModel;
        expect((quick.seasonNumber, quick.episodeNumber), (1, 4));
        expect(quick.airDate, DateTime.parse(day(future)));
        expect(quick.title, 'Show');
        expect(quick.posterPath, '/show.jpg');
      },
    );

    test(
      'should drop the queued episode when the lead is turned off',
      () async {
        final future = DateTime.now().add(const Duration(days: 5));
        when(
          () => mockLocalDataSource.getSeenStatus(1, 'tv'),
        ).thenAnswer((_) async => [seen(1, 1), seen(1, 2), seen(1, 3)]);
        when(() => mockLocalDataSource.getQuickAddItems()).thenAnswer(
          (_) async => [
            QuickAddItemModel(
              tmdbId: 1,
              type: 'tv',
              seasonNumber: 1,
              episodeNumber: 4,
              insertedAt: markedAt,
              airDate: DateTime.parse(day(future)),
            ),
          ],
        );
        stubReanchor(ep4AirDate: day(future));

        await earlyRepo.setSeriesEarlyReleaseDays(1, 0);
        await earlyRepo.reanchorSeries(1);

        verify(
          () => mockLocalDataSource.removeQuickAddItemByTmdbSeasonEpisode(
            1,
            seasonNumber: 1,
            episodeNumber: 4,
          ),
        ).called(1);
        verifyNever(() => mockLocalDataSource.addQuickAddItem(any()));
      },
    );

    test(
      'should keep a queued episode without an air date when the lead changes',
      () async {
        final future = DateTime.now().add(const Duration(days: 5));
        when(
          () => mockLocalDataSource.getSeenStatus(1, 'tv'),
        ).thenAnswer((_) async => [seen(1, 1), seen(1, 2), seen(1, 3)]);
        when(() => mockLocalDataSource.getQuickAddItems()).thenAnswer(
          (_) async => [
            // The "date TBA" fallback anchor: queueNextAfterSeen would not
            // re-add it after a removal, so the lead change must keep it.
            QuickAddItemModel(
              tmdbId: 1,
              type: 'tv',
              seasonNumber: 1,
              episodeNumber: 4,
              insertedAt: markedAt,
            ),
          ],
        );
        stubReanchor(ep4AirDate: day(future));

        await earlyRepo.setSeriesEarlyReleaseDays(1, 7);
        await earlyRepo.reanchorSeries(1);

        verifyNever(
          () => mockLocalDataSource.removeQuickAddItemByTmdbSeasonEpisode(
            1,
            seasonNumber: 1,
            episodeNumber: 4,
          ),
        );
      },
    );

    test('should not duplicate the queue when the re-scan finds the same aired '
        'anchor', () async {
      final future = DateTime.now().add(const Duration(days: 5));
      when(
        () => mockLocalDataSource.getSeenStatus(1, 'tv'),
      ).thenAnswer((_) async => [seen(1, 1), seen(1, 2), seen(1, 3)]);
      when(() => mockLocalDataSource.getQuickAddItems()).thenAnswer(
        (_) async => [
          QuickAddItemModel(
            tmdbId: 1,
            type: 'tv',
            seasonNumber: 1,
            episodeNumber: 4,
            insertedAt: markedAt,
            airDate: DateTime.parse(day(future)),
          ),
        ],
      );
      stubReanchor(ep4AirDate: day(future));

      await earlyRepo.setSeriesEarlyReleaseDays(1, 7);
      await earlyRepo.reanchorSeries(1);

      // The queued anchor is still available with the new lead, so it is
      // never removed.
      verifyNever(
        () => mockLocalDataSource.removeQuickAddItemByTmdbSeasonEpisode(
          1,
          seasonNumber: 1,
          episodeNumber: 4,
        ),
      );
      // The re-scan finds the very same episode; against the real Isar data
      // source, addQuickAddItem skips an existing tmdb/season/episode, so
      // the queue keeps a single row. At this level the honest assertion is
      // that the existing entry is untouched and the re-added episode is
      // the same one.
      final captured = verify(
        () => mockLocalDataSource.addQuickAddItem(captureAny()),
      ).captured;
      expect(captured, hasLength(1));
      final quick = captured.single as QuickAddItemModel;
      expect((quick.seasonNumber, quick.episodeNumber), (1, 4));
      expect(quick.airDate, DateTime.parse(day(future)));
    });
  });

  group('addAllToList', () {
    test(
      'should cache each item and delegate atomically to localDataSource',
      () async {
        final items = [
          const MediaItem(
            id: 10,
            title: 'Mad Max',
            overview: '',
            releaseDate: '1979-04-12',
          ),
          const MediaItem(
            id: 11,
            title: 'Mad Max 2',
            overview: '',
            releaseDate: '1981-12-24',
          ),
        ];

        when(() => mockCache.cacheItem(any())).thenAnswer((_) async {});
        when(
          () => mockLocalDataSource.addAllToList(
            items: any(named: 'items'),
            listName: any(named: 'listName'),
          ),
        ).thenAnswer((_) async {});
        when(
          () => mockRemoteDataSource.getMediaDetailsBundle(
            any(),
            type: any(named: 'type'),
          ),
        ).thenAnswer((invocation) async {
          final id = invocation.positionalArguments[0] as int;
          return MediaDetailsBundle(
            item: MediaItem(
              id: id,
              title: 'Film $id',
              overview: '',
              releaseDate: '1980',
            ),
            credits: const {'cast': <dynamic>[], 'crew': <dynamic>[]},
            similar: const [],
            recommendations: const [],
            watchProviders: const {},
            videos: const [],
          );
        });
        when(() => mockCache.cacheDetails(any())).thenAnswer((_) async {});

        await repository.addAllToList(items, 'watchlist');

        verify(() => mockCache.cacheItem(items[0])).called(1);
        verify(() => mockCache.cacheItem(items[1])).called(1);
        verify(
          () => mockLocalDataSource.addAllToList(
            items: items,
            listName: 'watchlist',
          ),
        ).called(1);
      },
    );

    test('should no-op when items is empty', () async {
      await repository.addAllToList(const [], 'watchlist');
      verifyNever(
        () => mockLocalDataSource.addAllToList(
          items: any(named: 'items'),
          listName: any(named: 'listName'),
        ),
      );
    });
  });

  group('searchPeople', () {
    test('delegates to remoteDataSource after initialization', () async {
      const tResults = [PersonSummary(id: 1, name: 'Denis Villeneuve')];
      when(
        () => mockRemoteDataSource.searchPeople('Villeneuve'),
      ).thenAnswer((_) async => tResults);

      final result = await repository.searchPeople('Villeneuve');
      expect(result, tResults);
      verify(() => mockRemoteDataSource.searchPeople('Villeneuve')).called(1);
    });
  });
}

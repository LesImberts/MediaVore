import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/actor_details.dart';
import 'package:mediavore/core/domain/entities/cast_member.dart';
import 'package:mediavore/core/domain/entities/crew_member.dart';
import 'package:mediavore/core/domain/entities/manual_media.dart';
import 'package:mediavore/core/domain/entities/media_details.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/features/search/data/datasources/media_remote_data_source.dart';
import 'package:mediavore/features/search/data/services/media_details_service.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../helpers/mocks.dart';

void main() {
  late MockMediaRemoteDataSource remote;
  late MockMediaCache cache;
  late MediaDetailsService service;

  const movie = MediaItem(
    id: 1,
    title: 'Movie',
    overview: '',
    releaseDate: '2020-01-01',
    runtime: 120,
    genres: ['Drama'],
  );
  const show = MediaItem(
    id: 2,
    title: 'Show',
    overview: '',
    releaseDate: '2020-01-01',
    mediaType: MediaType.tv,
    genres: ['Comedy'],
  );

  setUpAll(() {
    registerFallbackValue(MediaType.movie);
    registerFallbackValue(MediaDetails(item: movie, cast: const []));
  });

  setUp(() {
    remote = MockMediaRemoteDataSource();
    cache = MockMediaCache();
    service = MediaDetailsService(remoteDataSource: remote, cache: cache);

    when(() => cache.getDetails(any(), any())).thenAnswer((_) async => null);
    when(() => cache.cacheDetails(any())).thenAnswer((_) async {});
    when(() => cache.cacheSeason(any(), any(), any())).thenAnswer((_) async {});
    when(() => cache.getItem(any(), any())).thenAnswer((_) async => null);
    when(
      () => cache.getSeasonUpdateDate(any(), any()),
    ).thenAnswer((_) async => null);
  });

  group('getMediaDetails', () {
    test('should share one fetch between concurrent callers', () async {
      final item = Completer<MediaDetailsBundle>();
      when(
        () => remote.getMediaDetailsBundle(1),
      ).thenAnswer((_) => item.future);

      final first = service.getMediaDetails(1);
      final second = service.getMediaDetails(1);
      item.complete(bundleOf(movie));

      expect((await first).item, movie);
      expect((await second).item, movie);
      verify(() => remote.getMediaDetailsBundle(1)).called(1);
      verify(() => cache.cacheDetails(any())).called(1);
    });

    test('should fetch again once the previous request settled', () async {
      when(
        () => remote.getMediaDetailsBundle(1),
      ).thenAnswer((_) async => bundleOf(movie));

      await service.getMediaDetails(1);
      await service.getMediaDetails(1);

      verify(() => remote.getMediaDetailsBundle(1)).called(2);
    });

    test(
      'should fetch collection parts once across concurrent movies in the same collection',
      () async {
        const movie1 = MediaItem(
          id: 10,
          title: 'Movie 1',
          overview: '',
          releaseDate: '2020-01-01',
          collectionId: 999,
        );
        const movie2 = MediaItem(
          id: 11,
          title: 'Movie 2',
          overview: '',
          releaseDate: '2022-01-01',
          collectionId: 999,
        );
        when(() => cache.getCachedCollection(999)).thenReturn(null);
        when(() => cache.cacheCollectionParts(999, any())).thenAnswer((_) {});
        when(
          () => remote.getMediaDetailsBundle(10),
        ).thenAnswer((_) async => bundleOf(movie1));
        when(
          () => remote.getMediaDetailsBundle(11),
        ).thenAnswer((_) async => bundleOf(movie2));

        final collectionCompleter = Completer<List<MediaItem>>();
        when(
          () => remote.getCollectionParts(999),
        ).thenAnswer((_) => collectionCompleter.future);

        final future1 = service.getMediaDetails(10);
        final future2 = service.getMediaDetails(11);

        collectionCompleter.complete([movie1, movie2]);
        await Future.wait([future1, future2]);

        verify(() => remote.getCollectionParts(999)).called(1);
      },
    );

    test(
      'should return complete cached details without a network call',
      () async {
        const completeMovie = MediaItem(
          id: 1,
          title: 'Movie',
          overview: '',
          releaseDate: '2020-01-01',
          runtime: 120,
          genres: ['Drama'],
          voteCount: 100,
          originCountries: ['US'],
          originalLanguage: 'en',
        );
        when(() => cache.getDetails(1, MediaType.movie)).thenAnswer(
          (_) async => MediaDetails(item: completeMovie, cast: const []),
        );

        final result = await service.getMediaDetails(1);

        expect(result.item, completeMovie);
        verifyNever(
          () => remote.getMediaDetailsBundle(any(), type: any(named: 'type')),
        );
      },
    );

    test(
      'should refetch and cache when cached details metadata is incomplete',
      () async {
        const incompleteMovie = MediaItem(
          id: 1,
          title: 'Old Movie',
          overview: '',
          releaseDate: '2020-01-01',
          genres: ['Drama'],
          // voteCount, originCountries, originalLanguage are null
        );
        const freshMovie = MediaItem(
          id: 1,
          title: 'Old Movie',
          overview: '',
          releaseDate: '2020-01-01',
          genres: ['Drama'],
          voteCount: 250,
          originCountries: ['FR'],
          originalLanguage: 'fr',
        );
        when(() => cache.getDetails(1, MediaType.movie)).thenAnswer(
          (_) async => MediaDetails(item: incompleteMovie, cast: const []),
        );
        when(
          () => remote.getMediaDetailsBundle(1),
        ).thenAnswer((_) async => bundleOf(freshMovie));

        final result = await service.getMediaDetails(1);

        expect(result.item, freshMovie);
        verify(() => remote.getMediaDetailsBundle(1)).called(1);
        verify(() => cache.cacheDetails(any())).called(1);
      },
    );

    test(
      'should fallback to incomplete cached details when refetch throws',
      () async {
        const incompleteMovie = MediaItem(
          id: 1,
          title: 'Old Movie',
          overview: '',
          releaseDate: '2020-01-01',
          genres: ['Drama'],
        );
        when(() => cache.getDetails(1, MediaType.movie)).thenAnswer(
          (_) async => MediaDetails(item: incompleteMovie, cast: const []),
        );
        when(
          () => remote.getMediaDetailsBundle(1),
        ).thenThrow(Exception('Network failure'));

        final result = await service.getMediaDetails(1);

        expect(result.item, incompleteMovie);
        verify(() => remote.getMediaDetailsBundle(1)).called(1);
      },
    );
  });

  group('getMediaDetails (main credit)', () {
    MediaDetailsBundle bundleWithCrew(
      MediaItem item,
      List<Map<String, dynamic>> crew,
    ) => MediaDetailsBundle(
      item: item,
      credits: {'cast': <dynamic>[], 'crew': crew},
      similar: const [],
      recommendations: const [],
      watchProviders: const {},
      videos: const [],
    );

    const completeMovie = MediaItem(
      id: 1,
      title: 'Movie',
      overview: '',
      releaseDate: '2020-01-01',
      runtime: 120,
      genres: ['Drama'],
      voteCount: 100,
      originCountries: ['US'],
      originalLanguage: 'en',
    );

    test(
      'should pick the Director for a movie whose Executive Producer comes first',
      () async {
        when(() => remote.getMediaDetailsBundle(1)).thenAnswer(
          (_) async => bundleWithCrew(completeMovie, [
            {'id': 1, 'name': 'Producer', 'job': 'Executive Producer'},
            {'id': 2, 'name': 'Real Director', 'job': 'Director'},
          ]),
        );

        final details = await service.getMediaDetails(1);

        expect(details.director, isNotNull);
        expect(details.director!.name, 'Real Director');
        expect(details.director!.job, 'Director');
      },
    );

    test('should leave the director null for a movie without one', () async {
      when(() => remote.getMediaDetailsBundle(1)).thenAnswer(
        (_) async => bundleWithCrew(completeMovie, [
          {'id': 1, 'name': 'Producer', 'job': 'Executive Producer'},
        ]),
      );

      final details = await service.getMediaDetails(1);

      expect(details.director, isNull);
    });

    test(
      'should refetch cached details whose director is an Executive Producer',
      () async {
        final stale = MediaDetails(
          item: completeMovie,
          cast: const [],
          director: const CrewMember(
            name: 'Producer',
            job: 'Executive Producer',
          ),
        );
        when(
          () => cache.getDetails(1, MediaType.movie),
        ).thenAnswer((_) async => stale);
        when(() => remote.getMediaDetailsBundle(1)).thenAnswer(
          (_) async => bundleWithCrew(completeMovie, [
            {'id': 2, 'name': 'Real Director', 'job': 'Director'},
          ]),
        );

        final details = await service.getMediaDetails(1);

        expect(details.director?.name, 'Real Director');
        verify(() => remote.getMediaDetailsBundle(1)).called(1);
      },
    );

    test(
      'should refetch cached details whose director is the N/A placeholder',
      () async {
        final stale = MediaDetails(
          item: completeMovie,
          cast: const [],
          director: const CrewMember(name: 'N/A', job: 'Director'),
        );
        when(
          () => cache.getDetails(1, MediaType.movie),
        ).thenAnswer((_) async => stale);
        when(() => remote.getMediaDetailsBundle(1)).thenAnswer(
          (_) async => bundleWithCrew(completeMovie, [
            {'id': 2, 'name': 'Real Director', 'job': 'Director'},
          ]),
        );

        final details = await service.getMediaDetails(1);

        expect(details.director?.name, 'Real Director');
        verify(() => remote.getMediaDetailsBundle(1)).called(1);
      },
    );

    test(
      'should drop the stale director when the refetch of cached details fails',
      () async {
        const cast = <CastMember>[
          CastMember(id: 1, name: 'Actor', character: 'Hero'),
        ];
        final stale = MediaDetails(
          item: completeMovie,
          cast: cast,
          director: const CrewMember(
            name: 'Producer',
            job: 'Executive Producer',
          ),
          similar: const [],
          recommendations: const [],
          watchProviders: const {},
          videos: const [],
        );
        when(
          () => cache.getDetails(1, MediaType.movie),
        ).thenAnswer((_) async => stale);
        when(
          () => remote.getMediaDetailsBundle(1),
        ).thenThrow(Exception('offline'));

        final details = await service.getMediaDetails(1);

        expect(details.director, isNull);
        expect(details.item, completeMovie);
        expect(details.cast, cast);
        expect(details.similar, stale.similar);
        expect(details.recommendations, stale.recommendations);
        expect(details.watchProviders, stale.watchProviders);
        expect(details.videos, stale.videos);
      },
    );

    test(
      'should keep complete cached details with a valid director without a network call',
      () async {
        final cached = MediaDetails(
          item: completeMovie,
          cast: const [],
          director: const CrewMember(name: 'Nolan', job: 'Director'),
        );
        when(
          () => cache.getDetails(1, MediaType.movie),
        ).thenAnswer((_) async => cached);

        final details = await service.getMediaDetails(1);

        expect(details.director?.name, 'Nolan');
        verifyNever(
          () => remote.getMediaDetailsBundle(any(), type: any(named: 'type')),
        );
      },
    );
  });

  group('getSeasonDetails', () {
    test('should return the cached season without a network call', () async {
      when(
        () => cache.getSeason(2, 1),
      ).thenAnswer((_) async => {'episodes': <dynamic>[]});

      expect(await service.getSeasonDetails(2, 1), {'episodes': <dynamic>[]});
      verifyNever(() => remote.getSeasonDetails(any(), any()));
    });

    test('should rethrow a network error when nothing is cached', () async {
      when(() => cache.getSeason(2, 1)).thenAnswer((_) async => null);
      when(() => remote.getSeasonDetails(2, 1)).thenThrow(Exception('offline'));

      expect(() => service.getSeasonDetails(2, 1), throwsException);
    });

    test(
      'should fall back to a season cached meanwhile on network error',
      () async {
        var reads = 0;
        when(
          () => cache.getSeason(2, 1),
        ).thenAnswer((_) async => reads++ == 0 ? null : {'episodes': 'late'});
        when(
          () => remote.getSeasonDetails(2, 1),
        ).thenThrow(Exception('offline'));

        expect(await service.getSeasonDetails(2, 1), {'episodes': 'late'});
      },
    );
  });

  group('getSeasonDetails (manual media)', () {
    late MockManualMediaLocalDataSource manualDs;

    setUp(() {
      manualDs = MockManualMediaLocalDataSource();
      service = MediaDetailsService(
        remoteDataSource: remote,
        cache: cache,
        manualMediaDataSource: manualDs,
      );
    });

    test('should return empty episodes when no manual media matches', () async {
      when(() => manualDs.getByLocalId(-5)).thenAnswer((_) async => null);

      final result = await service.getSeasonDetails(-5, 1);
      expect(result['season_number'], 1);
      expect(result['episodes'], isEmpty);
      verifyNever(() => remote.getSeasonDetails(any(), any()));
    });

    test(
      'should return empty episodes for a manual series without seasons',
      () async {
        final manual = ManualMedia(
          localId: -6,
          kind: ManualMediaKind.tv,
          title: 'No seasons',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        );
        when(() => manualDs.getByLocalId(-6)).thenAnswer((_) async => manual);

        final result = await service.getSeasonDetails(-6, 1);
        expect(result['season_number'], 1);
        expect(result['episodes'], isEmpty);
        verifyNever(() => remote.getSeasonDetails(any(), any()));
      },
    );

    test(
      'should build episodes from the seasons list without episodes',
      () async {
        final manual = ManualMedia(
          localId: -7,
          kind: ManualMediaKind.tv,
          title: 'Web Series',
          seasons: const [5, 8],
          runtime: 30,
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        );
        when(() => manualDs.getByLocalId(-7)).thenAnswer((_) async => manual);

        final first = await service.getSeasonDetails(-7, 1);
        final firstEpisodes = first['episodes'] as List<dynamic>;
        expect(firstEpisodes, hasLength(5));
        final firstEpisode = Map<String, dynamic>.from(firstEpisodes[0] as Map);
        expect(firstEpisode['episode_number'], 1);
        expect(firstEpisode['runtime'], 30);
        expect(firstEpisode.containsKey('source_url'), isFalse);

        final second = await service.getSeasonDetails(-7, 2);
        expect(second['episodes'], hasLength(8));
        expect(second['season_number'], 2);
        verifyNever(() => remote.getSeasonDetails(any(), any()));
      },
    );

    test(
      'should return empty episodes for an out-of-range season number',
      () async {
        final manual = ManualMedia(
          localId: -8,
          kind: ManualMediaKind.tv,
          title: 'Web Series',
          seasons: const [3],
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        );
        when(() => manualDs.getByLocalId(-8)).thenAnswer((_) async => manual);

        final result = await service.getSeasonDetails(-8, 2);
        expect(result['episodes'], isEmpty);
        verifyNever(() => remote.getSeasonDetails(any(), any()));
      },
    );

    test(
      'should surface episode links of a video series in season 1',
      () async {
        final manual = ManualMedia(
          localId: -9,
          kind: ManualMediaKind.videoSeries,
          title: 'Playlist',
          runtime: 20,
          episodes: const [
            ManualEpisode(
              episodeNumber: 1,
              title: 'First',
              sourceUrl: 'https://a.b/1',
              runtime: 10,
              releaseDate: '2024-01-01',
            ),
            ManualEpisode(episodeNumber: 2, sourceUrl: 'https://a.b/2'),
          ],
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        );
        when(() => manualDs.getByLocalId(-9)).thenAnswer((_) async => manual);

        final result = await service.getSeasonDetails(-9, 1);
        final episodes = result['episodes'] as List<dynamic>;
        expect(episodes, hasLength(2));
        final first = Map<String, dynamic>.from(episodes[0] as Map);
        expect(first['episode_number'], 1);
        expect(first['season_number'], 1);
        expect(first['name'], 'First');
        expect(first['runtime'], 10);
        expect(first['air_date'], '2024-01-01');
        expect(first['source_url'], 'https://a.b/1');
        // Episode 2 has no metadata: runtime falls back to the series runtime.
        final second = Map<String, dynamic>.from(episodes[1] as Map);
        expect(second['name'], isNull);
        expect(second['runtime'], 20);
        expect(second['source_url'], 'https://a.b/2');
        verifyNever(() => remote.getSeasonDetails(any(), any()));
      },
    );

    test('should not expose episode links outside season 1', () async {
      final manual = ManualMedia(
        localId: -10,
        kind: ManualMediaKind.videoSeries,
        title: 'Playlist',
        seasons: const [2, 3],
        episodes: const [
          ManualEpisode(episodeNumber: 1, sourceUrl: 'https://a.b/1'),
          ManualEpisode(episodeNumber: 2, sourceUrl: 'https://a.b/2'),
        ],
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
      when(() => manualDs.getByLocalId(-10)).thenAnswer((_) async => manual);

      // Season 2 falls back to the classical generation from the seasons list
      // (3 episodes), never surfacing the pasted source URLs.
      final result = await service.getSeasonDetails(-10, 2);
      final episodes = result['episodes'] as List<dynamic>;
      expect(episodes, hasLength(3));
      final first = Map<String, dynamic>.from(episodes[0] as Map);
      expect(first.containsKey('source_url'), isFalse);
      verifyNever(() => remote.getSeasonDetails(any(), any()));
    });
  });

  group('getSeasonDetails (ongoing series TTL)', () {
    const staleData = {
      'episodes': [
        {'episode_number': 1},
      ],
    };
    const freshData = {
      'episodes': [
        {'episode_number': 1},
        {'episode_number': 2},
      ],
    };

    MediaItem tv(String status) => MediaItem(
      id: 2,
      title: 'Show',
      overview: '',
      releaseDate: '2020-01-01',
      mediaType: MediaType.tv,
      status: status,
    );

    void stubCachedSeason({required String status, required Duration age}) {
      when(() => cache.getSeason(2, 1)).thenAnswer((_) async => staleData);
      when(
        () => cache.getItem(2, MediaType.tv),
      ).thenAnswer((_) async => tv(status));
      when(
        () => cache.getSeasonUpdateDate(2, 1),
      ).thenAnswer((_) async => DateTime.now().subtract(age));
    }

    test('should re-fetch a day-old season of a returning series', () async {
      stubCachedSeason(
        status: 'Returning Series',
        age: const Duration(days: 2),
      );
      when(
        () => remote.getSeasonDetails(2, 1),
      ).thenAnswer((_) async => freshData);

      expect(await service.getSeasonDetails(2, 1), freshData);
      verify(() => cache.cacheSeason(2, 1, freshData)).called(1);
    });

    test(
      'should use a recent season of a returning series from cache',
      () async {
        stubCachedSeason(
          status: 'Returning Series',
          age: const Duration(hours: 2),
        );

        expect(await service.getSeasonDetails(2, 1), staleData);
        verifyNever(() => remote.getSeasonDetails(any(), any()));
      },
    );

    test('should never expire seasons of an ended series', () async {
      stubCachedSeason(status: 'Ended', age: const Duration(days: 90));

      expect(await service.getSeasonDetails(2, 1), staleData);
      verifyNever(() => remote.getSeasonDetails(any(), any()));
    });

    test('should fall back to the stale copy when the network fails', () async {
      stubCachedSeason(
        status: 'Returning Series',
        age: const Duration(days: 2),
      );
      when(() => remote.getSeasonDetails(2, 1)).thenThrow(Exception('offline'));

      expect(await service.getSeasonDetails(2, 1), staleData);
    });
  });

  group('prefetchSeasons', () {
    test('should fetch only the missing seasons, in one batch call', () async {
      when(() => cache.getSeason(2, 1)).thenAnswer((_) async => {'id': 1});
      when(() => cache.getSeason(2, 2)).thenAnswer((_) async => null);
      when(() => cache.getSeason(2, 3)).thenAnswer((_) async => null);
      when(() => remote.getSeasonsDetails(2, [2, 3])).thenAnswer(
        (_) async => {
          2: {'season_number': 2},
          3: {'season_number': 3},
        },
      );

      await service.prefetchSeasons(2, [1, 2, 3]);

      verify(() => remote.getSeasonsDetails(2, [2, 3])).called(1);
      verify(() => cache.cacheSeason(2, 2, {'season_number': 2})).called(1);
      verify(() => cache.cacheSeason(2, 3, {'season_number': 3})).called(1);
      verifyNever(() => remote.getSeasonDetails(any(), any()));
    });

    test('should make no request when every season is cached', () async {
      when(() => cache.getSeason(2, any())).thenAnswer((_) async => {'id': 1});

      await service.prefetchSeasons(2, [1, 2]);

      verifyNever(() => remote.getSeasonsDetails(any(), any()));
    });

    test(
      'should skip completed older seasons for ongoing series updated > 24h ago',
      () async {
        const ongoingShow = MediaItem(
          id: 2,
          title: 'Ongoing Show',
          overview: '',
          releaseDate: '2020-01-01',
          mediaType: MediaType.tv,
          status: 'Returning Series',
          seasons: [
            TVSeason(id: 1, seasonNumber: 1, episodeCount: 10),
            TVSeason(id: 2, seasonNumber: 2, episodeCount: 10),
          ],
        );
        when(
          () => cache.getItem(2, MediaType.tv),
        ).thenAnswer((_) async => ongoingShow);
        when(() => cache.getSeason(2, 1)).thenAnswer(
          (_) async => {
            'episodes': [
              {'episode_number': 1, 'air_date': '2020-01-01'},
              {'episode_number': 2, 'air_date': '2020-01-08'},
            ],
          },
        );
        when(() => cache.getSeasonUpdateDate(2, 1)).thenAnswer(
          (_) async => DateTime.now().subtract(const Duration(days: 2)),
        );

        await service.prefetchSeasons(2, [1]);

        verifyNever(() => remote.getSeasonsDetails(2, any()));
      },
    );
  });

  group('seasonDetailsForRefresh', () {
    test('should read through the cache when not forced', () async {
      when(
        () => cache.getSeason(2, 1),
      ).thenAnswer((_) async => {'episodes': 'cached'});

      final data = await service.seasonDetailsForRefresh(
        2,
        1,
        forceRemote: false,
      );

      expect(data, {'episodes': 'cached'});
      verifyNever(() => remote.getSeasonDetails(any(), any()));
    });

    test('should fetch and cache the season when forced', () async {
      when(
        () => remote.getSeasonDetails(2, 1),
      ).thenAnswer((_) async => {'episodes': 'fresh'});

      final data = await service.seasonDetailsForRefresh(
        2,
        1,
        forceRemote: true,
      );

      expect(data, {'episodes': 'fresh'});
      verifyNever(() => cache.getSeason(any(), any()));
      verify(() => cache.cacheSeason(2, 1, {'episodes': 'fresh'})).called(1);
    });
  });

  // Episode lists are `List<dynamic>`, as decoded TMDB JSON is.
  group('resolveRuntimeAndGenres', () {
    test('should not look anything up when both values are known', () async {
      final result = await service.resolveRuntimeAndGenres(
        tmdbId: 1,
        type: MediaType.movie,
        runtime: 90,
        genres: const ['Horror'],
      );

      expect(result.runtime, 90);
      expect(result.genres, ['Horror']);
      verifyNever(
        () => remote.getMediaDetailsBundle(any(), type: any(named: 'type')),
      );
    });

    test('should take runtime and genres from the movie details', () async {
      when(
        () => remote.getMediaDetailsBundle(1),
      ).thenAnswer((_) async => bundleOf(movie));

      final result = await service.resolveRuntimeAndGenres(
        tmdbId: 1,
        type: MediaType.movie,
      );

      expect(result.runtime, 120);
      expect(result.genres, ['Drama']);
    });

    test('should take the episode runtime for a TV episode', () async {
      when(
        () => remote.getMediaDetailsBundle(2, type: MediaType.tv),
      ).thenAnswer((_) async => bundleOf(show));
      when(() => cache.getSeason(2, 1)).thenAnswer(
        (_) async => {
          'episodes': <dynamic>[
            {'episode_number': 1, 'runtime': 25},
            {'episode_number': 2, 'runtime': 31},
          ],
        },
      );

      final result = await service.resolveRuntimeAndGenres(
        tmdbId: 2,
        type: MediaType.tv,
        seasonNumber: 1,
        episodeNumber: 2,
      );

      expect(result.runtime, 31);
      expect(result.genres, ['Comedy']);
    });

    test('should keep the given values when the lookup fails', () async {
      when(
        () => remote.getMediaDetailsBundle(1),
      ).thenThrow(Exception('offline'));

      final result = await service.resolveRuntimeAndGenres(
        tmdbId: 1,
        type: MediaType.movie,
        genres: const ['Kept'],
      );

      expect(result.runtime, isNull);
      expect(result.genres, ['Kept']);
    });

    test('should use the injected lookups instead of the defaults', () async {
      final result = await service.resolveRuntimeAndGenres(
        tmdbId: 2,
        type: MediaType.tv,
        seasonNumber: 1,
        episodeNumber: 1,
        fetchDetails: (_, _) async => MediaDetails(item: show, cast: const []),
        fetchSeason: (_, _) async => {
          'episodes': <dynamic>[
            {'episode_number': 1, 'runtime': 22},
          ],
        },
      );

      expect(result.runtime, 22);
      expect(result.genres, ['Comedy']);
      verifyNever(
        () => remote.getMediaDetailsBundle(any(), type: any(named: 'type')),
      );
      verifyNever(() => cache.getSeason(any(), any()));
    });

    test('should keep a known movie runtime while filling genres', () async {
      // The movie details report 120 min; the given 95 min must win.
      when(
        () => remote.getMediaDetailsBundle(1),
      ).thenAnswer((_) async => bundleOf(movie));

      final result = await service.resolveRuntimeAndGenres(
        tmdbId: 1,
        type: MediaType.movie,
        runtime: 95,
      );

      expect(result.runtime, 95);
      expect(result.genres, ['Drama']);
      expect(
        result.runtime,
        isNot(movie.runtime),
        reason: 'The known runtime must not be overwritten by the details',
      );
    });

    test(
      'should keep a known episode runtime without fetching the season',
      () async {
        // Details are still fetched: genres are missing.
        when(
          () => remote.getMediaDetailsBundle(2, type: MediaType.tv),
        ).thenAnswer((_) async => bundleOf(show));

        final result = await service.resolveRuntimeAndGenres(
          tmdbId: 2,
          type: MediaType.tv,
          seasonNumber: 1,
          episodeNumber: 2,
          runtime: 33,
        );

        expect(result.runtime, 33);
        expect(result.genres, ['Comedy']);
        verifyNever(() => cache.getSeason(any(), any()));
        verifyNever(() => remote.getSeasonDetails(any(), any()));
      },
    );

    test(
      'should not call an injected fetchSeason for a known episode runtime',
      () async {
        final result = await service.resolveRuntimeAndGenres(
          tmdbId: 2,
          type: MediaType.tv,
          seasonNumber: 1,
          episodeNumber: 2,
          runtime: 33,
          fetchDetails: (_, _) async =>
              MediaDetails(item: show, cast: const []),
          fetchSeason: (_, _) async {
            fail('fetchSeason must not be called for a known runtime');
          },
        );

        expect(result.runtime, 33);
        expect(result.genres, ['Comedy']);
      },
    );

    test(
      'should keep the runtime null when the episode is missing from the season',
      () async {
        when(
          () => remote.getMediaDetailsBundle(2, type: MediaType.tv),
        ).thenAnswer((_) async => bundleOf(show));
        when(() => cache.getSeason(2, 1)).thenAnswer(
          (_) async => {
            'episodes': <dynamic>[
              {'episode_number': 7, 'runtime': 25},
            ],
          },
        );

        final result = await service.resolveRuntimeAndGenres(
          tmdbId: 2,
          type: MediaType.tv,
          seasonNumber: 1,
          episodeNumber: 2,
        );

        expect(result.runtime, isNull);
        expect(result.genres, ['Comedy']);
      },
    );
  });

  group('getActorDetails', () {
    test('should return the cached value without an uncaught error when both '
        'remote calls throw', () async {
      const cached = ActorDetails(id: 42, name: 'Leo', items: [movie]);
      when(() => cache.getActorDetails(42)).thenAnswer((_) async => cached);
      when(
        () => remote.getActorDetails(42),
      ).thenAnswer((_) async => throw Exception('details boom'));
      when(
        () => remote.getPersonCredits(42),
      ).thenAnswer((_) async => throw Exception('credits boom'));

      final uncaught = <Object>[];
      final result = await runZonedGuarded(
        () => service.getActorDetails(42),
        (Object error, StackTrace stackTrace) => uncaught.add(error),
      );
      await pumpEventQueue();

      expect(result, same(cached));
      expect(uncaught, isEmpty);
    });

    test('should rethrow the original remote error when both remote calls '
        'throw and nothing is cached', () async {
      when(() => cache.getActorDetails(42)).thenAnswer((_) async => null);
      when(
        () => remote.getActorDetails(42),
      ).thenAnswer((_) async => throw const FormatException('details boom'));
      when(
        () => remote.getPersonCredits(42),
      ).thenAnswer((_) async => throw Exception('credits boom'));

      await expectLater(
        service.getActorDetails(42),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'details boom',
          ),
        ),
      );
    });

    test('should keep the stack trace when a remote call throws '
        'synchronously', () async {
      when(() => cache.getActorDetails(42)).thenAnswer((_) async => null);

      // A synchronous throw (before any Future is returned) reaches the
      // generic catch of getActorDetails: the rethrown error must carry the
      // throw site's stack trace, not the one captured at the catch site.
      Never throwingDetails() {
        // ignore: only_throw_errors
        throw const FormatException('details boom');
      }

      when(
        () => remote.getActorDetails(42),
      ).thenAnswer((_) => throwingDetails());
      when(
        () => remote.getPersonCredits(42),
      ).thenAnswer((_) async => throw Exception('credits boom'));

      try {
        await service.getActorDetails(42);
        fail('getActorDetails should have rethrown');
      } catch (e, st) {
        expect(e, isA<FormatException>());
        expect(
          st.toString(),
          contains('throwingDetails'),
          reason: 'the error must keep its original stack trace',
        );
      }
    });
  });
}

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/because_you_data.dart';
import 'package:mediavore/core/domain/entities/liked_item_info.dart';
import 'package:mediavore/core/domain/entities/media_details.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/domain/entities/person_summary.dart';
import 'package:mediavore/core/domain/entities/seen_item.dart';
import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../helpers/mocks.dart';

void main() {
  late SearchProvider provider;
  late MockMediaRepository mockRepository;

  setUpAll(() {
    registerFallbackValue(MediaType.movie);
    registerFallbackValue(MediaType.tv);
    registerFallbackValue(
      SeenItem(
        tmdbId: 1,
        type: MediaType.movie,
        title: 'T',
        seenDate: DateTime(2000),
      ),
    );
    registerFallbackValue(ImportMode.append);
    registerFallbackValue(const SearchFilters());
    registerFallbackValue(
      const MediaItem(id: 0, title: '', overview: '', releaseDate: ''),
    );
  });

  setUp(() async {
    mockRepository = MockMediaRepository();

    // Default mocks for SearchProvider init
    when(
      () => mockRepository.getAllListNames(),
    ).thenAnswer((_) async => ['watchlist']);
    when(
      () => mockRepository.getListEntries(any()),
    ).thenAnswer((_) async => []);
    when(
      () => mockRepository.getListPreviews(any(), limit: any(named: 'limit')),
    ).thenAnswer((_) async => []);
    when(
      () => mockRepository.getWatchlistEntries(),
    ).thenAnswer((_) async => []);
    when(() => mockRepository.getCacheSize()).thenAnswer((_) async => 0);
    when(() => mockRepository.getSeenDbSize()).thenAnswer((_) async => 0);
    when(() => mockRepository.getSeenItems()).thenAnswer((_) async => []);
    when(
      () => mockRepository.getSeenStatus(any(), any()),
    ).thenAnswer((_) async => []);
    when(() => mockRepository.getLikedEntries()).thenAnswer((_) async => []);
    when(() => mockRepository.getNotifiedItems()).thenAnswer((_) async => []);
    when(
      () => mockRepository.watchNotifiedItems(),
    ).thenAnswer((_) => const Stream.empty());
    when(
      () => mockRepository.toggleNotification(
        any(),
        autoNotify: any(named: 'autoNotify'),
      ),
    ).thenAnswer((_) async => Future.value());

    provider = SearchProvider(mockRepository);

    await untilCalled(() => mockRepository.getNotifiedItems());
    clearInteractions(mockRepository);
  });

  group('SearchProvider - Discovery & Search Filters', () {
    test(
      'searchMedia with empty query and no filter should load the trends of the week',
      () async {
        when(
          () => mockRepository.getTrendingMedia(page: any(named: 'page')),
        ).thenAnswer(
          (invocation) async => [
            MediaItem(
              id: invocation.namedArguments[const Symbol('page')] as int? ?? 1,
              title: 'A',
              overview: '',
              releaseDate: '',
            ),
          ],
        );

        await provider.searchMedia('');

        verify(() => mockRepository.getTrendingMedia()).called(1);
        expect(provider.isTrending, isTrue);
        expect(provider.items, hasLength(1));

        await provider.fetchNextPage();
        verify(() => mockRepository.getTrendingMedia(page: 2)).called(1);
        expect(provider.items, hasLength(2));
      },
    );

    test(
      'should append trending page 2 on fetchNextPage when the repository returns a fixed-length list',
      () async {
        // Regression (#439): enrichment returned a fixed-length list, so
        // appending page 2 threw and the grid showed "Retry" forever.
        when(
          () => mockRepository.getTrendingMedia(page: any(named: 'page')),
        ).thenAnswer(
          // Fixed-length, like the list enrichment used to return.
          (invocation) async => List<MediaItem>.filled(
            1,
            MediaItem(
              id: invocation.namedArguments[const Symbol('page')] as int? ?? 1,
              title: 'A',
              overview: '',
              releaseDate: '',
            ),
          ),
        );

        await provider.searchMedia('');
        await provider.fetchNextPage();

        expect(provider.items.map((item) => item.id), [1, 2]);
        expect(provider.errorType, isNull);
      },
    );

    test(
      'should not repeat a title that TMDB returns again on the next page',
      () async {
        // TMDB pages are not a stable snapshot: a title whose trending rank
        // moved between two requests comes back on page 2 (seen in Discover).
        MediaItem item(int id, {MediaType type = MediaType.movie}) => MediaItem(
          id: id,
          title: 'T$id',
          overview: '',
          releaseDate: '',
          mediaType: type,
        );
        when(
          () => mockRepository.getTrendingMedia(),
        ).thenAnswer((_) async => [item(1), item(2), item(2), item(5)]);
        when(() => mockRepository.getTrendingMedia(page: 2)).thenAnswer(
          (_) async => [item(2), item(3), item(5, type: MediaType.tv)],
        );

        await provider.searchMedia('');
        expect(provider.items.map((i) => i.id), [1, 2, 5]);

        await provider.fetchNextPage();
        // Movie 5 and series 5 are distinct TMDB titles: both stay.
        expect(provider.items.map((i) => '${i.mediaType.name}:${i.id}'), [
          'movie:1',
          'movie:2',
          'movie:5',
          'movie:3',
          'tv:5',
        ]);
      },
    );

    test(
      'should append a discover page on fetchNextPage when the repository returns a fixed-length list',
      () async {
        when(
          () => mockRepository.discoverMedia(
            page: any(named: 'page'),
            filters: any(named: 'filters'),
            genreIds: any(named: 'genreIds'),
            releaseYear: any(named: 'releaseYear'),
            minRating: any(named: 'minRating'),
            originalLanguage: any(named: 'originalLanguage'),
            type: any(named: 'type'),
            sortBy: any(named: 'sortBy'),
          ),
        ).thenAnswer(
          // Fixed-length, like the list enrichment used to return.
          (invocation) async => List<MediaItem>.filled(
            1,
            MediaItem(
              id: invocation.namedArguments[const Symbol('page')] as int? ?? 1,
              title: 'A',
              overview: '',
              releaseDate: '',
            ),
          ),
        );

        provider.setFilters(type: MediaType.movie);
        await provider.searchMedia('');
        await provider.fetchNextPage();

        expect(provider.items.map((item) => item.id), [1, 2]);
        expect(provider.errorType, isNull);
      },
    );

    test(
      'searchMedia with empty query and a rating filter should call discoverMedia for both Movie and TV',
      () async {
        when(
          () => mockRepository.discoverMedia(
            page: any(named: 'page'),
            filters: any(named: 'filters'),
            genreIds: any(named: 'genreIds'),
            releaseYear: any(named: 'releaseYear'),
            minRating: any(named: 'minRating'),
            originalLanguage: any(named: 'originalLanguage'),
            type: any(named: 'type'),
            sortBy: any(named: 'sortBy'),
          ),
        ).thenAnswer((_) async => []);

        provider.setFilters(minRating: 7);
        await provider.searchMedia('');

        verify(
          () => mockRepository.discoverMedia(
            filters: any(named: 'filters'),
            minRating: 7,
          ),
        ).called(1);
        verify(
          () => mockRepository.discoverMedia(
            filters: any(named: 'filters'),
            minRating: 7,
            type: MediaType.tv,
          ),
        ).called(1);
        expect(provider.isDiscoverMode, isTrue);
        expect(provider.isTrending, isFalse);
        verifyNever(
          () => mockRepository.getTrendingMedia(page: any(named: 'page')),
        );
      },
    );

    test(
      'searchMedia with query should call searchMedia on repository',
      () async {
        when(
          () => mockRepository.searchMedia(
            any(),
            page: any(named: 'page'),
            genreIds: any(named: 'genreIds'),
            releaseYear: any(named: 'releaseYear'),
            minRating: any(named: 'minRating'),
            originalLanguage: any(named: 'originalLanguage'),
            type: any(named: 'type'),
          ),
        ).thenAnswer((_) async => []);

        await provider.searchMedia('Inception');

        verify(
          () => mockRepository.searchMedia(
            'Inception',
            genreIds: any(named: 'genreIds'),
            releaseYear: any(named: 'releaseYear'),
            minRating: any(named: 'minRating'),
            type: MediaType.movie,
          ),
        ).called(1);
        verify(
          () => mockRepository.searchMedia(
            'Inception',
            genreIds: any(named: 'genreIds'),
            releaseYear: any(named: 'releaseYear'),
            minRating: any(named: 'minRating'),
            type: MediaType.tv,
          ),
        ).called(1);
        expect(provider.isDiscoverMode, isFalse);
      },
    );

    test('should pass filters to repository calls', () async {
      provider.setFilters(
        genreIds: [28],
        releaseYear: 2022,
        minRating: 7.0,
        type: MediaType.movie,
      );

      when(
        () => mockRepository.searchMedia(
          any(),
          page: any(named: 'page'),
          genreIds: any(named: 'genreIds'),
          releaseYear: any(named: 'releaseYear'),
          minRating: any(named: 'minRating'),
          originalLanguage: any(named: 'originalLanguage'),
          type: any(named: 'type'),
        ),
      ).thenAnswer((_) async => []);

      await provider.searchMedia('Batman');

      verify(
        () => mockRepository.searchMedia(
          'Batman',
          genreIds: [28],
          releaseYear: 2022,
          minRating: 7.0,
          type: MediaType.movie,
        ),
      ).called(1);
    });

    test(
      'searchMedia with query and no filters searches people concurrently and populates peopleResults',
      () async {
        const tPeople = [
          PersonSummary(
            id: 100,
            name: 'Denis Villeneuve',
            profilePath: '/villeneuve.jpg',
            knownForDepartment: 'Directing',
          ),
        ];

        when(
          () => mockRepository.searchMedia(
            any(),
            page: any(named: 'page'),
            genreIds: any(named: 'genreIds'),
            releaseYear: any(named: 'releaseYear'),
            minRating: any(named: 'minRating'),
            originalLanguage: any(named: 'originalLanguage'),
            type: any(named: 'type'),
          ),
        ).thenAnswer((_) async => []);

        when(
          () => mockRepository.searchPeople('Villeneuve'),
        ).thenAnswer((_) async => tPeople);

        await provider.searchMedia('Villeneuve');

        verify(() => mockRepository.searchPeople('Villeneuve')).called(1);
        expect(provider.peopleResults, equals(tPeople));

        provider.clearSearch();
        expect(provider.peopleResults, isEmpty);
      },
    );

    test('searchPeople failure does not fail searchMedia', () async {
      when(
        () => mockRepository.searchMedia(
          any(),
          page: any(named: 'page'),
          genreIds: any(named: 'genreIds'),
          releaseYear: any(named: 'releaseYear'),
          minRating: any(named: 'minRating'),
          originalLanguage: any(named: 'originalLanguage'),
          type: MediaType.movie,
        ),
      ).thenAnswer(
        (_) async => [
          const MediaItem(
            id: 1,
            title: 'Dune',
            overview: '',
            releaseDate: '2021',
          ),
        ],
      );

      when(
        () => mockRepository.searchMedia(
          any(),
          page: any(named: 'page'),
          genreIds: any(named: 'genreIds'),
          releaseYear: any(named: 'releaseYear'),
          minRating: any(named: 'minRating'),
          originalLanguage: any(named: 'originalLanguage'),
          type: MediaType.tv,
        ),
      ).thenAnswer((_) async => []);

      when(
        () => mockRepository.searchPeople(any()),
      ).thenThrow(Exception('TMDB person endpoint timeout'));

      await provider.searchMedia('Villeneuve');

      expect(provider.items, hasLength(1));
      expect(provider.items.first.title, 'Dune');
      expect(provider.peopleResults, isEmpty);
      expect(provider.error, isNull);
    });

    test('searchMedia with active filters does not search people', () async {
      provider.setFilters(type: MediaType.movie);

      when(
        () => mockRepository.searchMedia(
          any(),
          page: any(named: 'page'),
          genreIds: any(named: 'genreIds'),
          releaseYear: any(named: 'releaseYear'),
          minRating: any(named: 'minRating'),
          originalLanguage: any(named: 'originalLanguage'),
          type: any(named: 'type'),
        ),
      ).thenAnswer((_) async => []);

      await provider.searchMedia('Villeneuve');

      verifyNever(() => mockRepository.searchPeople(any()));
      expect(provider.peopleResults, isEmpty);
    });

    test(
      'searchMedia with query and no filters searches people concurrently and populates peopleResults',
      () async {
        const tPeople = [
          PersonSummary(
            id: 100,
            name: 'Denis Villeneuve',
            profilePath: '/villeneuve.jpg',
            knownForDepartment: 'Directing',
          ),
        ];

        when(
          () => mockRepository.searchMedia(
            any(),
            page: any(named: 'page'),
            genreIds: any(named: 'genreIds'),
            releaseYear: any(named: 'releaseYear'),
            minRating: any(named: 'minRating'),
            originalLanguage: any(named: 'originalLanguage'),
            type: any(named: 'type'),
          ),
        ).thenAnswer((_) async => []);

        when(
          () => mockRepository.searchPeople('Villeneuve'),
        ).thenAnswer((_) async => tPeople);

        await provider.searchMedia('Villeneuve');

        verify(() => mockRepository.searchPeople('Villeneuve')).called(1);
        expect(provider.peopleResults, equals(tPeople));

        provider.clearSearch();
        expect(provider.peopleResults, isEmpty);
      },
    );

    test('searchPeople failure does not fail searchMedia', () async {
      when(
        () => mockRepository.searchMedia(
          any(),
          page: any(named: 'page'),
          genreIds: any(named: 'genreIds'),
          releaseYear: any(named: 'releaseYear'),
          minRating: any(named: 'minRating'),
          originalLanguage: any(named: 'originalLanguage'),
          type: MediaType.movie,
        ),
      ).thenAnswer(
        (_) async => [
          const MediaItem(
            id: 1,
            title: 'Dune',
            overview: '',
            releaseDate: '2021',
          ),
        ],
      );

      when(
        () => mockRepository.searchMedia(
          any(),
          page: any(named: 'page'),
          genreIds: any(named: 'genreIds'),
          releaseYear: any(named: 'releaseYear'),
          minRating: any(named: 'minRating'),
          originalLanguage: any(named: 'originalLanguage'),
          type: MediaType.tv,
        ),
      ).thenAnswer((_) async => []);

      when(
        () => mockRepository.searchPeople(any()),
      ).thenThrow(Exception('TMDB person endpoint timeout'));

      await provider.searchMedia('Villeneuve');

      expect(provider.items, hasLength(1));
      expect(provider.items.first.title, 'Dune');
      expect(provider.peopleResults, isEmpty);
      expect(provider.error, isNull);
    });

    test('searchMedia with active filters does not search people', () async {
      provider.setFilters(type: MediaType.movie);

      when(
        () => mockRepository.searchMedia(
          any(),
          page: any(named: 'page'),
          genreIds: any(named: 'genreIds'),
          releaseYear: any(named: 'releaseYear'),
          minRating: any(named: 'minRating'),
          originalLanguage: any(named: 'originalLanguage'),
          type: any(named: 'type'),
        ),
      ).thenAnswer((_) async => []);

      await provider.searchMedia('Villeneuve');

      verifyNever(() => mockRepository.searchPeople(any()));
      expect(provider.peopleResults, isEmpty);
    });
  });

  group('SearchProvider - Because You Recommendations', () {
    test(
      'fetches recommendations for liked candidate and populates becauseYouData',
      () async {
        when(() => mockRepository.getLikedItems()).thenAnswer(
          (_) async => const [
            LikedItemInfo(tmdbId: 438631, type: MediaType.movie, title: 'Dune'),
          ],
        );

        when(
          () => mockRepository.getRecommendedMedia(438631, MediaType.movie),
        ).thenAnswer(
          (_) async => const [
            MediaItem(id: 1, title: 'Rec 1', overview: '', releaseDate: ''),
            MediaItem(id: 2, title: 'Rec 2', overview: '', releaseDate: ''),
            MediaItem(id: 3, title: 'Rec 3', overview: '', releaseDate: ''),
          ],
        );

        await provider.loadBecauseYouRecommendations();

        expect(provider.becauseYouData, isNotNull);
        expect(provider.becauseYouData!.sourceTitle, 'Dune');
        expect(provider.becauseYouData!.reason, BecauseYouReason.liked);
        expect(provider.becauseYouData!.items.length, 3);
      },
    );

    test(
      'leaves becauseYouData null if fewer than 3 recommendations remain',
      () async {
        when(() => mockRepository.getLikedItems()).thenAnswer(
          (_) async => const [
            LikedItemInfo(tmdbId: 438631, type: MediaType.movie, title: 'Dune'),
          ],
        );

        when(
          () => mockRepository.getRecommendedMedia(438631, MediaType.movie),
        ).thenAnswer(
          (_) async => const [
            MediaItem(id: 1, title: 'Rec 1', overview: '', releaseDate: ''),
            MediaItem(id: 2, title: 'Rec 2', overview: '', releaseDate: ''),
          ],
        );

        await provider.loadBecauseYouRecommendations();

        expect(provider.becauseYouData, isNull);
      },
    );
  });

  group('SearchProvider - Media Details Enrichment', () {
    test(
      'getMediaDetails should fetch extra data (similar, recommended, providers, videos)',
      () async {
        const tItem = MediaItem(
          id: 1,
          title: 'T',
          overview: 'O',
          releaseDate: '2023',
        );
        final tDetails = MediaDetails(
          item: tItem,
          cast: [],
          similar: [],
          recommendations: [],
          watchProviders: {},
          videos: [],
        );

        when(
          () => mockRepository.getMediaDetails(any(), type: any(named: 'type')),
        ).thenAnswer((_) async => tDetails);

        final result = await provider.getMediaDetails(1, MediaType.movie);

        expect(result.similar, isNotNull);
        expect(result.recommendations, isNotNull);
        expect(result.watchProviders, isNotNull);
        expect(result.videos, isNotNull);
      },
    );
  });

  group('SearchProvider - Offline Status', () {
    test('initial state should be online', () {
      expect(provider.isOffline, isFalse);
    });

    test('should set offline to true when network call fails', () async {
      when(
        () => mockRepository.getTrendingMedia(page: any(named: 'page')),
      ).thenThrow(const NetworkException('Connection failed'));

      await provider.searchMedia('');

      expect(provider.isOffline, isTrue);
      expect(provider.errorType, SearchErrorType.offline);
    });
  });

  group('SearchProvider - Search errors', () {
    void stubDiscoverThrows(Object error) {
      when(
        () => mockRepository.getTrendingMedia(page: any(named: 'page')),
      ).thenThrow(error);
    }

    test('should classify errors by exception type', () {
      expect(
        classifySearchError(const ConfigurationException('x')),
        SearchErrorType.missingApiKey,
      );
      expect(
        classifySearchError(const NetworkException('x')),
        SearchErrorType.offline,
      );
      expect(
        classifySearchError(const ServerException('x', 401)),
        SearchErrorType.invalidApiKey,
      );
      expect(
        classifySearchError(const ServerException('x', 503)),
        SearchErrorType.server,
      );
      expect(
        classifySearchError(const ParsingException('x')),
        SearchErrorType.unknown,
      );
    });

    test('should expose missingApiKey without flagging offline', () async {
      stubDiscoverThrows(const ConfigurationException('missing key'));

      await provider.searchMedia('');

      expect(provider.errorType, SearchErrorType.missingApiKey);
      expect(provider.error, contains('Settings'));
      expect(provider.isOffline, isFalse);
      expect(provider.items, isEmpty);
      expect(provider.isLoading, isFalse);
    });

    test('should clear the error on a successful retry', () async {
      stubDiscoverThrows(const ServerException('down', 503));
      await provider.searchMedia('');
      expect(provider.errorType, SearchErrorType.server);

      when(
        () => mockRepository.getTrendingMedia(page: any(named: 'page')),
      ).thenAnswer((_) async => []);
      await provider.searchMedia('');

      expect(provider.errorType, isNull);
      expect(provider.error, isNull);
    });

    test('should not re-fetch next page while it is failing', () async {
      when(
        () => mockRepository.searchMedia(any(), type: any(named: 'type')),
      ).thenAnswer(
        // The movie and the tv call each return their own title.
        (invocation) async => [
          MediaItem(
            id: 1,
            title: 'A',
            overview: '',
            releaseDate: '',
            mediaType:
                invocation.namedArguments[const Symbol('type')] as MediaType,
          ),
        ],
      );
      when(
        () => mockRepository.searchMedia(
          any(),
          page: 2,
          type: any(named: 'type'),
        ),
      ).thenThrow(const NetworkException('offline'));

      await provider.searchMedia('A');
      await provider.fetchNextPage();
      expect(provider.errorType, SearchErrorType.offline);
      expect(provider.items, hasLength(2));

      clearInteractions(mockRepository);
      await provider.fetchNextPage();
      verifyNever(
        () => mockRepository.searchMedia(
          any(),
          page: any(named: 'page'),
          type: any(named: 'type'),
        ),
      );

      // Retry issues the request again (the movie call throws first, so the
      // tv call is never reached).
      await provider.retryNextPage();
      verify(
        () => mockRepository.searchMedia(
          any(),
          page: 2,
          type: any(named: 'type'),
        ),
      ).called(1);
      expect(provider.errorType, SearchErrorType.offline);
    });
  });

  group('SearchProvider - Stale search responses', () {
    MediaItem media(int id) =>
        MediaItem(id: id, title: 'T$id', overview: '', releaseDate: '');

    /// Stubs text `/search` so [slowQuery] resolves through [slow] (movies
    /// and TV share the future, like the two awaited calls of one page) and
    /// every other query resolves immediately: movies return
    /// `[media(fastId)]`, TV returns nothing. People lookups return empty.
    void stubTextSearch({
      String slowQuery = 'du',
      Completer<List<MediaItem>>? slow,
      int fastId = 2,
    }) {
      when(
        () => mockRepository.searchPeople(any()),
      ).thenAnswer((_) async => <PersonSummary>[]);
      when(
        () => mockRepository.searchMedia(
          any(),
          page: any(named: 'page'),
          type: any(named: 'type'),
        ),
      ).thenAnswer((invocation) {
        final query = invocation.positionalArguments[0] as String;
        if (query == slowQuery && slow != null) return slow.future;
        final type =
            invocation.namedArguments[const Symbol('type')] as MediaType;
        return Future.value(
          type == MediaType.movie ? <MediaItem>[media(fastId)] : <MediaItem>[],
        );
      });
    }

    test(
      'should ignore a stale response that lands after a newer search committed',
      () async {
        final slowSearch = Completer<List<MediaItem>>();
        stubTextSearch(slow: slowSearch);

        // The older query is still in flight when the newer one commits.
        final oldSearch = provider.searchMedia('du');
        await provider.searchMedia('dog');

        expect(provider.items.map((item) => item.id), [2]);
        expect(provider.isLoading, isFalse);

        // The stale old response then lands: it must not overwrite the newer
        // results, people, error, loading or pagination state.
        slowSearch.complete(<MediaItem>[media(1)]);
        await oldSearch;

        expect(provider.items.map((item) => item.id), [2]);
        expect(provider.peopleResults, isEmpty);
        expect(provider.error, isNull);
        expect(provider.errorType, isNull);
        expect(provider.isLoading, isFalse);
        expect(provider.hasMore, isTrue);
        expect(provider.currentQuery, 'dog');
      },
    );

    test(
      'should ignore a stale failure instead of surfacing its error',
      () async {
        final slowSearch = Completer<List<MediaItem>>();
        stubTextSearch(slow: slowSearch);

        final oldSearch = provider.searchMedia('du');
        await provider.searchMedia('dog');

        slowSearch.completeError(const NetworkException('timeout'));
        await oldSearch;

        expect(provider.error, isNull);
        expect(provider.errorType, isNull);
        expect(provider.isOffline, isFalse);
        expect(provider.items.map((item) => item.id), [2]);
      },
    );

    test(
      'should not clear the loading flag with a stale response while a newer search is still loading',
      () async {
        final slowOld = Completer<List<MediaItem>>();
        final slowNew = Completer<List<MediaItem>>();
        stubTextSearch(slow: slowOld);
        when(
          () => mockRepository.searchMedia(
            any(),
            page: any(named: 'page'),
            type: any(named: 'type'),
          ),
        ).thenAnswer((invocation) {
          final query = invocation.positionalArguments[0] as String;
          final type =
              invocation.namedArguments[const Symbol('type')] as MediaType;
          if (query == 'du') return slowOld.future;
          return type == MediaType.movie
              ? slowNew.future
              : Future.value(<MediaItem>[]);
        });

        final oldSearch = provider.searchMedia('du');
        final newSearch = provider.searchMedia('dog');
        expect(provider.isLoading, isTrue);

        // The stale older query finishes first: it must leave the newer
        // search's loading flag untouched.
        slowOld.complete(<MediaItem>[media(1)]);
        await oldSearch;
        expect(provider.isLoading, isTrue);
        expect(provider.items, isEmpty);

        slowNew.complete(<MediaItem>[media(2)]);
        await newSearch;
        expect(provider.isLoading, isFalse);
        expect(provider.items.map((item) => item.id), [2]);
      },
    );

    test(
      'should ignore a stale fetchNextPage response (no append, no loading flip)',
      () async {
        when(
          () => mockRepository.searchPeople(any()),
        ).thenAnswer((_) async => <PersonSummary>[]);
        final nextPage = Completer<List<MediaItem>>();
        final newerSearch = Completer<List<MediaItem>>();
        when(
          () => mockRepository.searchMedia(
            any(),
            page: any(named: 'page'),
            type: any(named: 'type'),
          ),
        ).thenAnswer((invocation) {
          final query = invocation.positionalArguments[0] as String;
          final page = invocation.namedArguments[const Symbol('page')] as int;
          final type =
              invocation.namedArguments[const Symbol('type')] as MediaType;
          if (query == 'A' && page == 1) {
            return Future.value(
              type == MediaType.movie ? <MediaItem>[media(1)] : <MediaItem>[],
            );
          }
          if (query == 'A') return nextPage.future;
          return type == MediaType.movie
              ? newerSearch.future
              : Future.value(<MediaItem>[]);
        });

        await provider.searchMedia('A');
        expect(provider.items.map((item) => item.id), [1]);

        final stalePage = provider.fetchNextPage();
        final newSearch = provider.searchMedia('B');

        // The stale page-2 response lands while the newer search is still
        // loading: neither appended nor resets its loading flag.
        nextPage.complete(<MediaItem>[media(99)]);
        await stalePage;
        expect(provider.items.map((item) => item.id), [1]);
        expect(provider.isLoading, isTrue);

        newerSearch.complete(<MediaItem>[media(2)]);
        await newSearch;
        expect(provider.isLoading, isFalse);
        expect(provider.items.map((item) => item.id), [2]);
      },
    );

    test(
      'should not repopulate results from an in-flight search after clearSearch',
      () async {
        final slowSearch = Completer<List<MediaItem>>();
        stubTextSearch(slow: slowSearch);

        final inFlight = provider.searchMedia('du');
        provider.clearSearch();
        expect(provider.items, isEmpty);
        expect(provider.isLoading, isFalse);

        slowSearch.complete(<MediaItem>[media(1)]);
        await inFlight;

        expect(provider.items, isEmpty);
        expect(provider.peopleResults, isEmpty);
        expect(provider.isLoading, isFalse);
        expect(provider.hasMore, isTrue);
        expect(provider.errorType, isNull);
      },
    );

    test(
      'should retry a failed next-page batch from its start page (no gap)',
      () async {
        provider.setFilters(type: MediaType.movie, hideSeen: true);
        MediaItem pageItem(int id) =>
            MediaItem(id: id, title: 'M$id', overview: '', releaseDate: '');

        when(
          () => mockRepository.searchMedia(any(), type: any(named: 'type')),
        ).thenAnswer((_) async => [for (var i = 1; i <= 20; i++) pageItem(i)]);
        when(
          () => mockRepository.searchMedia(
            any(),
            page: 2,
            type: any(named: 'type'),
          ),
        ).thenAnswer((_) async => [pageItem(21), pageItem(22)]);
        when(
          () => mockRepository.searchMedia(
            any(),
            page: 3,
            type: any(named: 'type'),
          ),
        ).thenThrow(const NetworkException('down'));

        await provider.searchMedia('M');
        expect(provider.items, hasLength(20));

        // Page 2 is collected but the batch fails on page 3: nothing must be
        // appended yet, and the cursor returns to the batch start page.
        await provider.fetchNextPage();
        expect(provider.items, hasLength(20));
        expect(provider.errorType, SearchErrorType.offline);
        expect(provider.isLoading, isFalse);

        clearInteractions(mockRepository);
        when(
          () => mockRepository.searchMedia(
            any(),
            page: 2,
            type: any(named: 'type'),
          ),
        ).thenAnswer((_) async => [for (var i = 21; i <= 39; i++) pageItem(i)]);
        when(
          () => mockRepository.searchMedia(
            any(),
            page: 3,
            type: any(named: 'type'),
          ),
        ).thenAnswer((_) async => [for (var i = 40; i <= 58; i++) pageItem(i)]);

        // The retry re-fetches the whole batch from page 2, so no page is
        // skipped: pages 2 and 3 land in order, and their items fill the
        // gap left by the abandoned attempt.
        await provider.retryNextPage();
        verifyInOrder([
          () => mockRepository.searchMedia(
            any(),
            page: 2,
            type: any(named: 'type'),
          ),
          () => mockRepository.searchMedia(
            any(),
            page: 3,
            type: any(named: 'type'),
          ),
        ]);
        expect(provider.errorType, isNull);
        final ids = provider.items.map((item) => item.id).toList()..sort();
        expect(ids, [for (var i = 1; i <= 58; i++) i]);
      },
    );
  });

  group('SearchProvider - Seen Status', () {
    test(
      'should load all seen items and deduplicate episodes for TV counts',
      () async {
        final seenItems = [
          SeenItem(
            tmdbId: 1,
            type: MediaType.movie,
            title: 'M',
            seenDate: DateTime(2023),
          ),
          SeenItem(
            tmdbId: 1,
            type: MediaType.movie,
            title: 'M',
            seenDate: DateTime(2023, 1, 2),
          ),
          SeenItem(
            tmdbId: 2,
            type: MediaType.tv,
            title: 'T',
            seenDate: DateTime(2023),
            seasonNumber: 1,
            episodeNumber: 1,
          ),
          SeenItem(
            tmdbId: 2,
            type: MediaType.tv,
            title: 'T',
            seenDate: DateTime(2023),
            seasonNumber: 1,
            episodeNumber: 1,
          ),
        ];

        when(
          () => mockRepository.getSeenItems(),
        ).thenAnswer((_) async => seenItems);

        await provider.loadAllSeenStatus();

        const movieItem = MediaItem(
          id: 1,
          title: 'M',
          overview: '',
          releaseDate: '',
        );
        const tvItem = MediaItem(
          id: 2,
          title: 'T',
          overview: '',
          releaseDate: '',
          mediaType: MediaType.tv,
        );

        expect(provider.getSeenCount(movieItem), 2);
        expect(provider.getSeenCount(tvItem), 1);
      },
    );
  });

  group('SearchProvider - Language change', () {
    setUp(() {
      when(() => mockRepository.getQuickAddItems()).thenAnswer((_) async => []);
      when(() => mockRepository.fillCache()).thenAnswer((_) async {});
    });

    test('should reload saved titles once the warm-up is done', () async {
      when(
        () => mockRepository.applyLanguageChange(),
      ).thenAnswer((_) async => true);

      await provider.reloadForLanguageChange();

      expect(provider.tmdbLanguageRevision, 1);
      verify(() => mockRepository.fillCache()).called(1);
      verify(() => mockRepository.getSeenItems()).called(2);
    });

    test('should do nothing when the cache language did not change', () async {
      when(
        () => mockRepository.applyLanguageChange(),
      ).thenAnswer((_) async => false);

      await provider.reloadForLanguageChange();

      expect(provider.tmdbLanguageRevision, 0);
      verifyNever(() => mockRepository.fillCache());
      verifyNever(() => mockRepository.getSeenItems());
    });
  });

  group('SearchProvider - Optimistic seen updates (#355)', () {
    const movieItem = MediaItem(
      id: 555,
      title: 'Optimistic Movie',
      overview: '',
      releaseDate: '',
    );
    final seenMovie = SeenItem(
      tmdbId: 555,
      type: MediaType.movie,
      title: 'Optimistic Movie',
      seenDate: DateTime.now(),
    );

    setUp(() {
      when(() => mockRepository.getQuickAddItems()).thenAnswer((_) async => []);
      when(
        () => mockRepository.getInProgressItems(),
      ).thenAnswer((_) async => []);
      when(
        () => mockRepository.getQuickAddOptOuts(),
      ).thenAnswer((_) async => []);
      when(() => mockRepository.getNotifiedItems()).thenAnswer((_) async => []);
      when(() => mockRepository.getSeenDbSize()).thenAnswer((_) async => 0);
      when(
        () => mockRepository.getSeenStatus(555, MediaType.movie),
      ).thenAnswer((_) async => []);
    });

    test(
      'markAsSeen updates _seenItems and _seenCounts immediately before repo call completes',
      () async {
        final completer = Completer<void>();
        when(
          () => mockRepository.markAsSeen(any()),
        ).thenAnswer((_) => completer.future);

        bool notified = false;
        provider.addListener(() {
          if (provider.getSeenCount(movieItem) == 1) {
            notified = true;
          }
        });

        expect(provider.getSeenCount(movieItem), 0);
        expect(provider.seenItems.any((s) => s.tmdbId == 555), isFalse);

        final future = provider.markAsSeen(seenMovie);

        // Immediately updated in memory and notified before completer.complete()
        expect(provider.getSeenCount(movieItem), 1);
        expect(provider.seenItems.any((s) => s.tmdbId == 555), isTrue);
        expect(notified, isTrue);

        when(
          () => mockRepository.getSeenItems(),
        ).thenAnswer((_) async => [_stored(seenMovie, 1)]);
        completer.complete();
        await future;

        expect(provider.getSeenCount(movieItem), 1);
      },
    );

    test(
      'markAsSeen rolls back optimistic state when repo call fails',
      () async {
        when(
          () => mockRepository.markAsSeen(any()),
        ).thenThrow(Exception('DB error'));

        expect(provider.getSeenCount(movieItem), 0);

        expect(() => provider.markAsSeen(seenMovie), throwsA(isA<Exception>()));

        expect(provider.getSeenCount(movieItem), 0);
        expect(provider.seenItems.any((s) => s.tmdbId == 555), isFalse);
      },
    );

    test(
      'markManyAsSeen updates _seenItems and _seenCounts immediately before repo call completes',
      () async {
        final completer = Completer<void>();
        when(
          () => mockRepository.markManyAsSeen(any()),
        ).thenAnswer((_) => completer.future);

        final episodes = [
          SeenItem(
            tmdbId: 888,
            type: MediaType.tv,
            title: 'TV Show',
            seasonNumber: 1,
            episodeNumber: 1,
            seenDate: DateTime.now(),
          ),
          SeenItem(
            tmdbId: 888,
            type: MediaType.tv,
            title: 'TV Show',
            seasonNumber: 1,
            episodeNumber: 2,
            seenDate: DateTime.now(),
          ),
        ];
        const tvItem = MediaItem(
          id: 888,
          title: 'TV Show',
          overview: '',
          releaseDate: '',
          mediaType: MediaType.tv,
        );

        final future = provider.markManyAsSeen(episodes);

        expect(provider.getSeenCount(tvItem), 2);
        expect(provider.seenItems.where((s) => s.tmdbId == 888).length, 2);

        when(() => mockRepository.getSeenItems()).thenAnswer(
          (_) async => [
            for (var i = 0; i < episodes.length; i++)
              _stored(episodes[i], i + 1),
          ],
        );
        completer.complete();
        await future;

        expect(provider.getSeenCount(tvItem), 2);
      },
    );

    test('should swap the optimistic entry for the stored one (id, runtime) '
        'when markAsSeen completes', () async {
      when(() => mockRepository.markAsSeen(any())).thenAnswer((_) async {});
      final stored = _stored(seenMovie, 42, runtime: 110);
      when(
        () => mockRepository.getSeenItems(),
      ).thenAnswer((_) async => [stored]);

      await provider.markAsSeen(seenMovie);

      final entries = provider.seenItems.where((s) => s.tmdbId == 555);
      expect(entries, hasLength(1));
      expect(entries.single.id, 42);
      expect(entries.single.runtime, 110);
      expect(provider.getSeenCount(movieItem), 1);
    });

    test('should keep a viewing still being stored when another one reloads '
        'the history', () async {
      const other = MediaItem(
        id: 556,
        title: 'Other Movie',
        overview: '',
        releaseDate: '',
      );
      final seenOther = SeenItem(
        tmdbId: 556,
        type: MediaType.movie,
        title: 'Other Movie',
        seenDate: DateTime(2026, 1, 2),
      );
      final slowWrite = Completer<void>();
      when(() => mockRepository.markAsSeen(any())).thenAnswer(
        (invocation) =>
            (invocation.positionalArguments.single as SeenItem).tmdbId == 556
            ? slowWrite.future
            : Future.value(),
      );
      // Only the first viewing is stored when it reloads the history.
      when(
        () => mockRepository.getSeenItems(),
      ).thenAnswer((_) async => [_stored(seenMovie, 1)]);

      final pending = provider.markAsSeen(seenOther);
      await provider.markAsSeen(seenMovie);

      expect(provider.getSeenCount(other), 1);
      expect(provider.getSeenCount(movieItem), 1);

      when(
        () => mockRepository.getSeenItems(),
      ).thenAnswer((_) async => [_stored(seenMovie, 1), _stored(seenOther, 2)]);
      slowWrite.complete();
      await pending;

      expect(provider.getSeenCount(other), 1);
      expect(provider.seenItems.singleWhere((s) => s.tmdbId == 556).id, 2);
    });

    test('should list a viewing once when a reload reads it stored before '
        'its own write returns', () async {
      final slowWrite = Completer<void>();
      when(
        () => mockRepository.markAsSeen(any()),
      ).thenAnswer((_) => slowWrite.future);
      when(
        () => mockRepository.getSeenItems(),
      ).thenAnswer((_) async => [_stored(seenMovie, 1)]);

      final pending = provider.markAsSeen(seenMovie);
      // Another reload reads the row already written, the write not yet
      // returned.
      await provider.loadAllSeenStatus();

      expect(provider.seenItems.where((s) => s.tmdbId == 555), hasLength(1));
      expect(provider.getSeenCount(movieItem), 1);

      slowWrite.complete();
      await pending;
      expect(provider.getSeenCount(movieItem), 1);
    });

    test('should swap the optimistic entries for the stored ones when '
        'markManyAsSeen completes', () async {
      when(() => mockRepository.markManyAsSeen(any())).thenAnswer((_) async {});
      final batch = [
        for (final episode in [1, 2])
          SeenItem(
            tmdbId: 888,
            type: MediaType.tv,
            title: 'TV Show',
            seasonNumber: 1,
            episodeNumber: episode,
            seenDate: DateTime(2026, 1, 1, 20, episode),
          ),
      ];
      when(() => mockRepository.getSeenItems()).thenAnswer(
        (_) async => [
          for (final item in batch)
            _stored(item, item.episodeNumber!, runtime: 45),
        ],
      );

      await provider.markManyAsSeen(batch);

      final entries = provider.seenItems.where((s) => s.tmdbId == 888);
      expect(entries.map((s) => s.id), unorderedEquals([1, 2]));
      expect(entries.every((s) => s.runtime == 45), isTrue);
    });

    test(
      'loadSeenStatusForItem returns in-memory items when DB is pending',
      () async {
        final completer = Completer<void>();
        when(
          () => mockRepository.markAsSeen(any()),
        ).thenAnswer((_) => completer.future);
        when(
          () => mockRepository.getSeenStatus(555, MediaType.movie),
        ).thenAnswer((_) async => []);

        final future = provider.markAsSeen(seenMovie);

        final status = await provider.loadSeenStatusForItem(
          555,
          MediaType.movie,
        );
        expect(status, isNotEmpty);
        expect(status.first.tmdbId, 555);

        completer.complete();
        await future;
      },
    );
  });

  group('SearchProvider - Tonight list reloads', () {
    test(
      'should keep the latest tonight items when an older reload finishes last',
      () async {
        const item = MediaItem(
          id: 42,
          title: 'Saga part',
          overview: '',
          releaseDate: '2000-01-01',
        );
        final reads = <Completer<List<MediaItem>>>[];
        when(() => mockRepository.getListMediaItems(any())).thenAnswer((_) {
          final read = Completer<List<MediaItem>>();
          reads.add(read);
          return read.future;
        });
        when(
          () => mockRepository.addAllToList(any(), any()),
        ).thenAnswer((_) async {});

        // Each library notification (one before the write) starts an
        // unawaited reload, and the provider awaits a last one.
        final adding = provider.addAllToList([item], 'watchlist');
        await pumpEventQueue();
        expect(reads.length, greaterThan(1));

        // Newest reads finish first, with the written item; the older ones,
        // which may have read the list before the write, finish last with
        // stale contents.
        var done = false;
        unawaited(adding.then((_) => done = true));
        while (!done) {
          final pending = reads.where((r) => !r.isCompleted).toList();
          for (final read in pending.reversed) {
            read.complete(
              identical(read, pending.last) ? [item] : <MediaItem>[],
            );
          }
          await pumpEventQueue();
        }

        expect(provider.tonightCandidates().map((m) => m.id), [item.id]);
      },
    );
  });

  group('SearchProvider - Startup loads', () {
    test('should load Quick Add items exactly once on startup', () async {
      // #610: `_init` used to load Quick Add twice, once directly and once
      // through `loadAllSeenStatus`. `setUp` cleared the init of the first
      // provider, so only this fresh one counts.
      final fresh = SearchProvider(mockRepository);
      addTearDown(fresh.dispose);

      await untilCalled(() => mockRepository.getQuickAddItems());

      verify(() => mockRepository.getQuickAddItems()).called(1);
    });
  });
}

/// [item] as the database returns it once stored: with its [id] and the
/// [runtime] resolved from TMDB.
SeenItem _stored(SeenItem item, int id, {int? runtime}) => SeenItem(
  id: id,
  tmdbId: item.tmdbId,
  type: item.type,
  title: item.title,
  posterPath: item.posterPath,
  seenDate: item.seenDate,
  seasonNumber: item.seasonNumber,
  episodeNumber: item.episodeNumber,
  runtime: runtime ?? item.runtime,
  genres: item.genres,
);

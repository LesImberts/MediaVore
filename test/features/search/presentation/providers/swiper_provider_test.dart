import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_details.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/domain/entities/seen_item.dart';
import 'package:mediavore/core/widgets/media_kind.dart';
import 'package:mediavore/features/media_details/data/models/swipe_decision_model.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mediavore/features/search/presentation/providers/swiper_provider.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../helpers/mocks.dart';

void main() {
  late MockMediaRepository repo;
  late SwiperProvider provider;

  const movie1 = MediaItem(
    id: 101,
    title: 'Movie 101',
    overview: 'Desc',
    releaseDate: '2023-01-01',
  );

  const movie2 = MediaItem(
    id: 102,
    title: 'Movie 102',
    overview: 'Desc',
    releaseDate: '2023-02-01',
  );

  const movieSagaPart1 = MediaItem(
    id: 201,
    title: 'Saga Part 1',
    overview: 'Part 1',
    releaseDate: '2010-01-01',
    collectionId: 999,
    collectionName: 'Epic Saga',
  );

  const movieSagaPart2 = MediaItem(
    id: 202,
    title: 'Saga Part 2',
    overview: 'Part 2',
    releaseDate: '2015-01-01',
    collectionId: 999,
    collectionName: 'Epic Saga',
  );

  /// Past swipe decisions persisted by earlier sessions, as returned by
  /// [MockMediaRepository.getSwipeDecisions].
  List<SwipeDecisionModel> pastDecisions(Set<int> ids) => [
    for (final id in ids)
      SwipeDecisionModel(
        tmdbId: id,
        title: 'Movie $id',
        decision: 'added',
        decidedAt: DateTime(2024),
      ),
  ];

  setUpAll(() {
    registerFallbackValue(MediaType.movie);
    registerFallbackValue(movie1);
    registerFallbackValue(
      SeenItem(
        tmdbId: 0,
        type: MediaType.movie,
        title: '',
        seenDate: DateTime(2024),
      ),
    );
    registerFallbackValue(<SeenItem>[]);
    registerFallbackValue(
      SwipeDecisionModel(
        tmdbId: 0,
        title: '',
        decision: 'added',
        decidedAt: DateTime.now(),
      ),
    );
  });

  setUp(() {
    repo = MockMediaRepository();

    when(
      () => repo.getSwipeDecisions(),
    ).thenAnswer((_) async => <SwipeDecisionModel>[]);
    when(
      () => repo.discoverMedia(
        type: any(named: 'type'),
        page: any(named: 'page'),
      ),
    ).thenAnswer((_) async => [movie1, movie2, movieSagaPart1]);

    when(
      () => repo.getMediaDetails(101, type: any(named: 'type')),
    ).thenAnswer((_) async => MediaDetails(item: movie1, cast: const []));
    when(
      () => repo.getMediaDetails(102, type: any(named: 'type')),
    ).thenAnswer((_) async => MediaDetails(item: movie2, cast: const []));
    when(() => repo.getMediaDetails(201, type: any(named: 'type'))).thenAnswer(
      (_) async => MediaDetails(
        item: movieSagaPart1,
        cast: const [],
        collection: [movieSagaPart2, movieSagaPart1], // Unsorted to test sort
      ),
    );

    when(() => repo.addToList(any(), any())).thenAnswer((_) async {});
    when(
      () => repo.removeFromList(any(), any(), any()),
    ).thenAnswer((_) async {});
    when(() => repo.markAsSeen(any())).thenAnswer((_) async {});
    when(() => repo.markManyAsSeen(any())).thenAnswer((_) async {});
    when(
      () => repo.removeFromSeen(
        any(),
        any(),
        seasonNumber: any(named: 'seasonNumber'),
        episodeNumber: any(named: 'episodeNumber'),
      ),
    ).thenAnswer((_) async {});
    when(() => repo.recordSwipeDecision(any())).thenAnswer((_) async {});
    when(() => repo.recordSwipeDecisions(any())).thenAnswer((_) async {});
    when(() => repo.undoLastSwipeDecision()).thenAnswer((_) async => null);

    provider = SwiperProvider(repo);
  });

  test(
    'init filters out already decided, already seen, and already in list items',
    () async {
      when(
        () => repo.getSwipeDecisions(),
      ).thenAnswer((_) async => pastDecisions({101}));

      await provider.init(existingListKeys: {'102:movie'}, seenKeys: {});

      // 101 is decided, 102 is already in a list -> only saga 201 should be loaded
      expect(provider.candidates.length, 1);
      expect(provider.candidates.first.item.id, 201);
      expect(provider.candidates.first.isSaga, true);
      // Saga parts should be chronologically sorted (201: 2010, 202: 2015)
      expect(provider.candidates.first.sagaItems.first.id, 201);
      expect(provider.candidates.first.sagaItems.last.id, 202);
    },
  );

  test('swipeRight adds movie to target list and records decision', () async {
    await provider.init();
    expect(provider.candidates.isNotEmpty, true);

    final first = provider.currentCandidate!;
    expect(first.item.id, 101);

    await provider.swipeRight('watchlist');

    verify(() => repo.addToList(movie1, 'watchlist')).called(1);
    verify(
      () => repo.recordSwipeDecision(
        any(
          that: isA<SwipeDecisionModel>()
              .having((d) => d.tmdbId, 'tmdbId', 101)
              .having((d) => d.decision, 'decision', 'added')
              .having((d) => d.targetList, 'targetList', 'watchlist'),
        ),
      ),
    ).called(1);

    expect(provider.sessionAddedCount, 1);
    expect(provider.sessionDiscardedCount, 0);
    expect(provider.currentCandidate?.item.id, 102);
  });

  test('swipeLeft discards movie without adding to list', () async {
    await provider.init();
    expect(provider.currentCandidate?.item.id, 101);

    await provider.swipeLeft();

    verifyNever(() => repo.addToList(any(), any()));
    verify(
      () => repo.recordSwipeDecision(
        any(
          that: isA<SwipeDecisionModel>()
              .having((d) => d.tmdbId, 'tmdbId', 101)
              .having((d) => d.decision, 'decision', 'discarded'),
        ),
      ),
    ).called(1);

    expect(provider.sessionAddedCount, 0);
    expect(provider.sessionDiscardedCount, 1);
    expect(provider.currentCandidate?.item.id, 102);
  });

  test(
    'swipeRight on saga adds all missing saga parts in chronological order',
    () async {
      // Only saga available
      when(
        () => repo.getSwipeDecisions(),
      ).thenAnswer((_) async => pastDecisions({101, 102}));
      await provider.init();

      expect(provider.candidates.length, 1);
      final saga = provider.currentCandidate!;
      expect(saga.isSaga, true);

      await provider.swipeRight('watchlist');

      // Both parts should be added
      verify(() => repo.addToList(movieSagaPart1, 'watchlist')).called(1);
      verify(() => repo.addToList(movieSagaPart2, 'watchlist')).called(1);
      verify(
        () => repo.recordSwipeDecisions(any(that: hasLength(2))),
      ).called(1);

      expect(provider.sessionAddedCount, 1);
      expect(provider.candidates.isEmpty, true);
    },
  );

  test(
    'undoLastDecision reverts an added movie and removes it from target list',
    () async {
      await provider.init();
      await provider.swipeRight('watchlist');

      when(() => repo.undoLastSwipeDecision()).thenAnswer(
        (_) async => SwipeDecisionModel(
          isarId: 1,
          tmdbId: 101,
          title: 'Movie 101',
          decision: 'added',
          decidedAt: DateTime.now(),
          targetList: 'watchlist',
        ),
      );

      expect(provider.canUndo, true);
      final undoResult = await provider.undoLastDecision();

      expect(undoResult, isNotNull);
      expect(undoResult!.restoredCandidate.item.id, 101);
      expect(provider.sessionAddedCount, 0);
      verify(
        () => repo.removeFromList(101, MediaType.movie, 'watchlist'),
      ).called(1);
      expect(provider.currentCandidate?.item.id, 101);
    },
  );

  test(
    'undo of a saga add keeps films that were already in the list',
    () async {
      when(
        () => repo.getSwipeDecisions(),
      ).thenAnswer((_) async => pastDecisions({101, 102}));
      await provider.init(existingListKeys: {'202:movie'});

      final saga = provider.currentCandidate!;
      expect(saga.isSaga, isTrue);
      expect(saga.sagaItems.map((m) => m.id), [201, 202]);

      await provider.swipeRight('watchlist');
      // 202 was already in the list: only 201 is added.
      verify(() => repo.addToList(movieSagaPart1, 'watchlist')).called(1);
      verifyNever(() => repo.addToList(movieSagaPart2, 'watchlist'));

      when(() => repo.undoLastSwipeDecision()).thenAnswer(
        (_) async => SwipeDecisionModel(
          isarId: 1,
          tmdbId: 201,
          title: 'Saga Part 1',
          decision: 'added',
          decidedAt: DateTime.now(),
          targetList: 'watchlist',
          collectionId: 999,
        ),
      );

      await provider.undoLastDecision();

      verify(
        () => repo.removeFromList(201, MediaType.movie, 'watchlist'),
      ).called(1);
      verifyNever(() => repo.removeFromList(202, MediaType.movie, 'watchlist'));
    },
  );

  test('swiping a saga right again after undo adds the film back but not the '
      'one still in the list', () async {
    when(
      () => repo.getSwipeDecisions(),
    ).thenAnswer((_) async => pastDecisions({101, 102}));
    await provider.init(existingListKeys: {'202:movie'});
    await provider.swipeRight('watchlist');

    when(() => repo.undoLastSwipeDecision()).thenAnswer(
      (_) async => SwipeDecisionModel(
        isarId: 1,
        tmdbId: 201,
        title: 'Saga Part 1',
        decision: 'added',
        decidedAt: DateTime.now(),
        targetList: 'watchlist',
        collectionId: 999,
      ),
    );
    await provider.undoLastDecision();

    // The saga card is back first in the deck.
    expect(provider.currentCandidate?.isSaga, isTrue);
    await provider.swipeRight('watchlist');

    // 201 (removed by the undo) is added again, 202 stays untouched.
    verify(() => repo.addToList(movieSagaPart1, 'watchlist')).called(2);
    verifyNever(() => repo.addToList(movieSagaPart2, 'watchlist'));
  });

  test(
    'undo of a saga add still removes every film when none was in the list',
    () async {
      when(
        () => repo.getSwipeDecisions(),
      ).thenAnswer((_) async => pastDecisions({101, 102}));
      await provider.init();
      await provider.swipeRight('watchlist');

      when(() => repo.undoLastSwipeDecision()).thenAnswer(
        (_) async => SwipeDecisionModel(
          isarId: 1,
          tmdbId: 201,
          title: 'Saga Part 1',
          decision: 'added',
          decidedAt: DateTime.now(),
          targetList: 'watchlist',
          collectionId: 999,
        ),
      );

      await provider.undoLastDecision();

      verify(
        () => repo.removeFromList(201, MediaType.movie, 'watchlist'),
      ).called(1);
      verify(
        () => repo.removeFromList(202, MediaType.movie, 'watchlist'),
      ).called(1);
    },
  );

  test('undo of a saga add removes nothing when every saga film was already in '
      'the list', () async {
    const tribute = MediaItem(
      id: 701,
      title: 'Saga Tribute',
      overview: 'Desc',
      releaseDate: '2020-01-01',
      collectionId: 999,
      collectionName: 'Epic Saga',
    );
    when(
      () => repo.discoverMedia(
        type: any(named: 'type'),
        page: any(named: 'page'),
      ),
    ).thenAnswer((_) async => [tribute]);
    when(() => repo.getMediaDetails(701, type: any(named: 'type'))).thenAnswer(
      (_) async => MediaDetails(
        item: tribute,
        cast: const [],
        collection: [movieSagaPart1, movieSagaPart2],
      ),
    );

    await provider.init(existingListKeys: {'201:movie', '202:movie'});
    final saga = provider.currentCandidate!;
    expect(saga.isSaga, isTrue);

    await provider.swipeRight('watchlist');
    verifyNever(() => repo.addToList(any(), any()));

    when(() => repo.undoLastSwipeDecision()).thenAnswer(
      (_) async => SwipeDecisionModel(
        isarId: 1,
        tmdbId: 701,
        title: 'Saga Tribute',
        decision: 'added',
        decidedAt: DateTime.now(),
        targetList: 'watchlist',
        collectionId: 999,
      ),
    );

    await provider.undoLastDecision();

    verifyNever(() => repo.removeFromList(any(), any(), any()));
  });

  test('should keep the rest of a discover page for the next cards instead of '
      'skipping it', () async {
    MediaItem movie(int id) => MediaItem(
      id: id,
      title: 'Movie $id',
      overview: '',
      releaseDate: '2023-01-01',
    );
    when(
      () => repo.discoverMedia(
        // The stub must not match tv discover calls: keep type explicit,
        // even though MediaType.movie is the method's default.
        // ignore: avoid_redundant_argument_values
        type: MediaType.movie,
        page: any(named: 'page'),
      ),
    ).thenAnswer((invocation) async {
      final page = invocation.namedArguments[#page] as int;
      return page <= 2
          ? [for (var i = 1; i <= 3; i++) movie(page * 100 + i)]
          : <MediaItem>[];
    });
    when(
      () => repo.discoverMedia(
        type: MediaType.tv,
        page: any(named: 'page'),
      ),
    ).thenAnswer((_) async => <MediaItem>[]);
    when(
      () => repo.getMediaDetails(any(), type: any(named: 'type')),
    ).thenAnswer(
      (invocation) async => MediaDetails(
        item: movie(invocation.positionalArguments.first as int),
        cast: const [],
      ),
    );

    await provider.init();
    final shown = <int>[];
    while (provider.currentCandidate != null) {
      shown.add(provider.currentCandidate!.item.id);
      await provider.swipeLeft();
    }

    // The first load stops at 4 cards, in the middle of page 2: its last
    // two titles still come next.
    expect(shown, [101, 102, 103, 201, 202, 203]);
  });

  test('should not propose an undone saga twice when a load in flight meets '
      'another of its parts', () async {
    final page2 = Completer<List<MediaItem>>();
    when(
      () => repo.discoverMedia(
        type: any(named: 'type'),
        page: any(named: 'page'),
      ),
    ).thenAnswer((invocation) async {
      final page = invocation.namedArguments[#page] as int;
      if (page == 1) return [movieSagaPart1, movie1, movie2];
      if (page == 2) return page2.future;
      return <MediaItem>[];
    });
    when(() => repo.getMediaDetails(202, type: any(named: 'type'))).thenAnswer(
      (_) async => MediaDetails(
        item: movieSagaPart2,
        cast: const [],
        collection: [movieSagaPart1, movieSagaPart2],
      ),
    );
    when(() => repo.undoLastSwipeDecision()).thenAnswer(
      (_) async => SwipeDecisionModel(
        isarId: 1,
        tmdbId: 201,
        title: 'Saga Part 1',
        decision: 'discarded',
        decidedAt: DateTime.now(),
        collectionId: 999,
      ),
    );

    // The first load holds 3 cards and waits for page 2.
    final loading = provider.init();
    await pumpEventQueue();
    expect(provider.currentCandidate?.collectionId, 999);

    await provider.swipeLeft();
    await provider.undoLastDecision();
    expect(provider.currentCandidate?.collectionId, 999);

    // Page 2 brings the other part of the saga, which is back in the deck.
    page2.complete([movieSagaPart2]);
    await loading;

    expect(
      provider.candidates.where((c) => c.collectionId == 999),
      hasLength(1),
    );
  });

  test('should report no more cards once the page limit is reached', () async {
    await provider.init();

    // Every page repeats the same titles: the deck stops at page 50.
    verify(
      () => repo.discoverMedia(
        type: any(named: 'type'),
        page: any(named: 'page'),
      ),
    ).called(100);
    expect(provider.hasMore, isFalse);
  });

  test('a discover page that fails is requested again on the next load, not '
      'skipped', () async {
    MediaItem seriesCard(int id) => MediaItem(
      id: id,
      title: 'Show $id',
      overview: '',
      releaseDate: '2020-01-01',
      mediaType: MediaType.tv,
    );
    var page2Attempts = 0;
    when(
      () => repo.discoverMedia(
        type: MediaType.tv,
        page: any(named: 'page'),
      ),
    ).thenAnswer((invocation) async {
      final page = invocation.namedArguments[#page] as int;
      // The first page-2 request fails, like a network error would.
      if (page == 2 && page2Attempts++ == 0) {
        throw Exception('offline');
      }
      return switch (page) {
        1 => [seriesCard(501), seriesCard(502)],
        2 => [seriesCard(503), seriesCard(504)],
        _ => <MediaItem>[],
      };
    });
    when(() => repo.getMediaDetails(any(), type: MediaType.tv)).thenAnswer(
      (invocation) async => MediaDetails(
        item: seriesCard(invocation.positionalArguments.first as int),
        cast: const [],
      ),
    );

    await provider.init(filter: MediaKind.series);
    // The first load fills the deck from page 1, then its page-2 fetch fails:
    // the error is swallowed and the two cards already shown stay.
    expect(provider.candidates.map((c) => c.item.id), [501, 502]);

    // Swiping refills the deck: the failed page 2 must be requested again
    // with the same number, never skipped.
    await provider.swipeLeft();
    await pumpEventQueue();

    verify(() => repo.discoverMedia(type: MediaType.tv, page: 2)).called(2);
    expect(provider.candidates.map((c) => c.item.id), contains(503));
  });

  test('a stale in-flight discover neither advances the new deck nor leaks '
      'its titles after a filter change', () async {
    MediaItem movie(int id) => MediaItem(
      id: id,
      title: 'Movie $id',
      overview: '',
      releaseDate: '2023-01-01',
    );
    final stalePage1 = Completer<List<MediaItem>>();
    var moviePage1Calls = 0;
    when(
      () => repo.discoverMedia(
        // The stub must not match tv discover calls: keep type explicit,
        // even though MediaType.movie is the method's default.
        // ignore: avoid_redundant_argument_values
        type: MediaType.movie,
        page: any(named: 'page'),
      ),
    ).thenAnswer((invocation) {
      final page = invocation.namedArguments[#page] as int;
      // The very first movie page-1 call (the "All" load) stays in flight
      // until the test answers it with stale titles.
      if (page == 1 && moviePage1Calls++ == 0) return stalePage1.future;
      return Future.value(switch (page) {
        1 => [movie(401), movie(402)],
        2 => [movie(403), movie(404)],
        3 => [movie(405), movie(406)],
        _ => <MediaItem>[],
      });
    });
    when(
      () => repo.discoverMedia(
        type: MediaType.tv,
        page: any(named: 'page'),
      ),
    ).thenAnswer((_) async => <MediaItem>[]);
    when(
      () => repo.getMediaDetails(any(), type: any(named: 'type')),
    ).thenAnswer(
      (invocation) async => MediaDetails(
        item: movie(invocation.positionalArguments.first as int),
        cast: const [],
      ),
    );

    // Open the swipe in "All": its first movie page is held in flight.
    final initialLoad = provider.init();
    await pumpEventQueue();

    // Switch to "Films" while the old page still waits: the new deck fetches
    // movie pages 1 and 2 for itself.
    await provider.setFilter(MediaKind.movie);
    expect(provider.candidates.map((c) => c.item.id), [401, 402, 403, 404]);

    // The stale "All" page finally answers with unrelated titles.
    stalePage1.complete([movie(901), movie(902)]);
    await initialLoad;
    await pumpEventQueue();

    // Refilling the deck must request page 3 — the stale completion must not
    // have advanced the counter — and must never serve the stale titles.
    await provider.swipeLeft();
    await provider.swipeLeft();
    await pumpEventQueue();
    expect(provider.candidates.map((c) => c.item.id), [403, 404, 405, 406]);
    expect(provider.candidates.map((c) => c.item.id), isNot(contains(901)));
    expect(provider.candidates.map((c) => c.item.id), isNot(contains(902)));

    verify(
      // Strict mocktail matching needs the exact named args.
      // ignore: avoid_redundant_argument_values
      () => repo.discoverMedia(type: MediaType.movie, page: 2),
    ).called(1);
    verify(
      // ignore: avoid_redundant_argument_values
      () => repo.discoverMedia(type: MediaType.movie, page: 3),
    ).called(1);
    verifyNever(
      // ignore: avoid_redundant_argument_values
      () => repo.discoverMedia(type: MediaType.movie, page: 4),
    );
  });

  group('with LibraryProvider', () {
    late LibraryProvider libraryProvider;

    setUp(() {
      when(
        () => repo.getAllListNames(),
      ).thenAnswer((_) async => ['watchlist', 'Favorites']);
      when(() => repo.getListEntries(any())).thenAnswer((_) async => []);
      when(() => repo.getListPreviews(any())).thenAnswer((_) async => []);
      when(() => repo.getWatchlistEntries()).thenAnswer((_) async => []);
      when(() => repo.getLikedEntries()).thenAnswer((_) async => []);
      when(() => repo.getListMediaItems(any())).thenAnswer((_) async => []);
      when(() => repo.addAllToList(any(), any())).thenAnswer((_) async {});
      when(() => repo.getNotifiedItems()).thenAnswer((_) async => []);
      when(
        () => repo.watchNotifiedItems(),
      ).thenAnswer((_) => const Stream.empty());
      when(() => repo.getCacheSize()).thenAnswer((_) async => 0);
      when(() => repo.getSeenDbSize()).thenAnswer((_) async => 0);

      libraryProvider = LibraryProvider(repo);
      provider = SwiperProvider(repo, libraryProvider: libraryProvider);
    });

    test('swipeRight updates LibraryProvider entries immediately', () async {
      await provider.init();
      await provider.swipeRight('watchlist');

      expect(libraryProvider.isItemInList(movie1, 'watchlist'), isTrue);
      expect(
        libraryProvider.getListEntriesCached('watchlist'),
        contains('101:movie'),
      );
    });

    test(
      'swipeRight with saga updates LibraryProvider entries for all parts',
      () async {
        when(
          () => repo.getSwipeDecisions(),
        ).thenAnswer((_) async => pastDecisions({101, 102}));
        await provider.init();
        await provider.swipeRight('watchlist');

        expect(
          libraryProvider.isItemInList(movieSagaPart1, 'watchlist'),
          isTrue,
        );
        expect(
          libraryProvider.isItemInList(movieSagaPart2, 'watchlist'),
          isTrue,
        );
      },
    );

    test(
      'undoLastDecision removes movie from LibraryProvider entries',
      () async {
        await provider.init();
        await provider.swipeRight('watchlist');
        expect(libraryProvider.isItemInList(movie1, 'watchlist'), isTrue);

        when(() => repo.undoLastSwipeDecision()).thenAnswer(
          (_) async => SwipeDecisionModel(
            isarId: 1,
            tmdbId: 101,
            title: 'Movie 101',
            decision: 'added',
            decidedAt: DateTime.now(),
            targetList: 'watchlist',
          ),
        );

        await provider.undoLastDecision();
        expect(libraryProvider.isItemInList(movie1, 'watchlist'), isFalse);
      },
    );

    test(
      'undo of a saga add through LibraryProvider keeps already listed films',
      () async {
        when(
          () => repo.getSwipeDecisions(),
        ).thenAnswer((_) async => pastDecisions({101, 102}));
        await provider.init(existingListKeys: {'202:movie'});
        await provider.swipeRight('watchlist');

        when(() => repo.undoLastSwipeDecision()).thenAnswer(
          (_) async => SwipeDecisionModel(
            isarId: 1,
            tmdbId: 201,
            title: 'Saga Part 1',
            decision: 'added',
            decidedAt: DateTime.now(),
            targetList: 'watchlist',
            collectionId: 999,
          ),
        );

        await provider.undoLastDecision();

        verify(
          () => repo.removeFromList(201, MediaType.movie, 'watchlist'),
        ).called(1);
        verifyNever(
          () => repo.removeFromList(202, MediaType.movie, 'watchlist'),
        );
      },
    );

    test(
      'Swiping right updates SearchProvider tonightCandidates via LibraryProvider',
      () async {
        when(
          () => repo.getListMediaItems('watchlist'),
        ).thenAnswer((_) async => [movie1]);
        when(() => repo.getSeenItems()).thenAnswer((_) async => []);

        final searchProvider = SearchProvider(
          repo,
          libraryProvider: libraryProvider,
        );
        await provider.init();
        await provider.swipeRight('watchlist');

        // Wait a tick for _onLibraryChanged unawaited task
        await Future<void>.delayed(Duration.zero);

        expect(
          searchProvider.tonightCandidates().map((m) => m.id),
          contains(101),
        );
      },
    );
  });

  group('filters', () {
    const comedyFilter = SearchFilters(genreIds: {35});
    const filteredMovie = MediaItem(
      id: 301,
      title: 'Comedy 301',
      overview: 'Funny',
      releaseDate: '2022-05-01',
    );

    setUp(() {
      when(
        () => repo.getMediaDetails(301, type: any(named: 'type')),
      ).thenAnswer((_) async => MediaDetails(item: filteredMovie, cast: []));
    });

    test(
      'should reload deck from page 1 with new filters while preserving session decisions and undo',
      () async {
        await provider.init();
        await provider.swipeRight('watchlist');
        expect(provider.sessionAddedCount, 1);
        expect(provider.canUndo, isTrue);

        when(
          () => repo.discoverMedia(
            type: any(named: 'type'),
            page: any(named: 'page'),
            filters: comedyFilter,
            genresMatchAny: true,
          ),
        ).thenAnswer((_) async => [movie1, filteredMovie]);

        await provider.setFilters(comedyFilter);

        expect(provider.filters, comedyFilter);
        // movie1 (101) was already decided in this session, so only 301 appears
        expect(provider.candidates.map((c) => c.item.id), [301]);
        expect(provider.sessionAddedCount, 1);
        expect(provider.canUndo, isTrue);

        verify(
          () => repo.discoverMedia(filters: comedyFilter, genresMatchAny: true),
        ).called(1);
      },
    );

    test(
      'should ignore stale cards from a slow in-flight request after setFilters',
      () async {
        final slowOldCompleter = Completer<List<MediaItem>>();
        const actionFilter = SearchFilters(genreIds: {28});

        when(
          () => repo.discoverMedia(
            type: any(named: 'type'),
            page: any(named: 'page'),
            filters: actionFilter,
            genresMatchAny: true,
          ),
        ).thenAnswer((_) => slowOldCompleter.future);

        when(
          () => repo.discoverMedia(
            type: any(named: 'type'),
            page: any(named: 'page'),
            filters: comedyFilter,
            genresMatchAny: true,
          ),
        ).thenAnswer((_) async => [filteredMovie]);

        // Start loading with actionFilter (slow)
        final firstLoad = provider.setFilters(actionFilter);
        await Future<void>.delayed(Duration.zero);

        // Immediately switch to comedyFilter before slow request completes
        await provider.setFilters(comedyFilter);
        expect(provider.candidates.map((c) => c.item.id), [301]);

        // Now complete the slow request with stale movie2
        slowOldCompleter.complete([movie2]);
        await firstLoad;

        // Deck must still only contain filteredMovie (301), not stale movie2
        expect(provider.candidates.map((c) => c.item.id), [301]);
      },
    );

    test(
      'should not reload when setFilters receives identical filters',
      () async {
        await provider.init();
        clearInteractions(repo);

        await provider.setFilters(const SearchFilters());

        verifyNever(
          () => repo.discoverMedia(
            type: any(named: 'type'),
            page: any(named: 'page'),
            filters: any(named: 'filters'),
            genresMatchAny: any(named: 'genresMatchAny'),
          ),
        );
      },
    );
    test(
      'should keep past decisions out of the deck when setFilters runs during init',
      () async {
        final decidedCompleter = Completer<List<SwipeDecisionModel>>();
        when(
          () => repo.getSwipeDecisions(),
        ).thenAnswer((_) => decidedCompleter.future);
        when(
          () => repo.discoverMedia(
            type: any(named: 'type'),
            page: any(named: 'page'),
            filters: comedyFilter,
            genresMatchAny: true,
          ),
        ).thenAnswer((_) async => [movie1, filteredMovie]);

        final initFuture = provider.init();
        await Future<void>.delayed(Duration.zero);

        // The user changes a filter while init still reads past decisions.
        final filtersFuture = provider.setFilters(comedyFilter);
        decidedCompleter.complete(pastDecisions({101}));
        await Future.wait([initFuture, filtersFuture]);

        expect(provider.filters, comedyFilter);
        expect(provider.isLoading, isFalse);
        // 101 was decided in an earlier session: it must not come back.
        expect(provider.candidates.map((c) => c.item.id), [301]);
      },
    );
  });

  group('swipeSeen', () {
    test(
      'should advance candidate immediately and persist seen viewing and decision',
      () async {
        final markCompleter = Completer<void>();
        when(
          () => repo.markAsSeen(any()),
        ).thenAnswer((_) => markCompleter.future);

        await provider.init();
        expect(provider.currentCandidate?.item.id, 101);

        final customDate = DateTime(2024, 5, 10, 20, 30);
        final future = provider.swipeSeen(seenDate: customDate);

        // Observable order: card advances and session counter increments before
        // persistence finishes.
        expect(provider.currentCandidate?.item.id, 102);
        expect(provider.sessionSeenCount, 1);
        expect(provider.canUndo, isTrue);

        markCompleter.complete();
        await future;

        verify(
          () => repo.markAsSeen(
            any(
              that: isA<SeenItem>()
                  .having((s) => s.tmdbId, 'tmdbId', 101)
                  .having((s) => s.type, 'type', MediaType.movie)
                  .having((s) => s.seenDate, 'seenDate', customDate),
            ),
          ),
        ).called(1);
        verify(
          () => repo.recordSwipeDecision(
            any(
              that: isA<SwipeDecisionModel>()
                  .having((d) => d.tmdbId, 'tmdbId', 101)
                  .having((d) => d.decision, 'decision', 'seen'),
            ),
          ),
        ).called(1);
      },
    );

    test(
      'should mark all unseen saga parts as seen and skip already seen ones',
      () async {
        when(
          () => repo.getSwipeDecisions(),
        ).thenAnswer((_) async => pastDecisions({101, 102}));
        await provider.init(seenKeys: {'202:movie'});

        expect(provider.currentCandidate?.isSaga, isTrue);

        await provider.swipeSeen();

        verify(
          () => repo.markAsSeen(
            any(that: isA<SeenItem>().having((s) => s.tmdbId, 'tmdbId', 201)),
          ),
        ).called(1);
        verifyNever(() => repo.markManyAsSeen(any()));
        verify(
          () => repo.recordSwipeDecisions(any(that: hasLength(2))),
        ).called(1);
        expect(provider.sessionSeenCount, 1);
        expect(provider.candidates, isEmpty);
      },
    );

    test(
      'should mark all parts of an unseen saga via markManyAsSeen',
      () async {
        when(
          () => repo.getSwipeDecisions(),
        ).thenAnswer((_) async => pastDecisions({101, 102}));
        await provider.init();

        await provider.swipeSeen();

        verify(
          () => repo.markManyAsSeen(
            any(
              that: isA<List<SeenItem>>()
                  .having((l) => l.length, 'length', 2)
                  .having((l) => l.map((s) => s.tmdbId).toList(), 'ids', [
                    201,
                    202,
                  ]),
            ),
          ),
        ).called(1);
        verify(
          () => repo.recordSwipeDecisions(any(that: hasLength(2))),
        ).called(1);
        expect(provider.sessionSeenCount, 1);
      },
    );

    test(
      'should revert seen movie on undoLastDecision and remove viewing',
      () async {
        await provider.init();
        await provider.swipeSeen();
        expect(provider.currentCandidate?.item.id, 102);

        when(() => repo.undoLastSwipeDecision()).thenAnswer(
          (_) async => SwipeDecisionModel(
            isarId: 1,
            tmdbId: 101,
            title: 'Movie 101',
            decision: 'seen',
            decidedAt: DateTime.now(),
          ),
        );

        final undoResult = await provider.undoLastDecision();

        expect(undoResult, isNotNull);
        expect(undoResult!.decision, 'seen');
        expect(undoResult.restoredCandidate.item.id, 101);
        expect(provider.sessionSeenCount, 0);
        expect(provider.currentCandidate?.item.id, 101);
        verify(() => repo.removeFromSeen(101, MediaType.movie)).called(1);
      },
    );

    test(
      'should revert only newly marked saga parts on undoLastDecision',
      () async {
        when(
          () => repo.getSwipeDecisions(),
        ).thenAnswer((_) async => pastDecisions({101, 102}));
        await provider.init(seenKeys: {'202:movie'});
        await provider.swipeSeen();

        when(() => repo.undoLastSwipeDecision()).thenAnswer(
          (_) async => SwipeDecisionModel(
            isarId: 1,
            tmdbId: 201,
            title: 'Saga Part 1',
            decision: 'seen',
            decidedAt: DateTime.now(),
            collectionId: 999,
          ),
        );

        await provider.undoLastDecision();

        verify(() => repo.removeFromSeen(201, MediaType.movie)).called(1);
        verifyNever(() => repo.removeFromSeen(202, MediaType.movie));
        expect(provider.sessionSeenCount, 0);
        expect(provider.currentCandidate?.collectionId, 999);
      },
    );

    test(
      'should update SearchProvider seenItems immediately and revert on undo',
      () async {
        when(
          () => repo.getAllListNames(),
        ).thenAnswer((_) async => ['watchlist']);
        when(() => repo.getListEntries(any())).thenAnswer((_) async => []);
        when(() => repo.getListPreviews(any())).thenAnswer((_) async => []);
        when(() => repo.getWatchlistEntries()).thenAnswer((_) async => []);
        when(() => repo.getLikedEntries()).thenAnswer((_) async => []);
        when(() => repo.getSeenItems()).thenAnswer((_) async => []);
        when(() => repo.getNotifiedItems()).thenAnswer((_) async => []);
        when(
          () => repo.watchNotifiedItems(),
        ).thenAnswer((_) => const Stream.empty());
        when(() => repo.getQuickAddItems()).thenAnswer((_) async => []);
        when(() => repo.getCacheSize()).thenAnswer((_) async => 0);
        when(() => repo.getSeenDbSize()).thenAnswer((_) async => 0);

        final searchProvider = SearchProvider(repo);
        provider = SwiperProvider(repo, searchProvider: searchProvider);

        await provider.init();
        await provider.swipeSeen();

        verify(() => repo.markAsSeen(any())).called(1);

        when(() => repo.undoLastSwipeDecision()).thenAnswer(
          (_) async => SwipeDecisionModel(
            isarId: 1,
            tmdbId: 101,
            title: 'Movie 101',
            decision: 'seen',
            decidedAt: DateTime.now(),
          ),
        );

        await provider.undoLastDecision();
        verify(() => repo.removeFromSeen(101, MediaType.movie)).called(1);
        expect(searchProvider.seenItems, isEmpty);
      },
    );
  });

  group('series', () {
    late MediaItem show1;
    late MediaItem show2;

    setUp(() {
      show1 = const MediaItem(
        id: 501,
        title: 'Show 501',
        overview: 'First series.',
        releaseDate: '2020-01-01',
        mediaType: MediaType.tv,
        // An episode runtime must not leak into the series-level seen record.
        runtime: 42,
      );
      show2 = const MediaItem(
        id: 502,
        title: 'Show 502',
        overview: 'Second series.',
        releaseDate: '2021-01-01',
        mediaType: MediaType.tv,
      );

      when(
        () => repo.discoverMedia(
          type: MediaType.tv,
          page: any(named: 'page'),
        ),
      ).thenAnswer((invocation) async {
        final page = invocation.namedArguments[#page] as int;
        return page == 1 ? [show1, show2] : <MediaItem>[];
      });
      when(
        () => repo.getMediaDetails(501, type: MediaType.tv),
      ).thenAnswer((_) async => MediaDetails(item: show1, cast: const []));
      when(
        () => repo.getMediaDetails(502, type: MediaType.tv),
      ).thenAnswer((_) async => MediaDetails(item: show2, cast: const []));
    });

    test(
      'probes that a tv-only discover page offers the item as a series',
      () async {
        // Movie discover is empty: the only source of cards is the tv queue.
        when(
          () => repo.discoverMedia(
            // The stub must not match tv discover calls: keep type explicit,
            // even though MediaType.movie is the method's default.
            // ignore: avoid_redundant_argument_values
            type: MediaType.movie,
            page: any(named: 'page'),
          ),
        ).thenAnswer((_) async => <MediaItem>[]);

        await provider.init();

        expect(provider.candidates, isNotEmpty);
        expect(provider.currentCandidate?.item.id, 501);
        expect(provider.currentCandidate?.item.mediaType, MediaType.tv);
        // Strict mocktail matching needs the exact named args.
        verify(
          () => repo.discoverMedia(
            type: MediaType.tv,
            // ignore: avoid_redundant_argument_values
            page: 1,
          ),
        ).called(1);
        verify(() => repo.getMediaDetails(501, type: MediaType.tv)).called(1);
      },
    );

    test('P6a series filter fetches and adds a series', () async {
      MediaItem m(int id, {MediaType t = MediaType.movie}) => MediaItem(
        id: id,
        title: 'Item $id',
        overview: '',
        releaseDate: '2024-01-01',
        mediaType: t,
      );
      when(
        () => repo.discoverMedia(
          type: any(named: 'type'),
          page: any(named: 'page'),
        ),
      ).thenAnswer(
        (i) async =>
            i.namedArguments[#page] == 1 &&
                i.namedArguments[#type] == MediaType.tv
            ? [m(10, t: MediaType.tv)]
            : <MediaItem>[],
      );
      when(() => repo.getMediaDetails(10, type: any(named: 'type'))).thenAnswer(
        (i) async => MediaDetails(
          item: m(
            10,
            t: (i.namedArguments[#type] as MediaType?) ?? MediaType.movie,
          ),
          cast: const [],
        ),
      );

      final p = SwiperProvider(repo);
      await p.init(filter: MediaKind.series);

      expect(p.currentCandidate!.item.mediaType, MediaType.tv);
    });

    test('a past decision typed movie never hides the series with the same id, '
        'a tv one does', () async {
      // An earlier session decided movie 501: series 501 must stay in the
      // deck because the typed keys differ.
      when(
        () => repo.getSwipeDecisions(),
      ).thenAnswer((_) async => pastDecisions({501}));
      await provider.init(filter: MediaKind.series);
      expect(provider.candidates.map((c) => c.item.id), contains(501));

      // A tv-typed decision for 501 hides it.
      when(() => repo.getSwipeDecisions()).thenAnswer(
        (_) async => [
          SwipeDecisionModel(
            tmdbId: 501,
            title: 'Show 501',
            decision: 'added',
            decidedAt: DateTime(2024),
            targetList: 'watchlist',
            mediaType: 'tv',
          ),
        ],
      );
      await provider.init(filter: MediaKind.series);
      expect(provider.candidates.map((c) => c.item.id), isNot(contains(501)));
    });

    test(
      'a past decision with an unknown media type does not break init',
      () async {
        // "miniseries" is not a MediaType name: loading it must not throw and
        // must not hide the series with that id.
        when(() => repo.getSwipeDecisions()).thenAnswer(
          (_) async => [
            SwipeDecisionModel(
              tmdbId: 501,
              title: 'Show 501',
              decision: 'added',
              decidedAt: DateTime(2024),
              targetList: 'watchlist',
              mediaType: 'miniseries',
            ),
          ],
        );

        await provider.init(filter: MediaKind.series);

        expect(provider.candidates.map((c) => c.item.id), contains(501));
      },
    );

    test('undo falls back to movie for an unknown stored media type', () async {
      await provider.init(filter: MediaKind.series);
      await provider.swipeRight('watchlist');

      when(() => repo.undoLastSwipeDecision()).thenAnswer(
        (_) async => SwipeDecisionModel(
          isarId: 1,
          tmdbId: 501,
          title: 'Show 501',
          decision: 'added',
          decidedAt: DateTime.now(),
          targetList: 'watchlist',
          mediaType: 'miniseries',
        ),
      );

      final undoResult = await provider.undoLastDecision();

      expect(undoResult, isNotNull);
      // Unknown stored types fall back to movie, so the undo still removes
      // the title from its list instead of crashing.
      verify(
        () => repo.removeFromList(501, MediaType.movie, 'watchlist'),
      ).called(1);
      expect(provider.currentCandidate?.item.id, 501);
    });

    test('list and seen keys are typed: a movie key for id 501 leaves the '
        'series in the deck, the tv key removes it', () async {
      await provider.init(
        filter: MediaKind.series,
        existingListKeys: {'501:movie'},
        seenKeys: {'501:movie'},
      );
      expect(provider.candidates.map((c) => c.item.id), contains(501));

      await provider.init(
        filter: MediaKind.series,
        existingListKeys: {'501:tv'},
        seenKeys: {'501:tv'},
      );
      expect(provider.candidates.map((c) => c.item.id), isNot(contains(501)));
    });

    test('loads a series from the tv discover as a tv card', () async {
      await provider.init(filter: MediaKind.series);

      expect(provider.candidates, isNotEmpty);
      expect(provider.candidates.first.item.id, 501);
      expect(provider.candidates.first.item.mediaType, MediaType.tv);
      expect(provider.candidates.first.isSaga, isFalse);
      // Strict mocktail matching needs the exact named args.
      verify(
        () => repo.discoverMedia(
          type: MediaType.tv,
          // ignore: avoid_redundant_argument_values
          page: 1,
        ),
      ).called(1);
      verify(() => repo.getMediaDetails(501, type: MediaType.tv)).called(1);
    });

    test(
      'swipeRight adds a series with its tv type to the target list',
      () async {
        await provider.init(filter: MediaKind.series);
        expect(provider.currentCandidate?.item.id, 501);

        await provider.swipeRight('watchlist');

        verify(() => repo.addToList(show1, 'watchlist')).called(1);
        verify(
          () => repo.recordSwipeDecision(
            any(
              that: isA<SwipeDecisionModel>()
                  .having((d) => d.tmdbId, 'tmdbId', 501)
                  .having((d) => d.decision, 'decision', 'added')
                  .having((d) => d.targetList, 'targetList', 'watchlist')
                  .having((d) => d.mediaType, 'mediaType', 'tv'),
            ),
          ),
        ).called(1);
        expect(provider.sessionAddedCount, 1);
        expect(provider.currentCandidate?.item.id, 502);
      },
    );

    test('swipeLeft discards a series and records its tv type', () async {
      await provider.init(filter: MediaKind.series);
      expect(provider.currentCandidate?.item.id, 501);

      await provider.swipeLeft();

      verifyNever(() => repo.addToList(any(), any()));
      verify(
        () => repo.recordSwipeDecision(
          any(
            that: isA<SwipeDecisionModel>()
                .having((d) => d.tmdbId, 'tmdbId', 501)
                .having((d) => d.decision, 'decision', 'discarded')
                .having((d) => d.mediaType, 'mediaType', 'tv'),
          ),
        ),
      ).called(1);
      expect(provider.sessionDiscardedCount, 1);
      expect(provider.currentCandidate?.item.id, 502);
    });

    test(
      'swipeSeen marks a series as seen at its top level with tv type',
      () async {
        await provider.init(filter: MediaKind.series);
        expect(provider.currentCandidate?.item.id, 501);

        await provider.swipeSeen();

        verify(
          () => repo.markAsSeen(
            any(
              that: isA<SeenItem>()
                  .having((s) => s.tmdbId, 'tmdbId', 501)
                  .having((s) => s.type, 'type', MediaType.tv)
                  .having((s) => s.seasonNumber, 'seasonNumber', isNull)
                  .having((s) => s.episodeNumber, 'episodeNumber', isNull)
                  // An episode runtime must not leak into the series-level
                  // record, unlike a movie's own runtime.
                  .having((s) => s.runtime, 'runtime', isNull),
            ),
          ),
        ).called(1);
        verify(
          () => repo.recordSwipeDecision(
            any(
              that: isA<SwipeDecisionModel>()
                  .having((d) => d.tmdbId, 'tmdbId', 501)
                  .having((d) => d.decision, 'decision', 'seen')
                  .having((d) => d.mediaType, 'mediaType', 'tv'),
            ),
          ),
        ).called(1);
        expect(provider.sessionSeenCount, 1);
        expect(provider.currentCandidate?.item.id, 502);
      },
    );

    test(
      'undoLastDecision after swipeSeen removes the series watching by tv type',
      () async {
        await provider.init(filter: MediaKind.series);
        await provider.swipeSeen();
        expect(provider.currentCandidate?.item.id, 502);

        when(() => repo.undoLastSwipeDecision()).thenAnswer(
          (_) async => SwipeDecisionModel(
            isarId: 1,
            tmdbId: 501,
            title: 'Show 501',
            decision: 'seen',
            decidedAt: DateTime.now(),
            mediaType: 'tv',
          ),
        );

        final undoResult = await provider.undoLastDecision();

        expect(undoResult, isNotNull);
        expect(undoResult!.decision, 'seen');
        expect(undoResult.restoredCandidate.item.id, 501);
        expect(undoResult.restoredCandidate.item.mediaType, MediaType.tv);
        expect(provider.sessionSeenCount, 0);
        expect(provider.currentCandidate?.item.id, 501);
        verify(() => repo.removeFromSeen(501, MediaType.tv)).called(1);
        // The series was marked as seen with its tv type: never as a movie.
        verifyNever(() => repo.removeFromSeen(501, MediaType.movie));
      },
    );

    test(
      'undoLastDecision removes an added series from its list by tv type and '
      'restores the card',
      () async {
        await provider.init(filter: MediaKind.series);
        await provider.swipeRight('watchlist');
        expect(provider.canUndo, isTrue);

        when(() => repo.undoLastSwipeDecision()).thenAnswer(
          (_) async => SwipeDecisionModel(
            isarId: 1,
            tmdbId: 501,
            title: 'Show 501',
            decision: 'added',
            decidedAt: DateTime.now(),
            targetList: 'watchlist',
            mediaType: 'tv',
          ),
        );

        final undoResult = await provider.undoLastDecision();

        expect(undoResult, isNotNull);
        expect(undoResult!.restoredCandidate.item.id, 501);
        expect(undoResult.restoredCandidate.item.mediaType, MediaType.tv);
        expect(provider.sessionAddedCount, 0);
        verify(
          () => repo.removeFromList(501, MediaType.tv, 'watchlist'),
        ).called(1);
        // The series was added with its tv type: undo must never try a movie.
        verifyNever(() => repo.removeFromList(501, MediaType.movie, any()));
        expect(provider.currentCandidate?.item.id, 501);
      },
    );

    test('in All, the deck interleaves one movie and one series', () async {
      when(
        () => repo.discoverMedia(
          // The stub must not match tv discover calls: keep type explicit,
          // even though MediaType.movie is the method's default.
          // ignore: avoid_redundant_argument_values
          type: MediaType.movie,
          page: any(named: 'page'),
        ),
      ).thenAnswer((invocation) async {
        final page = invocation.namedArguments[#page] as int;
        return page == 1 ? [movie1] : <MediaItem>[];
      });

      await provider.init();

      // _nextFromTv toggles before each pick: series, movie, series.
      expect(provider.candidates.map((c) => c.item.mediaType).toList(), [
        MediaType.tv,
        MediaType.movie,
        MediaType.tv,
      ]);
      expect(provider.candidates.map((c) => c.item.id).toList(), [
        501,
        101,
        502,
      ]);
    });

    test('in All, an exhausted tv discover keeps the deck on movie pages and '
        'hasMore stays true until they run out too', () async {
      MediaItem movieCard(int id) => MediaItem(
        id: id,
        title: 'Movie $id',
        overview: '',
        releaseDate: '2023-01-01',
      );
      when(
        () => repo.discoverMedia(
          type: MediaType.tv,
          page: any(named: 'page'),
        ),
      ).thenAnswer((_) async => <MediaItem>[]);
      when(
        () => repo.discoverMedia(
          // The stub must not match tv discover calls: keep type explicit,
          // even though MediaType.movie is the method's default.
          // ignore: avoid_redundant_argument_values
          type: MediaType.movie,
          page: any(named: 'page'),
        ),
      ).thenAnswer((invocation) async {
        final page = invocation.namedArguments[#page] as int;
        return page <= 3
            ? [movieCard(100 + 2 * page - 1), movieCard(100 + 2 * page)]
            : <MediaItem>[];
      });
      when(
        () => repo.getMediaDetails(any(), type: any(named: 'type')),
      ).thenAnswer(
        (invocation) async => MediaDetails(
          item: movieCard(invocation.positionalArguments.first as int),
          cast: const [],
        ),
      );

      await provider.init();

      // Tv discover returns nothing, yet the "All" deck must not end: it
      // fills with movies and hasMore stays true while movie pages remain.
      expect(provider.candidates, isNotEmpty);
      expect(
        provider.candidates.every((c) => c.item.mediaType == MediaType.movie),
        isTrue,
      );
      expect(provider.hasMore, isTrue);

      final seen = <int>[];
      while (provider.currentCandidate != null) {
        seen.add(provider.currentCandidate!.item.id);
        await provider.swipeLeft();
      }

      // Two movies from each of the three movie pages were offered: the deck
      // kept refilling long after the tv pages ran empty.
      expect(seen, [101, 102, 103, 104, 105, 106]);

      // The last refill of the drain can still be in flight: settle it, then
      // both kinds are exhausted and the deck reports no more cards.
      await pumpEventQueue();
      expect(provider.hasMore, isFalse);
    });

    test(
      'in All, an exhausted movie discover keeps the deck on series pages and '
      'hasMore stays true until they run out too',
      () async {
        MediaItem seriesCard(int id) => MediaItem(
          id: id,
          title: 'Show $id',
          overview: '',
          releaseDate: '2020-01-01',
          mediaType: MediaType.tv,
        );
        when(
          () => repo.discoverMedia(
            // The stub must not match tv discover calls: keep type explicit,
            // even though MediaType.movie is the method's default.
            // ignore: avoid_redundant_argument_values
            type: MediaType.movie,
            page: any(named: 'page'),
          ),
        ).thenAnswer((_) async => <MediaItem>[]);
        when(
          () => repo.discoverMedia(
            type: MediaType.tv,
            page: any(named: 'page'),
          ),
        ).thenAnswer((invocation) async {
          final page = invocation.namedArguments[#page] as int;
          return page <= 3
              ? [seriesCard(500 + 2 * page - 1), seriesCard(500 + 2 * page)]
              : <MediaItem>[];
        });
        when(
          () => repo.getMediaDetails(any(), type: any(named: 'type')),
        ).thenAnswer(
          (invocation) async => MediaDetails(
            item: seriesCard(invocation.positionalArguments.first as int),
            cast: const [],
          ),
        );

        await provider.init();

        // The empty movie discover must not end the "All" deck: it fills with
        // series and keeps hasMore true while tv pages remain.
        expect(provider.candidates, isNotEmpty);
        expect(
          provider.candidates.every((c) => c.item.mediaType == MediaType.tv),
          isTrue,
        );
        expect(provider.hasMore, isTrue);

        final seen = <int>[];
        while (provider.currentCandidate != null) {
          expect(provider.currentCandidate!.item.mediaType, MediaType.tv);
          seen.add(provider.currentCandidate!.item.id);
          await provider.swipeLeft();
        }

        // Two series from each of the three tv pages were offered: the deck
        // kept refilling long after the movie pages ran empty.
        expect(seen, [501, 502, 503, 504, 505, 506]);

        // The last refill of the drain can still be in flight: settle it, then
        // both kinds are exhausted and the deck reports no more cards.
        await pumpEventQueue();
        expect(provider.hasMore, isFalse);
      },
    );
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/di/injection.dart';
import 'package:mediavore/core/domain/entities/actor_details.dart';
import 'package:mediavore/core/domain/entities/cast_member.dart';
import 'package:mediavore/core/domain/entities/crew_member.dart';
import 'package:mediavore/core/domain/entities/media_details.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/domain/entities/seen_item.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/features/books/domain/entities/source_book_link.dart';
import 'package:mediavore/features/books/domain/repositories/adaptation_repository.dart';
import 'package:mediavore/features/media_details/presentation/pages/media_detail_page.dart';
import 'package:mediavore/features/media_details/presentation/pages/person_page.dart';
import 'package:mediavore/features/media_details/presentation/widgets/detail/media_detail_saga.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mediavore/features/settings/presentation/providers/settings_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import '../../../../helpers/mocks.dart';

void main() {
  late MockMediaRepository mockMediaRepository;
  late MockSharedPreferences mockSharedPreferences;
  late SearchProvider searchProvider;
  late SettingsProvider settingsProvider;

  setUpAll(() {
    registerFallbackValue(MediaType.movie);
    registerFallbackValue(FakeMediaItem());
    registerFallbackValue(
      SeenItem(
        tmdbId: 0,
        type: MediaType.tv,
        title: '',
        seenDate: DateTime(2000),
      ),
    );
  });

  setUp(() {
    mockMediaRepository = MockMediaRepository();
    mockSharedPreferences = MockSharedPreferences();

    // Default mocks for SharedPreferences (used by SettingsProvider)
    when(() => mockSharedPreferences.getInt(any())).thenReturn(null);
    when(() => mockSharedPreferences.getDouble(any())).thenReturn(null);
    when(() => mockSharedPreferences.getBool(any())).thenReturn(null);

    // Default mocks for SearchProvider init
    when(
      () => mockMediaRepository.getAllListNames(),
    ).thenAnswer((_) async => ['watchlist']);
    when(
      () => mockMediaRepository.getListEntries(any()),
    ).thenAnswer((_) async => []);
    when(() => mockMediaRepository.getCacheSize()).thenAnswer((_) async => 0);
    when(() => mockMediaRepository.getSeenDbSize()).thenAnswer((_) async => 0);
    when(() => mockMediaRepository.getSeenItems()).thenAnswer((_) async => []);
    when(
      () => mockMediaRepository.getWatchlistEntries(),
    ).thenAnswer((_) async => []);
    when(
      () => mockMediaRepository.getLikedEntries(),
    ).thenAnswer((_) async => []);
    when(
      () => mockMediaRepository.getNotifiedItems(),
    ).thenAnswer((_) async => []);

    searchProvider = SearchProvider(mockMediaRepository);
    settingsProvider = SettingsProvider(
      mockSharedPreferences,
      FakeTmdbCredentialStore(),
    );

    if (locator.isRegistered<MediaRepository>()) {
      locator.unregister<MediaRepository>();
    }
    locator.registerLazySingleton<MediaRepository>(() => mockMediaRepository);

    // Default mocks for UI components
    when(
      () => mockMediaRepository.getSeenStatus(any(), any()),
    ).thenAnswer((_) async => []);
    when(
      () => mockMediaRepository.getListPreviews(any()),
    ).thenAnswer((_) async => []);
    when(
      () => mockMediaRepository.getListPreviews(
        any(),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((_) async => []);
  });

  tearDown(locator.reset);

  const tItem = MediaItem(
    id: 1,
    title: 'Inception',
    posterPath: '/poster.jpg',
    releaseDate: '2010-07-16',
    overview: 'A mind-bending thriller',
  );

  final tCast = [
    const CastMember(
      id: 1,
      name: 'Leonardo DiCaprio',
      character: 'Cobb',
      profilePath: '/leo.jpg',
    ),
  ];

  const tDirector = CrewMember(
    id: 42,
    name: 'Christopher Nolan',
    job: 'Director',
  );

  final tMediaDetails = MediaDetails(
    item: tItem,
    cast: tCast,
    director: tDirector,
  );

  Widget createWidgetUnderTest({
    MediaItem? item,
    AdaptationRepository? adaptationRepository,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SearchProvider>.value(value: searchProvider),
        ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
      ],
      child: MaterialApp(
        theme: const DefaultLightPalette().toThemeData(),
        home: MediaDetailPage(
          item: item ?? tItem,
          adaptationRepository: adaptationRepository,
        ),
      ),
    );
  }

  group('MediaDetailPage', () {
    testWidgets('displays media details when loading is successful', (
      WidgetTester tester,
    ) async {
      when(
        () => mockMediaRepository.getMediaDetails(
          tItem.id,
          type: any(named: 'type'),
        ),
      ).thenAnswer((_) async => tMediaDetails);

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pump(); // Run post-frame callbacks
      await tester.pumpAndSettle(); // Finish loading

      expect(find.text('Inception'), findsAtLeast(1));
      // Year only, in the header: the full date is not repeated.
      expect(find.text('2010'), findsOneWidget);
      expect(find.text('2010-07-16'), findsNothing);
      expect(find.text('A mind-bending thriller'), findsOneWidget);
      expect(find.text('Directed by'), findsOneWidget);
      expect(find.text('Christopher Nolan'), findsOneWidget);

      // The page uses a CustomScrollView with slivers which build lazily.
      // Scroll the view so the sliver children (including the Cast header)
      // are built, then settle before asserting.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();

      expect(find.text('Cast'), findsOneWidget);
    });

    testWidgets(
      'counts unique episodes seen even if an episode is logged multiple times',
      (WidgetTester tester) async {
        const tTvItem = MediaItem(
          id: 2,
          title: 'Breaking Bad',
          mediaType: MediaType.tv,
          overview: '...',
          releaseDate: '2008-01-20',
          numberOfEpisodes: 8,
        );

        final tTvDetails = MediaDetails(
          item: tTvItem,
          cast: [],
          director: const CrewMember(name: 'Vince Gilligan', job: 'Director'),
        );

        final seenStatus = [
          SeenItem(
            id: 1,
            tmdbId: 2,
            type: MediaType.tv,
            title: 'Breaking Bad',
            seenDate: DateTime(2023),
            seasonNumber: 1,
            episodeNumber: 1,
          ),
          SeenItem(
            id: 2,
            tmdbId: 2,
            type: MediaType.tv,
            title: 'Breaking Bad',
            seenDate: DateTime(2023, 1, 2),
            seasonNumber: 1,
            episodeNumber: 1,
          ),
        ];

        when(
          () =>
              mockMediaRepository.getMediaDetails(2, type: any(named: 'type')),
        ).thenAnswer((_) async => tTvDetails);
        when(
          () => mockMediaRepository.getSeenStatus(2, any()),
        ).thenAnswer((_) async => seenStatus);

        await tester.pumpWidget(createWidgetUnderTest(item: tTvItem));
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.text('Progress: 1 / 8 episodes seen'), findsOneWidget);

        final progressIndicator = tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        );
        expect(progressIndicator.value, 1 / 8);
      },
    );

    testWidgets('counts unique episodes for per-season progress', (
      WidgetTester tester,
    ) async {
      const tTvItem = MediaItem(
        id: 2,
        title: 'Breaking Bad',
        mediaType: MediaType.tv,
        overview: '...',
        releaseDate: '2008-01-20',
        numberOfEpisodes: 8,
        seasons: [
          TVSeason(id: 1, seasonNumber: 1, episodeCount: 7, name: 'Season 1'),
        ],
      );

      final tTvDetails = MediaDetails(
        item: tTvItem,
        cast: [],
        director: const CrewMember(name: 'Vince Gilligan', job: 'Director'),
      );

      // S1 E1 seen twice
      final seenStatus = [
        SeenItem(
          id: 1,
          tmdbId: 2,
          type: MediaType.tv,
          title: 'Breaking Bad',
          seenDate: DateTime(2023),
          seasonNumber: 1,
          episodeNumber: 1,
        ),
        SeenItem(
          id: 2,
          tmdbId: 2,
          type: MediaType.tv,
          title: 'Breaking Bad',
          seenDate: DateTime(2023, 1, 2),
          seasonNumber: 1,
          episodeNumber: 1,
        ),
      ];

      when(
        () => mockMediaRepository.getMediaDetails(2, type: any(named: 'type')),
      ).thenAnswer((_) async => tTvDetails);
      when(
        () => mockMediaRepository.getSeenStatus(2, any()),
      ).thenAnswer((_) async => seenStatus);

      await tester.pumpWidget(createWidgetUnderTest(item: tTvItem));
      await tester.pump();
      await tester.pumpAndSettle();

      // Scroll to ensure sliver children (Seasons list) are built, then assert.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();

      // Check the season list tile subtitle
      expect(find.text('7 episodes · 1/7 seen'), findsOneWidget);
    });
    group('seen counters stay in sync with the seen history (#209)', () {
      const tvId = 3;
      const tTvItem = MediaItem(
        id: tvId,
        title: 'Dark',
        mediaType: MediaType.tv,
        overview: '...',
        releaseDate: '2017-12-01',
        numberOfEpisodes: 3,
        status: 'Ended',
        seasons: [
          TVSeason(id: 1, seasonNumber: 1, episodeCount: 3, name: 'Season 1'),
        ],
      );
      final tTvDetails = MediaDetails(item: tTvItem, cast: []);

      SeenItem episode(int id, int number) => SeenItem(
        id: id,
        tmdbId: tvId,
        type: MediaType.tv,
        title: 'Dark',
        seenDate: DateTime(2023, 1, id),
        seasonNumber: 1,
        episodeNumber: number,
      );

      // In-memory seen history shared by every repository read, so the
      // provider and the page observe the same state as with Isar.
      late List<SeenItem> seen;

      setUp(() {
        seen = [episode(1, 1)];
        when(
          () => mockMediaRepository.getMediaDetails(
            tvId,
            type: any(named: 'type'),
          ),
        ).thenAnswer((_) async => tTvDetails);
        when(
          () => mockMediaRepository.getSeenStatus(tvId, any()),
        ).thenAnswer((_) async => List.of(seen));
        when(
          () => mockMediaRepository.getSeenItems(),
        ).thenAnswer((_) async => List.of(seen));
        when(() => mockMediaRepository.getSeasonDetails(tvId, 1)).thenAnswer(
          (_) async => {
            'episodes': [
              for (var e = 1; e <= 3; e++)
                {'episode_number': e, 'air_date': '2017-12-01'},
            ],
          },
        );
        when(() => mockMediaRepository.markAsSeen(any())).thenAnswer((
          invocation,
        ) async {
          final item = invocation.positionalArguments.first as SeenItem;
          seen.add(
            SeenItem(
              id: seen.length + 1,
              tmdbId: item.tmdbId,
              type: item.type,
              title: item.title,
              seenDate: item.seenDate,
              seasonNumber: item.seasonNumber,
              episodeNumber: item.episodeNumber,
            ),
          );
        });
      });

      Future<void> pumpPage(WidgetTester tester) async {
        await searchProvider.loadAllSeenStatus();
        await tester.pumpWidget(createWidgetUnderTest(item: tTvItem));
        await tester.pump();
        await tester.pumpAndSettle();
      }

      Future<void> expectCounters(WidgetTester tester, int seenCount) async {
        expect(
          find.text('Progress: $seenCount / 3 episodes seen'),
          findsOneWidget,
        );
        final progress = tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator).first,
        );
        expect(progress.value, seenCount / 3);
        await tester.scrollUntilVisible(
          find.text('Season 1'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('3 episodes · $seenCount/3 seen'), findsOneWidget);
      }

      testWidgets('Watch Next updates the global and season counters', (
        WidgetTester tester,
      ) async {
        await pumpPage(tester);
        await expectCounters(tester, 1);

        await tester.scrollUntilVisible(
          find.text('Watch Next: S1 E2'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Watch Next: S1 E2'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.textContaining('Progress:'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await expectCounters(tester, 2);
      });

      testWidgets('a removal from another entry point updates the counters', (
        WidgetTester tester,
      ) async {
        seen.add(episode(2, 2));
        when(
          () => mockMediaRepository.removeFromSeen(
            tvId,
            MediaType.tv,
            seasonNumber: any(named: 'seasonNumber'),
            episodeNumber: any(named: 'episodeNumber'),
          ),
        ).thenAnswer((invocation) async {
          final e = invocation.namedArguments[#episodeNumber] as int?;
          seen.removeWhere((s) => s.episodeNumber == e);
        });
        await pumpPage(tester);
        await expectCounters(tester, 2);

        await searchProvider.removeFromSeen(
          tvId,
          MediaType.tv,
          seasonNumber: 1,
          episodeNumber: 2,
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.textContaining('Progress:'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await expectCounters(tester, 1);
      });
    });

    testWidgets('tapping on director in infos block navigates to PersonPage', (
      WidgetTester tester,
    ) async {
      when(
        () => mockMediaRepository.getMediaDetails(any()),
      ).thenAnswer((_) async => tMediaDetails);
      when(() => mockMediaRepository.getActorDetails(42)).thenAnswer(
        (_) async => const ActorDetails(id: 42, name: 'Christopher Nolan'),
      );

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      final directorFinder = find.text('Christopher Nolan');
      await tester.scrollUntilVisible(
        directorFinder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(directorFinder, findsOneWidget);

      await tester.tap(directorFinder);
      await tester.pumpAndSettle();

      expect(find.byType(PersonPage), findsOneWidget);
    });

    testWidgets('displays MediaDetailSaga when movie has collection parts', (
      WidgetTester tester,
    ) async {
      const tSagaMovie = MediaItem(
        id: 1,
        title: 'The Fellowship of the Ring',
        overview: '',
        releaseDate: '2001-12-19',
        collectionId: 119,
        collectionName: 'The Lord of the Rings Collection',
      );
      const tSagaMovie2 = MediaItem(
        id: 2,
        title: 'The Two Towers',
        overview: '',
        releaseDate: '2002-12-18',
        collectionId: 119,
        collectionName: 'The Lord of the Rings Collection',
      );
      final tSagaDetails = MediaDetails(
        item: tSagaMovie,
        cast: const [],
        collection: const [tSagaMovie, tSagaMovie2],
      );

      when(
        () => mockMediaRepository.getMediaDetails(1),
      ).thenAnswer((_) async => tSagaDetails);

      await tester.pumpWidget(createWidgetUnderTest(item: tSagaMovie));
      await tester.pumpAndSettle();

      final sagaFinder = find.byType(MediaDetailSaga);
      await tester.scrollUntilVisible(
        sagaFinder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(sagaFinder, findsOneWidget);
      expect(
        find.text('Saga · The Lord of the Rings Collection'),
        findsOneWidget,
      );
    });

    group('adapted from', () {
      late MockAdaptationRepository adaptationRepository;

      setUp(() {
        adaptationRepository = MockAdaptationRepository();
        when(
          () => adaptationRepository.sourceBooksOfMedia(any(), any()),
        ).thenAnswer((_) async => const []);
      });

      testWidgets('shows the books the title is adapted from with the library '
          'flag', (tester) async {
        when(
          () => mockMediaRepository.getMediaDetails(
            tItem.id,
            type: any(named: 'type'),
          ),
        ).thenAnswer((_) async => tMediaDetails);
        when(
          () => adaptationRepository.sourceBooksOfMedia(
            tItem.id,
            MediaType.movie,
          ),
        ).thenAnswer(
          (_) async => const [
            SourceBookLink(
              source: 'openlibrary',
              sourceId: 'OL893415W',
              title: 'Dune',
              year: 1965,
              inLibrary: true,
            ),
            SourceBookLink(
              source: 'isbn',
              sourceId: '9780140328721',
              title: 'Dune Messiah',
            ),
          ],
        );

        await tester.pumpWidget(
          createWidgetUnderTest(adaptationRepository: adaptationRepository),
        );
        await tester.pump();
        await tester.pumpAndSettle();

        final section = find.text('Adapted from');
        await tester.scrollUntilVisible(
          section,
          200,
          scrollable: find.byType(Scrollable).first,
        );

        expect(section, findsOneWidget);
        expect(
          find.byKey(const ValueKey('adaptedFrom_openlibrary_OL893415W')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('adaptedFrom_isbn_9780140328721')),
          findsOneWidget,
        );
        expect(find.text('Dune'), findsOneWidget);
        expect(find.text('Dune Messiah'), findsOneWidget);
        expect(find.text('1965'), findsOneWidget);
        expect(find.text('In your library'), findsOneWidget);
      });

      testWidgets('does not fetch adapted-from books for a manual title', (
        tester,
      ) async {
        const manual = MediaItem(
          id: -1,
          title: 'Custom entry',
          overview: '',
          releaseDate: '2020-01-01',
        );
        when(
          () => mockMediaRepository.getMediaDetails(
            manual.id,
            type: any(named: 'type'),
          ),
        ).thenAnswer(
          (_) async => MediaDetails(
            item: manual,
            cast: const [],
            director: const CrewMember(name: 'Unknown', job: 'Director'),
          ),
        );

        await tester.pumpWidget(
          createWidgetUnderTest(
            item: manual,
            adaptationRepository: adaptationRepository,
          ),
        );
        await tester.pumpAndSettle();

        verifyNever(
          () => adaptationRepository.sourceBooksOfMedia(any(), any()),
        );
        expect(find.text('Adapted from'), findsNothing);
      });
    });

    testWidgets(
      'clearing the history of a series from the "more" menu removes every '
      'viewing of the series',
      (WidgetTester tester) async {
        const tSeriesItem = MediaItem(
          id: 2,
          title: 'Breaking Bad',
          mediaType: MediaType.tv,
          overview: '...',
          releaseDate: '2008-01-20',
        );
        final tSeriesDetails = MediaDetails(
          item: tSeriesItem,
          cast: const [],
          director: const CrewMember(name: 'Vince Gilligan', job: 'Director'),
        );
        when(
          () =>
              mockMediaRepository.getMediaDetails(2, type: any(named: 'type')),
        ).thenAnswer((_) async => tSeriesDetails);
        when(
          () => mockMediaRepository.getSeenStatus(2, MediaType.tv),
        ).thenAnswer(
          (_) async => [
            SeenItem(
              id: 1,
              tmdbId: 2,
              type: MediaType.tv,
              title: 'Breaking Bad',
              seenDate: DateTime(2023),
              seasonNumber: 1,
              episodeNumber: 1,
            ),
          ],
        );
        when(
          () => mockMediaRepository.removeFromSeen(
            any(),
            any(),
            seasonNumber: any(named: 'seasonNumber'),
            episodeNumber: any(named: 'episodeNumber'),
          ),
        ).thenAnswer((_) async => {});

        await tester.pumpWidget(createWidgetUnderTest(item: tSeriesItem));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('media_detail_more')));
        await tester.pumpAndSettle();

        expect(find.text('Clear History'), findsOneWidget);
        await tester.tap(find.text('Clear History'));
        await tester.pumpAndSettle();

        // Confirmation dialog, then the destructive action.
        expect(find.text('Clear All'), findsOneWidget);
        await tester.tap(find.text('Clear All'));
        await tester.pumpAndSettle();

        verify(
          () => mockMediaRepository.removeFromSeen(2, MediaType.tv),
        ).called(1);
      },
    );
  });
}

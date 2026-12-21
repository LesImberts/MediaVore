import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_details.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/domain/entities/seen_item.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/security/tmdb_credential_store.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/utils/tmdb_image_utils.dart';
import 'package:mediavore/core/widgets/app_message.dart';
import 'package:mediavore/core/widgets/empty_state.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/discovery/presentation/pages/swiper_page.dart';
import 'package:mediavore/features/discovery/presentation/widgets/swipe_card.dart';
import 'package:mediavore/features/media_details/data/models/swipe_decision_model.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mediavore/features/search/presentation/providers/swiper_provider.dart';
import 'package:mediavore/features/settings/presentation/providers/settings_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import '../../../../helpers/mocks.dart';

class FakeTmdbCredentialStore extends Fake implements TmdbCredentialStore {
  @override
  String get credential => '';
}

void main() {
  late MockMediaRepository repo;
  late MockSharedPreferences prefs;
  late SearchProvider searchProvider;
  late SettingsProvider settingsProvider;
  late SwiperProvider swiperProvider;

  const movie1 = MediaItem(
    id: 101,
    title: 'Inception',
    overview: 'Dream within a dream',
    releaseDate: '2010-07-16',
    voteAverage: 8.8,
  );

  const movie2 = MediaItem(
    id: 102,
    title: 'Interstellar',
    overview: 'Space exploration',
    releaseDate: '2014-11-07',
    voteAverage: 8.6,
  );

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
    registerFallbackValue(
      SwipeDecisionModel(
        tmdbId: 0,
        title: '',
        decision: 'added',
        decidedAt: DateTime.now(),
      ),
    );
  });

  setUp(() async {
    repo = MockMediaRepository();
    prefs = MockSharedPreferences();

    when(() => prefs.getInt(any())).thenReturn(null);
    when(() => prefs.getDouble(any())).thenReturn(null);
    when(() => prefs.getBool(any())).thenReturn(null);
    when(() => prefs.getString(any())).thenReturn(null);
    when(() => prefs.setInt(any(), any())).thenAnswer((_) async => true);
    when(() => prefs.setBool(any(), any())).thenAnswer((_) async => true);
    when(() => prefs.setDouble(any(), any())).thenAnswer((_) async => true);
    when(() => prefs.setString(any(), any())).thenAnswer((_) async => true);

    when(
      () => repo.getAllListNames(),
    ).thenAnswer((_) async => ['watchlist', 'Favorites']);
    when(() => repo.getWatchlistEntries()).thenAnswer((_) async => []);
    when(() => repo.getListEntries(any())).thenAnswer((_) async => []);
    when(
      () => repo.getListPreviews(any(), limit: any(named: 'limit')),
    ).thenAnswer((_) async => []);
    when(() => repo.getCacheSize()).thenAnswer((_) async => 0);
    when(() => repo.getSeenDbSize()).thenAnswer((_) async => 0);
    when(() => repo.getSeenItems()).thenAnswer((_) async => []);
    when(() => repo.getLikedEntries()).thenAnswer((_) async => []);
    when(() => repo.getNotifiedItems()).thenAnswer((_) async => []);
    when(() => repo.getQuickAddItems()).thenAnswer((_) async => []);
    when(
      () => repo.watchNotifiedItems(),
    ).thenAnswer((_) => const Stream.empty());

    when(() => repo.getDecidedTmdbIds()).thenAnswer((_) async => <int>{});
    when(
      () => repo.getSwipeDecisions(),
    ).thenAnswer((_) async => <SwipeDecisionModel>[]);
    when(
      () => repo.discoverMedia(
        type: any(named: 'type'),
        page: any(named: 'page'),
        filters: any(named: 'filters'),
        genresMatchAny: any(named: 'genresMatchAny'),
      ),
    ).thenAnswer((_) async => [movie1, movie2]);

    when(
      () => repo.getMediaDetails(any(), type: any(named: 'type')),
    ).thenAnswer(
      (inv) async => MediaDetails(
        item: inv.positionalArguments[0] == 101 ? movie1 : movie2,
        cast: const [],
      ),
    );

    when(() => repo.addToList(any(), any())).thenAnswer((_) async {});
    when(
      () => repo.removeFromList(any(), any(), any()),
    ).thenAnswer((_) async {});
    when(() => repo.markAsSeen(any())).thenAnswer((_) async {});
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

    searchProvider = SearchProvider(repo);
    await searchProvider.loadListNames();
    await searchProvider.loadWatchlist();
    await searchProvider.loadAllSeenStatus();

    settingsProvider = SettingsProvider(prefs, FakeTmdbCredentialStore());
    swiperProvider = SwiperProvider(repo);
  });

  Widget buildTestWidget({
    Future<void> Function(BuildContext context, String url)? imagePreloader,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SearchProvider>.value(value: searchProvider),
        ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
      ],
      child: MaterialApp(
        theme: const DefaultDarkPalette().toThemeData(),
        locale: const Locale('fr'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => AppMessageHost(child: child!),
        home: SwiperPage(
          customSwiperProvider: swiperProvider,
          imagePreloader: imagePreloader,
        ),
      ),
    );
  }

  testWidgets('displays candidate movie and target list dropdown', (
    tester,
  ) async {
    await tester.pumpWidget(buildTestWidget());
    await tester.pumpAndSettle();

    expect(find.text('Swiper'), findsOneWidget);
    expect(
      find.byKey(const Key('swiper_target_list_dropdown')),
      findsOneWidget,
    );
    expect(find.byType(SwipeCard), findsOneWidget);
    expect(find.text('Inception'), findsOneWidget);
    expect(find.byKey(const Key('swiper_add_button')), findsOneWidget);
    expect(find.byKey(const Key('swiper_seen_button')), findsOneWidget);
    expect(find.byKey(const Key('swiper_discard_button')), findsOneWidget);
    expect(find.byKey(const Key('swiper_undo_button')), findsOneWidget);
  });

  testWidgets('tapping Add button adds movie and advances to next candidate', (
    tester,
  ) async {
    await tester.pumpWidget(buildTestWidget());
    await tester.pumpAndSettle();

    expect(find.text('Inception'), findsOneWidget);

    await tester.tap(find.byKey(const Key('swiper_add_button')));
    await tester.pumpAndSettle();

    verify(() => repo.addToList(movie1, 'watchlist')).called(1);
    expect(find.text('Interstellar'), findsOneWidget);
    expect(find.text('1 ajoutés · 0 vus · 0 écartés'), findsOneWidget);
  });

  testWidgets('tapping Discard button ignores movie and advances card', (
    tester,
  ) async {
    await tester.pumpWidget(buildTestWidget());
    await tester.pumpAndSettle();

    expect(find.text('Inception'), findsOneWidget);

    await tester.tap(find.byKey(const Key('swiper_discard_button')));
    await tester.pumpAndSettle();

    verifyNever(() => repo.addToList(any(), any()));
    expect(find.text('Interstellar'), findsOneWidget);
    expect(find.text('0 ajoutés · 0 vus · 1 écartés'), findsOneWidget);
  });

  testWidgets('tapping Undo button calls undoLastDecision', (tester) async {
    await tester.pumpWidget(buildTestWidget());
    await tester.pumpAndSettle();

    when(() => repo.undoLastSwipeDecision()).thenAnswer(
      (_) async => SwipeDecisionModel(
        isarId: 1,
        tmdbId: 101,
        title: 'Inception',
        decision: 'added',
        decidedAt: DateTime.now(),
        targetList: 'watchlist',
      ),
    );

    await tester.tap(find.byKey(const Key('swiper_add_button')));
    await tester.pumpAndSettle();

    // Tap Undo on the swiper action bar
    final undoButton = find.byKey(const Key('swiper_undo_button'));
    expect(undoButton, findsOneWidget);
    await tester.tap(undoButton);
    await tester.pumpAndSettle();

    verify(() => repo.undoLastSwipeDecision()).called(1);
    expect(find.text('Inception'), findsOneWidget);
  });

  testWidgets(
    'buttons remain immediately clickable without snackbar hit test overlay (#379)',
    (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('Inception'), findsOneWidget);

      // First tap adds Inception
      await tester.tap(find.byKey(const Key('swiper_add_button')));
      await tester.pump();

      // Second consecutive tap on swiper_add_button immediately adds Interstellar
      // without hit test obstruction from an AppMessageHost overlay
      await tester.tap(find.byKey(const Key('swiper_add_button')));
      await tester.pumpAndSettle();

      verify(() => repo.addToList(movie1, 'watchlist')).called(1);
      verify(() => repo.addToList(movie2, 'watchlist')).called(1);
      expect(find.text('2 ajoutés · 0 vus · 0 écartés'), findsOneWidget);
    },
  );

  testWidgets('displays empty state when all candidates are swiped', (
    tester,
  ) async {
    await settingsProvider.setSwiperFilters(const SearchFilters());
    when(
      () => repo.discoverMedia(
        type: any(named: 'type'),
        page: any(named: 'page'),
        filters: any(named: 'filters'),
        genresMatchAny: any(named: 'genresMatchAny'),
      ),
    ).thenAnswer((_) async => []);

    await tester.pumpWidget(buildTestWidget());
    await tester.pumpAndSettle();

    expect(find.byType(EmptyState), findsOneWidget);
    expect(find.text('Plus de films'), findsOneWidget);
  });

  testWidgets(
    'displays plain empty state when only the default released-only filter is active',
    (tester) async {
      await settingsProvider.setSwiperFilters(
        const SearchFilters(hideUnreleased: true),
      );
      when(
        () => repo.discoverMedia(
          type: any(named: 'type'),
          page: any(named: 'page'),
          filters: any(named: 'filters'),
          genresMatchAny: any(named: 'genresMatchAny'),
        ),
      ).thenAnswer((_) async => []);

      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('Plus de films'), findsOneWidget);
      expect(find.text('Élargir les filtres'), findsNothing);
      // The filter itself stays visible and active.
      expect(find.text('Déjà sortis'), findsOneWidget);
    },
  );

  testWidgets(
    'displays filtered empty state with widen filters button when filters are active',
    (tester) async {
      await settingsProvider.setSwiperFilters(
        const SearchFilters(genreIds: {35}, hideUnreleased: true),
      );
      when(
        () => repo.discoverMedia(
          type: any(named: 'type'),
          page: any(named: 'page'),
          filters: any(named: 'filters'),
          genresMatchAny: any(named: 'genresMatchAny'),
        ),
      ).thenAnswer((_) async => []);

      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      expect(find.byType(EmptyState), findsOneWidget);
      expect(
        find.text('Aucun film ne correspond à ces filtres'),
        findsOneWidget,
      );
      expect(find.text('Élargir les filtres'), findsOneWidget);

      await tester.tap(find.text('Élargir les filtres'));
      await tester.pumpAndSettle();
      expect(find.text('Filtres'), findsOneWidget);
    },
  );

  testWidgets(
    'displays filter badge, active chips, and updates filters from sheet',
    (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Default hideUnreleased=true gives badge count 1 and chip "Déjà sortis"
      expect(find.byKey(const Key('swiper_filter_button')), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('Déjà sortis'), findsOneWidget);

      // Open filter sheet, select 7+, and apply
      await tester.tap(find.byKey(const Key('swiper_filter_button')));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('7+'),
        300,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(find.text('7+'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('7+'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Afficher les résultats'));
      await tester.pumpAndSettle();

      expect(settingsProvider.swiperFilters.minRating, 7.0);
      expect(find.text('Note 7+'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
    },
  );

  testWidgets(
    'SwiperPage does not dispose injected customSwiperProvider when unmounted',
    (tester) async {
      when(
        () => repo.discoverMedia(
          type: any(named: 'type'),
          page: any(named: 'page'),
        ),
      ).thenAnswer((_) async => []);

      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Unmount SwiperPage
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: SizedBox())),
      );
      await tester.pumpAndSettle();

      // Injected swiperProvider must not be disposed
      void dummyListener() {}
      expect(() {
        swiperProvider.addListener(dummyListener);
        swiperProvider.removeListener(dummyListener);
      }, returnsNormally);
    },
  );

  testWidgets(
    'tapping Seen button in simple mode marks movie as seen and advances card',
    (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('Inception'), findsOneWidget);

      await tester.tap(find.byKey(const Key('swiper_seen_button')));
      await tester.pumpAndSettle();

      verify(
        () => repo.markAsSeen(
          any(that: isA<SeenItem>().having((s) => s.tmdbId, 'tmdbId', 101)),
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
      expect(find.text('Interstellar'), findsOneWidget);
      expect(find.text('0 ajoutés · 1 vus · 0 écartés'), findsOneWidget);
    },
  );

  testWidgets('tapping Undo after Seen removes viewing and restores movie', (
    tester,
  ) async {
    await tester.pumpWidget(buildTestWidget());
    await tester.pumpAndSettle();

    when(() => repo.undoLastSwipeDecision()).thenAnswer(
      (_) async => SwipeDecisionModel(
        isarId: 1,
        tmdbId: 101,
        title: 'Inception',
        decision: 'seen',
        decidedAt: DateTime.now(),
      ),
    );

    await tester.tap(find.byKey(const Key('swiper_seen_button')));
    await tester.pumpAndSettle();
    expect(find.text('Interstellar'), findsOneWidget);

    await tester.tap(find.byKey(const Key('swiper_undo_button')));
    await tester.pumpAndSettle();

    verify(() => repo.undoLastSwipeDecision()).called(1);
    verify(() => repo.removeFromSeen(101, MediaType.movie)).called(1);
    expect(find.text('Inception'), findsOneWidget);
  });

  testWidgets(
    'tapping Seen button in advanced mode opens date/time dialog and respects cancel/confirm',
    (tester) async {
      await settingsProvider.setAdvancedTracking(true);
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Tap Seen -> opens dialog
      await tester.tap(find.byKey(const Key('swiper_seen_button')));
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsOneWidget);

      // Cancel dialog -> nothing marked seen, Inception remains
      await tester.tap(find.text('ANNULER'));
      await tester.pumpAndSettle();

      verifyNever(() => repo.markAsSeen(any()));
      expect(find.text('Inception'), findsOneWidget);

      // Tap Seen again -> confirm dialog
      await tester.tap(find.byKey(const Key('swiper_seen_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ElevatedButton));
      await tester.pumpAndSettle();

      verify(
        () => repo.markAsSeen(
          any(that: isA<SeenItem>().having((s) => s.tmdbId, 'tmdbId', 101)),
        ),
      ).called(1);
      expect(find.text('Interstellar'), findsOneWidget);
      expect(find.text('0 ajoutés · 1 vus · 0 écartés'), findsOneWidget);
    },
  );

  testWidgets('swiping card up marks movie as seen', (tester) async {
    await tester.pumpWidget(buildTestWidget());
    await tester.pumpAndSettle();

    expect(find.text('Inception'), findsOneWidget);

    await tester.drag(find.byType(SwipeCard), const Offset(0, -150));
    await tester.pumpAndSettle();

    verify(
      () => repo.markAsSeen(
        any(that: isA<SeenItem>().having((s) => s.tmdbId, 'tmdbId', 101)),
      ),
    ).called(1);
    expect(find.text('Interstellar'), findsOneWidget);
  });

  group('books', () {
    late MockBookRepository bookRepo;
    late MockBookLibraryRepository bookLibrary;

    const tBook = Book(
      openLibraryKey: '/works/OL42W',
      title: 'The Left Hand of Darkness',
      authors: ['Ursula K. Le Guin'],
      publishYear: 1969,
    );

    setUp(() {
      bookRepo = MockBookRepository();
      bookLibrary = MockBookLibraryRepository();

      when(
        () => bookLibrary.getBooks(),
      ).thenAnswer((_) async => <LibraryBook>[]);
      when(
        () => bookRepo.fetchTrendingBooks(),
      ).thenAnswer((_) async => [tBook]);

      swiperProvider = SwiperProvider(
        repo,
        bookRepository: bookRepo,
        bookLibraryRepository: bookLibrary,
      );
    });

    testWidgets(
      'selecting Books hides the target list selector and renders the book '
      'card with title and author',
      (tester) async {
        await tester.pumpWidget(buildTestWidget());
        await tester.pumpAndSettle();

        // On the All filter the target list selector is visible.
        expect(
          find.byKey(const Key('swiper_target_list_dropdown')),
          findsOneWidget,
        );

        await tester.tap(find.text('Livres'));
        await tester.pumpAndSettle();

        // Books always go to "To read": no list selector, no Seen action.
        expect(
          find.byKey(const Key('swiper_target_list_dropdown')),
          findsNothing,
        );
        expect(find.byKey(const Key('swiper_seen_button')), findsNothing);
        expect(find.byType(SwipeCard), findsOneWidget);
        // The title is on the card and on the cover placeholder.
        expect(find.text('The Left Hand of Darkness'), findsWidgets);
        expect(find.text('Ursula K. Le Guin'), findsOneWidget);
      },
    );

    testWidgets('preloads the covers of the next book candidates', (
      tester,
    ) async {
      const coverBooks = [
        Book(
          openLibraryKey: '/works/OL1W',
          title: 'Dune',
          authors: ['Frank Herbert'],
          publishYear: 1965,
          coverUrl: 'https://covers.openlibrary.org/b/id/2-L.jpg',
        ),
        Book(
          openLibraryKey: '/works/OL2W',
          title: 'Solaris',
          authors: ['Stanisław Lem'],
          publishYear: 1961,
          coverUrl: 'https://covers.openlibrary.org/b/id/3-L.jpg',
        ),
        Book(
          openLibraryKey: '/works/OL3W',
          title: 'Neuromancer',
          authors: ['William Gibson'],
          publishYear: 1984,
          coverUrl: 'https://covers.openlibrary.org/b/id/4-L.jpg',
        ),
        Book(
          openLibraryKey: '/works/OL4W',
          title: 'Kindred',
          authors: ['Octavia E. Butler'],
          publishYear: 1979,
          coverUrl: 'https://covers.openlibrary.org/b/id/5-L.jpg',
        ),
      ];
      when(
        () => bookRepo.fetchTrendingBooks(),
      ).thenAnswer((_) async => coverBooks);
      when(
        () => repo.discoverMedia(
          type: any(named: 'type'),
          page: any(named: 'page'),
          filters: any(named: 'filters'),
          genresMatchAny: any(named: 'genresMatchAny'),
        ),
      ).thenAnswer((_) async => []);
      final requested = <String>[];

      await tester.pumpWidget(
        buildTestWidget(imagePreloader: (_, url) async => requested.add(url)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Livres'));
      await tester.pumpAndSettle();

      expect(requested, [
        'https://covers.openlibrary.org/b/id/2-L.jpg',
        'https://covers.openlibrary.org/b/id/3-L.jpg',
        'https://covers.openlibrary.org/b/id/4-L.jpg',
        'https://covers.openlibrary.org/b/id/5-L.jpg',
      ]);
    });
  });

  testWidgets(
    'Add button icon uses onPrimary, not Colors.white, in dark theme',
    (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      final iconFinder = find.descendant(
        of: find.byKey(const Key('swiper_add_button')),
        matching: find.byType(Icon),
      );
      final iconContext = tester.element(iconFinder);
      final iconColor = IconTheme.of(iconContext).color;

      expect(iconColor, isNot(Colors.white));
      expect(iconColor, const DefaultDarkPalette().palette.onPrimary);
      expect(iconColor, Theme.of(iconContext).colorScheme.onPrimary);
    },
  );

  testWidgets('swipe Add badge uses onPrimary foreground on its fill', (
    tester,
  ) async {
    await tester.pumpWidget(buildTestWidget());
    await tester.pumpAndSettle();

    await tester.drag(find.byType(SwipeCard), const Offset(80, 0));
    await tester.pump();

    final context = tester.element(find.byType(SwipeCard));
    final badgeIcon = tester.widget<Icon>(
      find.descendant(
        of: find.byType(SwipeCard),
        matching: find.byIcon(Icons.check),
      ),
    );
    expect(badgeIcon.color, isNot(Colors.white));
    expect(badgeIcon.color, context.appColors.onPrimary);
  });

  testWidgets('swipe Dismiss badge uses onDanger foreground on its fill', (
    tester,
  ) async {
    await tester.pumpWidget(buildTestWidget());
    await tester.pumpAndSettle();

    await tester.drag(find.byType(SwipeCard), const Offset(-80, 0));
    await tester.pump();

    final context = tester.element(find.byType(SwipeCard));
    final badgeIcon = tester.widget<Icon>(
      find.descendant(
        of: find.byType(SwipeCard),
        matching: find.byIcon(Icons.close),
      ),
    );
    expect(badgeIcon.color, isNot(Colors.white));
    expect(badgeIcon.color, context.appColors.onDanger);
  });

  testWidgets('swipe Seen badge uses onSuccess foreground on its fill', (
    tester,
  ) async {
    await tester.pumpWidget(buildTestWidget());
    await tester.pumpAndSettle();

    await tester.drag(find.byType(SwipeCard), const Offset(0, -80));
    await tester.pump();

    final context = tester.element(find.byType(SwipeCard));
    final badgeIcon = tester.widget<Icon>(
      find.descendant(
        of: find.byType(SwipeCard),
        matching: find.byIcon(Icons.visibility_outlined),
      ),
    );
    expect(badgeIcon.color, isNot(Colors.white));
    expect(badgeIcon.color, context.appColors.onSuccess);
  });

  group('cover preloading', () {
    // The movie card's poster placeholder is an indeterminate spinner: it only
    // stops when the image resolves. Seed the Flutter image cache (what the
    // production preloader does with `precacheImage`) with a decoded image
    // under each poster's exact provider key, so the card paints it without
    // touching the cache manager. The URL mirrors the card:
    // `TmdbImageUtils.buildUrl(posterPath, size: TmdbImageSize.w780)`.
    Future<void> seedPosterImages(
      WidgetTester tester,
      List<MediaItem> items,
    ) async {
      await tester.runAsync(() async {
        final image = await createTestImage();
        for (final item in items) {
          final url = TmdbImageUtils.buildUrl(
            item.posterPath,
            size: TmdbImageSize.w780,
          )!;
          PaintingBinding.instance.imageCache.putIfAbsent(
            CachedNetworkImageProvider(url),
            () => OneFrameImageStreamCompleter(
              Future.value(ImageInfo(image: image)),
            ),
          );
        }
      });
    }

    const posterMovies = [
      MediaItem(
        id: 101,
        title: 'Inception',
        overview: 'Dream within a dream',
        releaseDate: '2010-07-16',
        posterPath: '/inception.jpg',
      ),
      MediaItem(
        id: 102,
        title: 'Interstellar',
        overview: 'Space exploration',
        releaseDate: '2014-11-07',
        posterPath: '/interstellar.jpg',
      ),
      MediaItem(
        id: 103,
        title: 'Tenet',
        overview: 'Time inversion',
        releaseDate: '2020-08-26',
        posterPath: '/tenet.jpg',
      ),
      MediaItem(
        id: 104,
        title: 'Dunkirk',
        overview: 'Evacuation',
        releaseDate: '2017-07-21',
        posterPath: '/dunkirk.jpg',
      ),
      MediaItem(
        id: 105,
        title: 'Oppenheimer',
        overview: 'Atomic',
        releaseDate: '2023-07-21',
        posterPath: '/oppenheimer.jpg',
      ),
      MediaItem(
        id: 106,
        title: 'Memento',
        overview: 'Backwards',
        releaseDate: '2000-09-06',
        posterPath: '/memento.jpg',
      ),
    ];

    void stubPosterDeck() {
      when(
        () => repo.discoverMedia(
          type: any(named: 'type'),
          page: any(named: 'page'),
          filters: any(named: 'filters'),
          genresMatchAny: any(named: 'genresMatchAny'),
        ),
      ).thenAnswer((_) async => posterMovies);
      when(
        () => repo.getMediaDetails(any(), type: any(named: 'type')),
      ).thenAnswer((inv) async {
        final id = inv.positionalArguments[0] as int;
        return MediaDetails(
          item: posterMovies.firstWhere((m) => m.id == id),
          cast: const [],
        );
      });
    }

    testWidgets(
      'preloads the covers of the current and next movie candidates',
      (tester) async {
        stubPosterDeck();
        await seedPosterImages(tester, posterMovies);
        final requested = <String>[];

        await tester.pumpWidget(
          buildTestWidget(imagePreloader: (_, url) async => requested.add(url)),
        );
        await tester.pumpAndSettle();

        // Current card + the 3 next ones, at w780 like the card.
        expect(requested, [
          'https://image.tmdb.org/t/p/w780/inception.jpg',
          'https://image.tmdb.org/t/p/w780/interstellar.jpg',
          'https://image.tmdb.org/t/p/w780/tenet.jpg',
          'https://image.tmdb.org/t/p/w780/dunkirk.jpg',
        ]);
      },
    );

    testWidgets('preloads the cover of each candidate entering after a swipe', (
      tester,
    ) async {
      stubPosterDeck();
      await seedPosterImages(tester, posterMovies);
      final requested = <String>[];

      await tester.pumpWidget(
        buildTestWidget(imagePreloader: (_, url) async => requested.add(url)),
      );
      await tester.pumpAndSettle();
      expect(requested, hasLength(4));

      // After each swipe, the current card and the 3 next ones have all been
      // requested, and no cover was requested twice.
      void expectWindowRequested() {
        final window = swiperProvider.candidates
            .take(4)
            .map(
              (c) => TmdbImageUtils.buildUrl(
                c.item.posterPath,
                size: TmdbImageSize.w780,
              ),
            );
        expect(requested, containsAll(window));
        expect(requested.toSet(), hasLength(requested.length));
      }

      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byKey(const Key('swiper_discard_button')));
        await tester.pumpAndSettle();
        expectWindowRequested();
      }
      // The deck refilled: the new entrants were requested too.
      expect(
        requested,
        containsAll([
          'https://image.tmdb.org/t/p/w780/oppenheimer.jpg',
          'https://image.tmdb.org/t/p/w780/memento.jpg',
        ]),
      );
    });
  });
}

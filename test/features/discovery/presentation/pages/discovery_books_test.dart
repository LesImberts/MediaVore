import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/di/injection.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/core/widgets/media_poster_card.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/domain/repositories/book_library_repository.dart';
import 'package:mediavore/features/books/presentation/pages/book_detail_page.dart';
import 'package:mediavore/features/books/presentation/pages/manual_book_form_page.dart';
import 'package:mediavore/features/books/presentation/providers/book_search_provider.dart';
import 'package:mediavore/features/discovery/presentation/pages/discovery_page.dart';
import 'package:mediavore/features/discovery/presentation/providers/discovery_provider.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mediavore/features/settings/presentation/providers/settings_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/mocks.dart';
import '../../../../helpers/pump_app.dart';

MediaItem _movie(int id, String title) =>
    MediaItem(id: id, title: title, overview: '', releaseDate: '2021-05-01');

const _dune = Book(
  title: 'Dune (book)',
  openLibraryKey: '/works/OL893415W',
  authors: ['Frank Herbert'],
  publishYear: 1965,
  pageCount: 600,
);
const _messiah = Book(
  title: 'Dune Messiah (book)',
  openLibraryKey: '/works/OL893512W',
  authors: ['Frank Herbert'],
  publishYear: 1969,
);
const _children = Book(
  title: 'Children of Dune',
  openLibraryKey: '/works/OL8936W',
  authors: ['Frank Herbert'],
  publishYear: 1976,
);

void main() {
  late MockMediaRepository mediaRepo;
  late MockBookRepository bookRepo;
  late MockBookLibraryRepository library;
  late SearchProvider searchProvider;
  late SettingsProvider settingsProvider;
  late DiscoveryProvider discoveryProvider;
  late BookSearchProvider bookSearch;

  setUpAll(() {
    registerFallbackValue(const Book(title: ''));
    registerFallbackValue(BookStatus.toRead);
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    mediaRepo = MockMediaRepository();
    when(() => mediaRepo.getAllListNames()).thenAnswer((_) async => []);
    when(() => mediaRepo.getListEntries(any())).thenAnswer((_) async => []);
    when(() => mediaRepo.getCacheSize()).thenAnswer((_) async => 0);
    when(() => mediaRepo.getSeenDbSize()).thenAnswer((_) async => 0);
    when(() => mediaRepo.getListPreviews(any())).thenAnswer((_) async => []);
    when(
      () => mediaRepo.getListPreviews(any(), limit: any(named: 'limit')),
    ).thenAnswer((_) async => []);
    when(() => mediaRepo.getSeenItems()).thenAnswer((_) async => []);
    when(() => mediaRepo.getWatchlistEntries()).thenAnswer((_) async => []);
    when(() => mediaRepo.getLikedEntries()).thenAnswer((_) async => []);
    when(() => mediaRepo.getNotifiedItems()).thenAnswer((_) async => []);
    when(
      () => mediaRepo.searchMedia(
        any(),
        page: any(named: 'page'),
        type: any(named: 'type'),
        genreIds: any(named: 'genreIds'),
        releaseYear: any(named: 'releaseYear'),
        minRating: any(named: 'minRating'),
        originalLanguage: any(named: 'originalLanguage'),
      ),
    ).thenAnswer(
      (invocation) async =>
          (invocation.namedArguments[#page] as int? ?? 1) == 1 &&
              invocation.namedArguments[#type] != MediaType.tv
          ? [_movie(1, 'Dune 2021'), _movie(2, 'Dune 1984')]
          : const <MediaItem>[],
    );
    when(
      () => mediaRepo.getTrendingMedia(page: any(named: 'page')),
    ).thenAnswer((_) async => const []);
    when(
      () => mediaRepo.searchPeople(any(), page: any(named: 'page')),
    ).thenAnswer((_) async => const []);

    bookRepo = MockBookRepository();
    when(
      () => bookRepo.searchBooks(any(), language: any(named: 'language')),
    ).thenAnswer((_) async => const [_dune, _messiah]);
    // In « Livres » with an empty query the page loads the week's trending
    // books on start; tests override this stub to return books or fail.
    when(
      () => bookRepo.fetchTrendingBooks(),
    ).thenAnswer((_) async => const <Book>[]);
    library = MockBookLibraryRepository();
    when(library.watchBooks).thenAnswer((_) => Stream.value(const []));
    when(
      () => library.watchBook(any(), any()),
    ).thenAnswer((_) => Stream<LibraryBook?>.value(null));
    locator.registerSingleton<BookLibraryRepository>(library);

    searchProvider = SearchProvider(mediaRepo);
    settingsProvider = SettingsProvider(prefs, FakeTmdbCredentialStore());
    discoveryProvider = DiscoveryProvider();
    bookSearch = BookSearchProvider(repository: bookRepo, library: library);
  });

  tearDown(locator.reset);

  Future<void> pumpPage(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(1200, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SearchProvider>.value(value: searchProvider),
          ChangeNotifierProvider<SettingsProvider>.value(
            value: settingsProvider,
          ),
          ChangeNotifierProvider<DiscoveryProvider>.value(
            value: discoveryProvider,
          ),
          ChangeNotifierProvider<BookSearchProvider>.value(value: bookSearch),
        ],
        child: testApp(const DiscoveryPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> search(WidgetTester tester, String query) async {
    await tester.enterText(
      find.byKey(const Key('discovery_search_field')),
      query,
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
  }

  List<String> posterTitles(WidgetTester tester) => tester
      .widgetList<MediaPosterCard>(find.byType(MediaPosterCard))
      .map((c) => c.data.title)
      .toList();

  group('DiscoveryPage books', () {
    testWidgets('should alternate TMDB results and books under All', (
      tester,
    ) async {
      await pumpPage(tester);
      await search(tester, 'dune');

      expect(posterTitles(tester), [
        'Dune 2021',
        'Dune (book)',
        'Dune 1984',
        'Dune Messiah (book)',
      ]);
      expect(find.text('1965 · 600 p.'), findsOneWidget);
      expect(
        find.byKey(const Key('discovery_books_unavailable')),
        findsNothing,
      );
    });

    testWidgets('should keep TMDB results with a discreet line when books '
        'fail', (tester) async {
      when(
        () => bookRepo.searchBooks(any(), language: any(named: 'language')),
      ).thenThrow(const NetworkException('offline'));
      await pumpPage(tester);
      await search(tester, 'dune');

      expect(posterTitles(tester), ['Dune 2021', 'Dune 1984']);
      expect(
        find.byKey(const Key('discovery_books_unavailable')),
        findsOneWidget,
      );
    });

    testWidgets('should leave books out under a rating filter', (tester) async {
      searchProvider.setFilters(filters: const SearchFilters(minRating: 7));
      await pumpPage(tester);
      await search(tester, 'dune');

      expect(posterTitles(tester), isNot(contains('Dune (book)')));
    });

    testWidgets('should show only books with the Books chip', (tester) async {
      await pumpPage(tester);
      await tester.tap(find.text('Books'));
      await tester.pumpAndSettle();
      expect(
        find.text('Search a title, an author or an ISBN.'),
        findsOneWidget,
      );

      clearInteractions(mediaRepo);
      await search(tester, 'dune');

      expect(posterTitles(tester), ['Dune (book)', 'Dune Messiah (book)']);
      verifyNever(
        () => mediaRepo.searchMedia(
          any(),
          page: any(named: 'page'),
          type: any(named: 'type'),
          genreIds: any(named: 'genreIds'),
          releaseYear: any(named: 'releaseYear'),
          minRating: any(named: 'minRating'),
          originalLanguage: any(named: 'originalLanguage'),
        ),
      );

      // Back to All brings the TMDB results back.
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      expect(posterTitles(tester), contains('Dune 2021'));
    });

    testWidgets('should show the trending books under the Books chip with an '
        'empty query', (tester) async {
      when(
        () => bookRepo.fetchTrendingBooks(),
      ).thenAnswer((_) async => const [_dune, _messiah, _children]);
      await pumpPage(tester);
      await tester.tap(find.text('Books'));
      await tester.pumpAndSettle();

      expect(find.text('Trending books this week'), findsOneWidget);
      expect(posterTitles(tester), [
        'Dune (book)',
        'Dune Messiah (book)',
        'Children of Dune',
      ]);
      verify(() => bookRepo.fetchTrendingBooks()).called(1);
    });

    testWidgets('should show a retry when the trending books fail', (
      tester,
    ) async {
      when(
        () => bookRepo.fetchTrendingBooks(),
      ).thenThrow(const NetworkException('offline'));
      await pumpPage(tester);
      await tester.tap(find.text('Books'));
      await tester.pumpAndSettle();

      expect(find.text('Books unavailable for now.'), findsOneWidget);
      expect(find.byKey(const Key('discovery_books_retry')), findsOneWidget);

      when(
        () => bookRepo.fetchTrendingBooks(),
      ).thenAnswer((_) async => const [_dune, _messiah, _children]);
      await tester.tap(find.byKey(const Key('discovery_books_retry')));
      await tester.pumpAndSettle();

      expect(posterTitles(tester), contains('Dune (book)'));
      // Initial load, the tap on « Books » retrying the failure, and the
      // explicit retry button: three requests in total.
      verify(() => bookRepo.fetchTrendingBooks()).called(3);
    });

    testWidgets('should show the trending books row under All with an empty '
        'query', (tester) async {
      when(
        () => bookRepo.fetchTrendingBooks(),
      ).thenAnswer((_) async => const [_dune, _messiah, _children]);
      await pumpPage(tester);

      expect(
        find.byKey(const Key('discovery_trending_books_section')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('trending_book_openlibrary:OL893415W')),
        findsOneWidget,
      );
      expect(find.text('Trending books this week'), findsOneWidget);
    });

    testWidgets('should hide the trending books row when filters exclude '
        'books', (tester) async {
      when(
        () => bookRepo.fetchTrendingBooks(),
      ).thenAnswer((_) async => const [_dune, _messiah, _children]);
      searchProvider.setFilters(filters: const SearchFilters(minRating: 7));
      await pumpPage(tester);

      expect(
        find.byKey(const Key('discovery_trending_books_section')),
        findsNothing,
      );
    });

    testWidgets('should open the book page from a result', (tester) async {
      await pumpPage(tester);
      await search(tester, 'dune');

      await tester.tap(
        find.byKey(const ValueKey('discovery_book_openlibrary:OL893415W')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(BookDetailPage), findsOneWidget);
    });

    testWidgets('should add a book by hand from the Books chip', (
      tester,
    ) async {
      when(
        () => library.addBook(
          any(),
          source: any(named: 'source'),
          sourceId: any(named: 'sourceId'),
          status: any(named: 'status'),
        ),
      ).thenAnswer((invocation) async {
        final book = invocation.positionalArguments.first as Book;
        return LibraryBook(
          id: 7,
          source: invocation.namedArguments[#source] as String,
          sourceId: invocation.namedArguments[#sourceId] as String,
          title: book.title,
          authors: book.authors,
          pageCount: book.pageCount,
          isbn13: book.isbn,
          status: BookStatus.toRead,
          currentPage: 0,
          addedAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        );
      });
      await pumpPage(tester);
      await tester.tap(find.text('Books'));
      await tester.pumpAndSettle();
      when(
        () => bookRepo.searchBooks(any(), language: any(named: 'language')),
      ).thenAnswer((_) async => const []);
      await search(tester, 'Obscure tome');

      await tester.tap(find.byKey(const Key('discovery_empty_add_manual')));
      await tester.pumpAndSettle();
      expect(find.byType(ManualBookFormPage), findsOneWidget);
      expect(find.text('Obscure tome'), findsOneWidget);

      await tester.enterText(
        find.byKey(ManualBookFormPage.authorsFieldKey),
        'A. Writer, B. Writer',
      );
      await tester.enterText(find.byKey(ManualBookFormPage.pagesFieldKey), '0');
      await tester.tap(find.byKey(ManualBookFormPage.saveButtonKey));
      await tester.pumpAndSettle();
      expect(find.text('Enter a number of pages above 0'), findsOneWidget);

      await tester.enterText(
        find.byKey(ManualBookFormPage.pagesFieldKey),
        '212',
      );
      await tester.enterText(
        find.byKey(ManualBookFormPage.isbnFieldKey),
        '978-0-441-17271-9',
      );
      await tester.tap(find.byKey(ManualBookFormPage.saveButtonKey));
      await tester.pumpAndSettle();

      final saved =
          verify(
                () => library.addBook(
                  captureAny(),
                  source: 'manual',
                  sourceId: any(named: 'sourceId'),
                ),
              ).captured.single
              as Book;
      expect(saved.title, 'Obscure tome');
      expect(saved.authors, ['A. Writer', 'B. Writer']);
      expect(saved.pageCount, 212);
      expect(saved.isbn, '9780441172719');
      expect(find.byType(BookDetailPage), findsOneWidget);
    });
  });
}

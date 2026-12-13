import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/presentation/widgets/mixed_saga_section.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mediavore/l10n/generated/app_localizations.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

class MockSearchProvider extends Mock implements SearchProvider {}

void main() {
  group('MixedSagaSection', () {
    late MockSearchProvider mockSearchProvider;

    const tFilm1 = MediaItem(
      id: 101,
      title: 'The Fellowship of the Ring',
      overview: 'First adventure',
      releaseDate: '2001-12-19',
      collectionId: 119,
      collectionName: 'The Lord of the Rings Collection',
    );

    const tFilm2 = MediaItem(
      id: 102,
      title: 'The Two Towers',
      overview: 'Second adventure',
      releaseDate: '2002-12-18',
      collectionId: 119,
      collectionName: 'The Lord of the Rings Collection',
    );

    const tFilm3 = MediaItem(
      id: 103,
      title: 'The Return of the King',
      overview: 'Final adventure',
      releaseDate: '2003-12-17',
      collectionId: 119,
      collectionName: 'The Lord of the Rings Collection',
    );

    LibraryBook makeBook({
      int id = 1,
      String title = 'La Communauté de l\'Anneau',
      String? seriesName = 'Le Seigneur des Anneaux',
      double? seriesPosition,
      int? firstPublishYear = 1954,
      BookStatus status = BookStatus.toRead,
      List<BookRead> reads = const [],
    }) => LibraryBook(
      id: id,
      source: 'manual',
      sourceId: 'manual-$id',
      title: title,
      firstPublishYear: firstPublishYear,
      status: status,
      currentPage: 0,
      addedAt: DateTime(2026),
      updatedAt: DateTime(2026),
      seriesName: seriesName,
      seriesPosition: seriesPosition,
      reads: reads,
    );

    setUpAll(() {
      registerFallbackValue(MediaType.movie);
      registerFallbackValue(
        const MediaItem(id: 0, title: '', overview: '', releaseDate: ''),
      );
      registerFallbackValue(<MediaItem>[]);
    });

    setUp(() {
      mockSearchProvider = MockSearchProvider();
      when(() => mockSearchProvider.listNames).thenReturn(['watchlist']);
      when(
        () => mockSearchProvider.isItemInList(any(), any()),
      ).thenReturn(false);
      when(() => mockSearchProvider.getSeenCount(any())).thenReturn(0);
      when(
        () => mockSearchProvider.addAllToList(any(), any()),
      ).thenAnswer((_) async {});
    });

    Widget buildWidget({
      required String name,
      required List<LibraryBook> books,
      required List<MediaItem> films,
      required bool booksFirst,
      int? currentBookId,
      MediaItem? currentFilm,
      ValueChanged<LibraryBook>? onOpenBook,
      ValueChanged<MediaItem>? onOpenFilm,
      Locale locale = const Locale('fr'),
    }) {
      return ChangeNotifierProvider<SearchProvider>.value(
        value: mockSearchProvider,
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('fr'), Locale('en')],
          theme: AppPalette.paper.toThemeData(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: MixedSagaSection(
                name: name,
                books: books,
                films: films,
                booksFirst: booksFirst,
                currentBookId: currentBookId,
                currentFilm: currentFilm,
                onOpenBook: onOpenBook ?? (_) {},
                onOpenFilm: onOpenFilm ?? (_) {},
              ),
            ),
          ),
        ),
      );
    }

    String counterText(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(MixedSagaSection.counterKey)).data!;

    testWidgets('should render the header, both rows and the mixed counter', (
      tester,
    ) async {
      when(() => mockSearchProvider.getSeenCount(tFilm1)).thenReturn(1);

      await tester.pumpWidget(
        buildWidget(
          name: 'Le Seigneur des Anneaux',
          books: [
            makeBook(
              reads: [BookRead(id: 1, bookId: 1, finishedAt: DateTime(2026))],
            ),
            makeBook(id: 2, title: 'Les Deux Tours', seriesPosition: 2),
          ],
          films: [tFilm1, tFilm2],
          booksFirst: true,
          currentBookId: 1,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Saga · Le Seigneur des Anneaux'), findsOneWidget);
      expect(find.text('Livres'), findsOneWidget);
      expect(find.text('Films'), findsOneWidget);
      expect(counterText(tester), '1 film vu sur 2 · 1 livre lu sur 2');
      // A checkmark on the seen film and another on the read book.
      expect(find.byIcon(Icons.check_circle), findsNWidgets(2));
    });

    testWidgets('should put the books row first on the book page', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildWidget(
          name: 'S',
          books: [
            makeBook(),
            makeBook(id: 2, title: 'Deux'),
          ],
          films: [tFilm1, tFilm2],
          booksFirst: true,
        ),
      );
      await tester.pumpAndSettle();

      final booksY = tester.getTopLeft(find.text('Livres')).dy;
      final filmsY = tester.getTopLeft(find.text('Films')).dy;
      expect(booksY, lessThan(filmsY));
    });

    testWidgets('should put the films row first on the film page', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildWidget(
          name: 'S',
          books: [
            makeBook(),
            makeBook(id: 2, title: 'Deux'),
          ],
          films: [tFilm1, tFilm2],
          booksFirst: false,
          currentFilm: tFilm1,
        ),
      );
      await tester.pumpAndSettle();

      final filmsY = tester.getTopLeft(find.text('Films')).dy;
      final booksY = tester.getTopLeft(find.text('Livres')).dy;
      expect(filmsY, lessThan(booksY));
    });

    testWidgets('should show the read-only counter when there are no films', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildWidget(
          name: 'S',
          books: [
            makeBook(
              reads: [BookRead(id: 1, bookId: 1, finishedAt: DateTime(2026))],
            ),
            makeBook(id: 2, title: 'Deux'),
          ],
          films: const [],
          booksFirst: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(counterText(tester), '1 livre lu sur 2');
      expect(find.text('Films'), findsNothing);
      expect(find.byIcon(Icons.playlist_add), findsNothing);
    });

    testWidgets('should show the seen-only counter when there are no books', (
      tester,
    ) async {
      when(() => mockSearchProvider.getSeenCount(tFilm1)).thenReturn(1);

      await tester.pumpWidget(
        buildWidget(
          name: 'Le Seigneur des Anneaux',
          books: const [],
          films: [tFilm1, tFilm2],
          booksFirst: false,
          currentFilm: tFilm2,
        ),
      );
      await tester.pumpAndSettle();

      expect(counterText(tester), '1 film vu sur 2');
      expect(find.text('Livres'), findsNothing);
    });

    testWidgets('should badge the volume and mark a read book', (tester) async {
      await tester.pumpWidget(
        buildWidget(
          name: 'S',
          books: [
            makeBook(
              title: 'Dune',
              status: BookStatus.read,
              seriesPosition: 2.5,
            ),
            makeBook(id: 2, title: 'Deux', seriesPosition: 1),
          ],
          films: const [],
          booksFirst: true,
        ),
      );
      await tester.pumpAndSettle();

      // Badge numbers formatted without trailing .0 for integers.
      expect(
        find.descendant(
          of: find.byType(MixedSagaSection),
          matching: find.text('2.5'),
        ),
        findsOneWidget,
      );
      expect(find.text('1'), findsOneWidget);
      // A read book gets the checkmark.
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
    });

    testWidgets('should add the missing films to the target list only', (
      tester,
    ) async {
      // Film 1 is seen, film 2 is already in the target list.
      when(() => mockSearchProvider.getSeenCount(tFilm1)).thenReturn(1);
      when(
        () => mockSearchProvider.isItemInList(tFilm2, 'watchlist'),
      ).thenReturn(true);

      await tester.pumpWidget(
        buildWidget(
          name: 'S',
          books: [makeBook()],
          films: [tFilm1, tFilm2, tFilm3],
          booksFirst: false,
          currentFilm: tFilm1,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ajouter 1 film manquant à « À voir »'), findsOneWidget);

      await tester.tap(find.text('Ajouter 1 film manquant à « À voir »'));
      await tester.pumpAndSettle();

      verify(
        () => mockSearchProvider.addAllToList([tFilm3], 'watchlist'),
      ).called(1);
    });

    testWidgets('should open a book on tap and this one is the current book', (
      tester,
    ) async {
      LibraryBook? opened;
      final current = makeBook();
      final other = makeBook(id: 2, title: 'Les Deux Tours');

      await tester.pumpWidget(
        buildWidget(
          name: 'S',
          books: [current, other],
          films: const [],
          booksFirst: true,
          currentBookId: current.id,
          onOpenBook: (b) => opened = b,
        ),
      );
      await tester.pumpAndSettle();

      // The current book's banner says « Cette fiche ».
      expect(find.text('Cette fiche'), findsOneWidget);

      // The current book is not reopened on top of itself.
      await tester.tap(find.text(current.title).last);
      await tester.pumpAndSettle();
      expect(opened, isNull);

      await tester.tap(find.text('Les Deux Tours').last);
      await tester.pumpAndSettle();
      expect(opened, equals(other));
    });

    testWidgets('should not open the current film but open the others', (
      tester,
    ) async {
      MediaItem? opened;

      await tester.pumpWidget(
        buildWidget(
          name: 'S',
          books: const [],
          films: [tFilm1, tFilm2],
          booksFirst: false,
          currentFilm: tFilm1,
          onOpenFilm: (item) => opened = item,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cette fiche'), findsOneWidget);

      await tester.tap(find.text('The Fellowship of the Ring'));
      await tester.pumpAndSettle();
      expect(opened, isNull);

      await tester.tap(find.text('The Two Towers'));
      await tester.pumpAndSettle();
      expect(opened, equals(tFilm2));
    });

    testWidgets('should format the saga in English', (tester) async {
      when(() => mockSearchProvider.getSeenCount(tFilm1)).thenReturn(1);

      await tester.pumpWidget(
        buildWidget(
          name: 'Le Seigneur des Anneaux',
          books: [
            makeBook(
              reads: [BookRead(id: 1, bookId: 1, finishedAt: DateTime(2026))],
            ),
            makeBook(id: 2, title: 'Les Deux Tours'),
          ],
          films: [tFilm1, tFilm2],
          booksFirst: true,
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Saga · Le Seigneur des Anneaux'), findsOneWidget);
      expect(find.text('Books'), findsOneWidget);
      expect(find.text('Films'), findsOneWidget);
      expect(counterText(tester), '1 of 2 films seen · 1 of 2 books read');
    });
  });
}

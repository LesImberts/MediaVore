import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/features/books/domain/entities/adaptation_link.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_author.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/presentation/pages/author_page.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../helpers/mocks.dart';
import '../../../../helpers/pump_app.dart';

void main() {
  late MockBookRepository repository;
  late MockAdaptationRepository adaptationRepository;
  late MockBookLibraryRepository libraryRepository;

  setUpAll(() {
    // `any()` in the adaptations stubs below needs a concrete [LibraryBook].
    registerFallbackValue(
      LibraryBook(
        id: 0,
        source: 'openlibrary',
        sourceId: 'OL0W',
        title: '',
        status: BookStatus.toRead,
        currentPage: 0,
        addedAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ),
    );
  });

  setUp(() {
    repository = MockBookRepository();
    adaptationRepository = MockAdaptationRepository();
    libraryRepository = MockBookLibraryRepository();

    when(() => repository.fetchAuthor('/authors/OL79034A')).thenAnswer(
      (_) async =>
          const BookAuthor(key: '/authors/OL79034A', name: 'Frank Herbert'),
    );
    when(
      () => repository.fetchAuthorWorks('/authors/OL79034A'),
    ).thenAnswer((_) async => const []);
    when(() => libraryRepository.getBooks()).thenAnswer((_) async => const []);
    // The author page only reads the adaptation cache (`onlyCached: true`).
    when(
      () => adaptationRepository.adaptationsOfSource(
        source: any<String>(named: 'source'),
        sourceId: any<String>(named: 'sourceId'),
        isbn13: any<String?>(named: 'isbn13'),
        onlyCached: any(named: 'onlyCached'),
      ),
    ).thenAnswer((_) async => const []);
    when(
      () => adaptationRepository.adaptationsOfBook(
        any(),
        onlyCached: any(named: 'onlyCached'),
      ),
    ).thenAnswer((_) async => const []);
  });

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      testApp(
        AuthorPage(
          authorKey: '/authors/OL79034A',
          name: 'Frank Herbert',
          repository: repository,
          adaptationRepository: adaptationRepository,
          libraryRepository: libraryRepository,
        ),
        scaffold: false,
      ),
    );
    await tester.pumpAndSettle();
  }

  group('AuthorPage', () {
    testWidgets('should show the name, dates, bio and bibliography', (
      tester,
    ) async {
      when(() => repository.fetchAuthor('/authors/OL79034A')).thenAnswer(
        (_) async => const BookAuthor(
          key: '/authors/OL79034A',
          name: 'Frank Herbert',
          bio: 'Author of Dune.',
          photoUrl: 'https://covers.openlibrary.org/a/id/1-L.jpg',
          birthDate: '8 October 1920',
          deathDate: '11 February 1986',
        ),
      );
      when(() => repository.fetchAuthorWorks('/authors/OL79034A')).thenAnswer(
        (_) async => const [
          Book(
            openLibraryKey: '/works/OL893415W',
            title: 'Dune',
            publishYear: 1965,
          ),
        ],
      );

      await pumpPage(tester);

      expect(find.text('Frank Herbert'), findsWidgets);
      expect(find.text('8 October 1920 – 11 February 1986'), findsOneWidget);
      expect(find.text('Author of Dune.'), findsOneWidget);
      expect(find.text('Biography'), findsOneWidget);
      expect(find.text('Bibliography'), findsOneWidget);
      // The work title appears in the cover and in the row.
      expect(find.text('Dune'), findsWidgets);
      expect(find.text('1965'), findsOneWidget);
    });

    testWidgets('should show which works are in the library and read', (
      tester,
    ) async {
      when(() => repository.fetchAuthorWorks('/authors/OL79034A')).thenAnswer(
        (_) async => const [
          Book(openLibraryKey: '/works/OL893415W', title: 'Dune'),
          Book(openLibraryKey: '/works/OL893531W', title: 'Dune Messiah'),
        ],
      );
      when(() => libraryRepository.getBooks()).thenAnswer(
        (_) async => [
          LibraryBook(
            id: 1,
            source: 'openlibrary',
            sourceId: 'OL893415W',
            title: 'Dune',
            status: BookStatus.read,
            currentPage: 0,
            addedAt: DateTime(2026),
            updatedAt: DateTime(2026),
          ),
          LibraryBook(
            id: 2,
            source: 'openlibrary',
            sourceId: 'OL893531W',
            title: 'Dune Messiah',
            status: BookStatus.read,
            currentPage: 0,
            addedAt: DateTime(2026),
            updatedAt: DateTime(2026),
            reads: [BookRead(id: 1, bookId: 2, finishedAt: DateTime(2026, 6))],
          ),
        ],
      );

      await pumpPage(tester);

      // Dune is in the library but not read; Dune Messiah is read.
      expect(find.text('To read'), findsOneWidget);
      expect(find.text('Read'), findsOneWidget);
      expect(find.text('1 of 2 seen or read'), findsOneWidget);
    });

    testWidgets('should show a work as read when only its ISBN matches the '
        'library', (tester) async {
      when(() => repository.fetchAuthorWorks('/authors/OL79034A')).thenAnswer(
        (_) async => const [
          Book(
            openLibraryKey: '/works/OL893415W',
            title: 'Dune',
            isbn: '9780441172719',
          ),
        ],
      );
      when(() => libraryRepository.getBooks()).thenAnswer(
        (_) async => [
          LibraryBook(
            id: 1,
            source: 'isbn',
            sourceId: '9780441172719',
            isbn13: '9780441172719',
            title: 'Dune',
            status: BookStatus.read,
            currentPage: 0,
            addedAt: DateTime(2026),
            updatedAt: DateTime(2026),
            reads: [BookRead(id: 1, bookId: 1, finishedAt: DateTime(2026, 6))],
          ),
        ],
      );

      await pumpPage(tester);

      expect(find.text('Read'), findsOneWidget);
      expect(find.text('1 of 1 seen or read'), findsOneWidget);
    });

    testWidgets('should show the empty message when the author has no works', (
      tester,
    ) async {
      await pumpPage(tester);

      expect(find.text('No work found for this author.'), findsOneWidget);
    });

    testWidgets('should show the adaptations of the works with a seen count', (
      tester,
    ) async {
      when(() => repository.fetchAuthorWorks('/authors/OL79034A')).thenAnswer(
        (_) async => const [
          Book(openLibraryKey: '/works/OL893415W', title: 'Dune'),
          Book(openLibraryKey: '/works/OL893531W', title: 'Dune Messiah'),
        ],
      );
      when(
        () => adaptationRepository.adaptationsOfSource(
          source: any<String>(named: 'source'),
          sourceId: any<String>(named: 'sourceId'),
          isbn13: any<String?>(named: 'isbn13'),
          onlyCached: any(named: 'onlyCached'),
        ),
      ).thenAnswer(
        (_) async => [
          const AdaptationLink(
            tmdbId: 841,
            type: MediaType.movie,
            title: 'Dune',
            year: 1984,
          ),
          const AdaptationLink(
            tmdbId: 693134,
            type: MediaType.movie,
            title: 'Dune: Part Two',
            year: 2024,
          ),
        ],
      );

      await pumpPage(tester);

      expect(find.text('Adaptations'), findsOneWidget);
      expect(find.text('Dune'), findsWidgets);
      expect(find.text('Movie · Dune: Part Two (2024)'), findsOneWidget);
      // One merged counter: nothing read, nothing seen, 2 works + 2
      // adaptations = 4 entries shown.
      expect(find.text('0 of 4 seen or read'), findsOneWidget);
    });

    testWidgets(
      'should show the manual adaptations of a library book whose key is not '
      'in the works list',
      (tester) async {
        when(() => repository.fetchAuthorWorks('/authors/OL79034A')).thenAnswer(
          (_) async => const [
            Book(openLibraryKey: '/works/OL999W', title: 'Heretics of Dune'),
          ],
        );
        when(() => libraryRepository.getBooks()).thenAnswer(
          (_) async => [
            // Stored under an ISBN and with the bare author key, so it is
            // never matched by `source:sourceId` against the works list.
            LibraryBook(
              id: 7,
              source: 'isbn',
              sourceId: '9780441172719',
              title: 'Children of Dune',
              authorIds: ['OL79034A'],
              status: BookStatus.read,
              currentPage: 0,
              addedAt: DateTime(2026),
              updatedAt: DateTime(2026),
              reads: [
                BookRead(id: 1, bookId: 7, finishedAt: DateTime(2026, 6)),
              ],
              linkedMedia: ['438631:movie'],
            ),
          ],
        );
        when(
          () => adaptationRepository.adaptationsOfBook(
            any(),
            onlyCached: any(named: 'onlyCached'),
          ),
        ).thenAnswer(
          (_) async => const [
            AdaptationLink(tmdbId: 438631, type: MediaType.movie, manual: true),
          ],
        );

        await pumpPage(tester);

        // "Children of Dune" is not among the listed works, yet its manual
        // link shows in the adaptations section.
        expect(find.text('Heretics of Dune'), findsWidgets);
        expect(find.text('Children of Dune'), findsNothing);
        expect(
          find.byKey(const ValueKey('adaptation_438631:movie')),
          findsOneWidget,
        );
        // Nothing read, nothing seen, 1 work + 1 adaptation.
        expect(find.text('0 of 2 seen or read'), findsOneWidget);
      },
    );

    testWidgets('should show the empty message when no work has adaptations', (
      tester,
    ) async {
      when(() => repository.fetchAuthorWorks('/authors/OL79034A')).thenAnswer(
        (_) async => const [
          Book(openLibraryKey: '/works/OL893415W', title: 'Dune'),
        ],
      );

      await pumpPage(tester);

      expect(find.text('Adaptations'), findsOneWidget);
      expect(find.text('No film or series linked yet.'), findsOneWidget);
      // Only the merged header badge renders "0 of 1 seen or read".
      expect(find.text('0 of 1 seen or read'), findsOneWidget);
    });

    testWidgets('should show the error state and recovers on retry', (
      tester,
    ) async {
      when(
        () => repository.fetchAuthor('/authors/OL79034A'),
      ).thenThrow(Exception('offline'));
      when(
        () => repository.fetchAuthorWorks('/authors/OL79034A'),
      ).thenThrow(Exception('offline'));

      await pumpPage(tester);

      expect(find.text('Could not load this author.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      when(() => repository.fetchAuthor('/authors/OL79034A')).thenAnswer(
        (_) async =>
            const BookAuthor(key: '/authors/OL79034A', name: 'Frank Herbert'),
      );
      when(
        () => repository.fetchAuthorWorks('/authors/OL79034A'),
      ).thenAnswer((_) async => const []);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Could not load this author.'), findsNothing);
      expect(find.text('No work found for this author.'), findsOneWidget);
    });

    testWidgets('should show the initials placeholder instead of a network '
        'photo in tests', (tester) async {
      when(() => repository.fetchAuthor('/authors/OL79034A')).thenAnswer(
        (_) async => const BookAuthor(
          key: '/authors/OL79034A',
          name: 'Frank Herbert',
          photoUrl: 'https://covers.openlibrary.org/a/id/1-L.jpg',
        ),
      );

      await pumpPage(tester);

      expect(find.text('FH'), findsOneWidget);
    });
  });
}

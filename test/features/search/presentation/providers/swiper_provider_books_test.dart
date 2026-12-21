import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_details.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/domain/entities/seen_item.dart';
import 'package:mediavore/core/widgets/media_kind.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/media_details/data/models/swipe_decision_model.dart';
import 'package:mediavore/features/search/presentation/providers/swiper_provider.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../helpers/mocks.dart';

void main() {
  late MockMediaRepository repo;
  late MockBookRepository bookRepo;
  late MockBookLibraryRepository bookLibrary;
  late SwiperProvider provider;

  const tBook1 = Book(
    openLibraryKey: '/works/OL1W',
    title: 'Book One',
    authors: ['Author One'],
    publishYear: 2001,
  );
  const tBook2 = Book(
    openLibraryKey: '/works/OL2W',
    title: 'Book Two',
    authors: ['Author Two'],
    publishYear: 2002,
  );
  const tBook3 = Book(
    openLibraryKey: '/works/OL3W',
    title: 'Book Three',
    authors: ['Author Three'],
    publishYear: 2003,
  );
  const tBook4 = Book(
    openLibraryKey: '/works/OL4W',
    title: 'Book Four',
    authors: ['Author Four'],
    publishYear: 2004,
  );
  const tBook5 = Book(
    openLibraryKey: '/works/OL5W',
    title: 'Book Five',
    authors: ['Author Five'],
    publishYear: 2005,
  );

  final tLibraryBook = LibraryBook(
    id: 1,
    source: 'openlibrary',
    sourceId: 'OL1W',
    title: 'Book One',
    status: BookStatus.toRead,
    currentPage: 0,
    addedAt: DateTime(2024),
    updatedAt: DateTime(2024),
  );

  setUpAll(() {
    registerFallbackValue(MediaType.movie);
    registerFallbackValue(const Book(title: ''));
    registerFallbackValue(BookStatus.toRead);
    registerFallbackValue(tLibraryBook);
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
        decidedAt: DateTime(2024),
      ),
    );
  });

  setUp(() {
    repo = MockMediaRepository();
    bookRepo = MockBookRepository();
    bookLibrary = MockBookLibraryRepository();

    when(() => repo.getDecidedTmdbIds()).thenAnswer((_) async => <int>{});
    when(
      () => repo.getSwipeDecisions(),
    ).thenAnswer((_) async => <SwipeDecisionModel>[]);
    when(() => repo.recordSwipeDecision(any())).thenAnswer((_) async {});
    when(() => repo.undoLastSwipeDecision()).thenAnswer((_) async => null);
    when(() => bookLibrary.getBooks()).thenAnswer((_) async => <LibraryBook>[]);

    provider = SwiperProvider(
      repo,
      bookRepository: bookRepo,
      bookLibraryRepository: bookLibrary,
    );
  });

  void seedTrending(List<Book> books) {
    when(() => bookRepo.fetchTrendingBooks()).thenAnswer((_) async => books);
  }

  void stubAddBook({LibraryBook? result}) {
    when(
      () => bookLibrary.addBook(
        any(),
        source: any(named: 'source'),
        sourceId: any(named: 'sourceId'),
        status: any(named: 'status'),
      ),
    ).thenAnswer((_) async => result ?? tLibraryBook);
  }

  group('book deck', () {
    test('should fill the deck with book cards when init runs with the Books '
        'filter', () async {
      seedTrending([tBook1, tBook2, tBook3]);

      await provider.init(filter: MediaKind.book);

      expect(provider.candidates, hasLength(3));
      expect(provider.candidates.every((c) => c.isBook), isTrue);
      expect(provider.candidates.map((c) => c.title), [
        'Book One',
        'Book Two',
        'Book Three',
      ]);
      expect(provider.currentCandidate!.book!.authors, ['Author One']);
    });

    test(
      'should keep a book decided in an earlier session out of the deck',
      () async {
        when(() => repo.getSwipeDecisions()).thenAnswer(
          (_) async => [
            SwipeDecisionModel(
              tmdbId: 0,
              mediaType: 'book',
              title: 'Book One',
              decision: 'added',
              decidedAt: DateTime(2024),
              source: 'openlibrary',
              sourceId: 'OL1W',
            ),
          ],
        );
        seedTrending([tBook1, tBook2]);

        await provider.init(filter: MediaKind.book);

        expect(provider.candidates.map((c) => c.title), ['Book Two']);
      },
    );

    test('should keep a book already in the library out of the deck', () async {
      when(
        () => bookLibrary.getBooks(),
      ).thenAnswer((_) async => [tLibraryBook]);
      seedTrending([tBook1, tBook2]);

      await provider.init(filter: MediaKind.book);

      expect(provider.candidates.map((c) => c.title), ['Book Two']);
    });

    test('should keep a book whose ISBN is in the library under another source '
        'out of the deck', () async {
      when(() => bookLibrary.getBooks()).thenAnswer(
        (_) async => [
          LibraryBook(
            id: 3,
            source: 'isbn',
            sourceId: '9780441172719',
            isbn13: '9780441172719',
            title: 'Dune',
            status: BookStatus.toRead,
            currentPage: 0,
            addedAt: DateTime(2024),
            updatedAt: DateTime(2024),
          ),
        ],
      );
      seedTrending([
        const Book(
          openLibraryKey: '/works/OL42W',
          title: 'Dune',
          isbn: '9780441172719',
        ),
        tBook2,
      ]);

      await provider.init(filter: MediaKind.book);

      expect(provider.candidates.map((c) => c.title), ['Book Two']);
    });

    test(
      'should propose a book after every three titles in the All filter',
      () async {
        const movie1 = MediaItem(
          id: 101,
          title: 'Movie 101',
          overview: '',
          releaseDate: '2023-01-01',
        );
        const movie2 = MediaItem(
          id: 102,
          title: 'Movie 102',
          overview: '',
          releaseDate: '2023-01-01',
        );
        const movie3 = MediaItem(
          id: 103,
          title: 'Movie 103',
          overview: '',
          releaseDate: '2023-01-01',
        );
        when(
          () => repo.discoverMedia(
            type: any(named: 'type'),
            page: any(named: 'page'),
          ),
        ).thenAnswer((_) async => [movie1, movie2, movie3]);
        when(
          () => repo.getMediaDetails(any(), type: any(named: 'type')),
        ).thenAnswer(
          (invocation) async => MediaDetails(
            item: invocation.positionalArguments.first as MediaItem,
            cast: const [],
          ),
        );
        seedTrending([tBook1, tBook2, tBook3]);

        await provider.init();

        expect(provider.candidates, hasLength(4));
        expect(provider.candidates.take(3).every((c) => !c.isBook), isTrue);
        expect(provider.candidates[3].isBook, isTrue);
        expect(provider.candidates[3].title, 'Book One');
      },
    );
  });

  group('book decisions', () {
    test('swipeRight on a book should add it to the library as to-read and '
        'record the decision', () async {
      stubAddBook();
      seedTrending([tBook1]);

      await provider.init(filter: MediaKind.book);
      expect(provider.currentCandidate!.isBook, isTrue);

      await provider.swipeRight('watchlist');

      verify(
        () => bookLibrary.addBook(
          tBook1,
          source: 'openlibrary',
          sourceId: 'OL1W',
          status: BookStatus.toRead,
        ),
      ).called(1);
      verify(
        () => repo.recordSwipeDecision(
          any(
            that: isA<SwipeDecisionModel>()
                .having((d) => d.mediaType, 'mediaType', 'book')
                .having((d) => d.tmdbId, 'tmdbId', 0)
                .having((d) => d.decision, 'decision', 'added')
                .having((d) => d.source, 'source', 'openlibrary')
                .having((d) => d.sourceId, 'sourceId', 'OL1W'),
          ),
        ),
      ).called(1);
      expect(provider.sessionAddedCount, 1);
      expect(provider.sessionDiscardedCount, 0);
    });

    test('swipeLeft on a book should record a discarded decision', () async {
      seedTrending([tBook1]);

      await provider.init(filter: MediaKind.book);
      await provider.swipeLeft();

      verifyNever(
        () => bookLibrary.addBook(
          any(),
          source: any(named: 'source'),
          sourceId: any(named: 'sourceId'),
          status: any(named: 'status'),
        ),
      );
      verify(
        () => repo.recordSwipeDecision(
          any(
            that: isA<SwipeDecisionModel>()
                .having((d) => d.mediaType, 'mediaType', 'book')
                .having((d) => d.decision, 'decision', 'discarded'),
          ),
        ),
      ).called(1);
      expect(provider.sessionDiscardedCount, 1);
    });

    test('swipeSeen on a book should fall back to discarding it', () async {
      seedTrending([tBook1]);

      await provider.init(filter: MediaKind.book);
      await provider.swipeSeen();

      verifyNever(() => repo.markAsSeen(any()));
      verify(
        () => repo.recordSwipeDecision(
          any(
            that: isA<SwipeDecisionModel>()
                .having((d) => d.mediaType, 'mediaType', 'book')
                .having((d) => d.decision, 'decision', 'discarded'),
          ),
        ),
      ).called(1);
      expect(provider.sessionDiscardedCount, 1);
    });

    test('should not re-offer books discarded during the session', () async {
      seedTrending([tBook1, tBook2, tBook3, tBook4, tBook5]);

      await provider.init(filter: MediaKind.book);
      expect(provider.candidates, hasLength(4));

      // Discarding two cards refills the deck from the same trending list;
      // the discarded books must not come back.
      await provider.swipeLeft();
      await provider.swipeLeft();
      await pumpEventQueue();

      final titles = provider.candidates.map((c) => c.title).toList();
      expect(titles, isNot(contains('Book One')));
      expect(titles, isNot(contains('Book Two')));
      expect(titles, contains('Book Five'));
    });

    test('undoLastDecision after adding a book should restore the card and '
        'remove the book from the library', () async {
      stubAddBook();
      seedTrending([tBook1]);

      await provider.init(filter: MediaKind.book);
      await provider.swipeRight('watchlist');
      expect(provider.currentCandidate, isNull);
      expect(provider.sessionAddedCount, 1);

      when(() => repo.undoLastSwipeDecision()).thenAnswer(
        (_) async => SwipeDecisionModel(
          isarId: 9,
          tmdbId: 0,
          mediaType: 'book',
          title: 'Book One',
          decision: 'added',
          decidedAt: DateTime(2024),
          source: 'openlibrary',
          sourceId: 'OL1W',
        ),
      );
      when(
        () => bookLibrary.findBySource('openlibrary', 'OL1W'),
      ).thenAnswer((_) async => tLibraryBook);
      when(() => bookLibrary.removeBook(1)).thenAnswer((_) async {});

      final result = await provider.undoLastDecision();

      expect(result, isNotNull);
      expect(result!.decision, 'added');
      expect(result.restoredCandidate.isBook, isTrue);
      expect(provider.currentCandidate!.isBook, isTrue);
      expect(provider.sessionAddedCount, 0);
      verify(() => bookLibrary.removeBook(1)).called(1);
      verifyNever(() => repo.removeFromList(any(), any(), any()));
    });

    test('undoLastDecision should keep an existing entry that the swipe only '
        'matched by ISBN', () async {
      // Entry added elsewhere, under another key, after the deck was loaded.
      stubAddBook(
        result: LibraryBook(
          id: 3,
          source: 'isbn',
          sourceId: '9780441172719',
          isbn13: '9780441172719',
          title: 'Dune',
          status: BookStatus.read,
          currentPage: 0,
          addedAt: DateTime(2024),
          updatedAt: DateTime(2024),
        ),
      );
      seedTrending([
        const Book(
          openLibraryKey: '/works/OL42W',
          title: 'Dune',
          isbn: '9780441172719',
        ),
      ]);
      await provider.init(filter: MediaKind.book);
      await provider.swipeRight('watchlist');

      when(() => repo.undoLastSwipeDecision()).thenAnswer(
        (_) async => SwipeDecisionModel(
          isarId: 9,
          tmdbId: 0,
          mediaType: 'book',
          title: 'Dune',
          decision: 'added',
          decidedAt: DateTime(2024),
          source: 'openlibrary',
          sourceId: 'OL42W',
        ),
      );
      when(
        () => bookLibrary.findBySource('openlibrary', 'OL42W'),
      ).thenAnswer((_) async => null);

      await provider.undoLastDecision();

      verify(() => bookLibrary.findBySource('openlibrary', 'OL42W')).called(1);
      verifyNever(() => bookLibrary.removeBook(any()));
    });

    test('undoLastDecision after discarding a book should restore the card '
        'without touching the library', () async {
      seedTrending([tBook1]);

      await provider.init(filter: MediaKind.book);
      await provider.swipeLeft();
      expect(provider.sessionDiscardedCount, 1);

      when(() => repo.undoLastSwipeDecision()).thenAnswer(
        (_) async => SwipeDecisionModel(
          isarId: 9,
          tmdbId: 0,
          mediaType: 'book',
          title: 'Book One',
          decision: 'discarded',
          decidedAt: DateTime(2024),
          source: 'openlibrary',
          sourceId: 'OL1W',
        ),
      );

      final result = await provider.undoLastDecision();

      expect(result, isNotNull);
      expect(result!.decision, 'discarded');
      expect(provider.currentCandidate!.isBook, isTrue);
      expect(provider.sessionDiscardedCount, 0);
      verifyNever(() => bookLibrary.removeBook(any()));
      verifyNever(() => bookLibrary.findBySource(any(), any()));
    });
  });
}

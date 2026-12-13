import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_details.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/features/books/domain/entities/adaptation_link.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/domain/services/mixed_saga_resolver.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../helpers/mocks.dart';

void main() {
  late MockBookLibraryRepository library;
  late MockAdaptationRepository adaptations;
  late MockMediaRepository media;
  late MixedSagaResolver resolver;

  LibraryBook makeBook({
    int id = 1,
    String title = 'Dune',
    String? seriesName = 'Le Cycle de Dune',
    double? seriesPosition,
    int? firstPublishYear = 1965,
  }) => LibraryBook(
    id: id,
    source: 'manual',
    sourceId: 'manual-$id',
    title: title,
    firstPublishYear: firstPublishYear,
    status: BookStatus.toRead,
    currentPage: 0,
    addedAt: DateTime(2026),
    updatedAt: DateTime(2026),
    seriesName: seriesName,
    seriesPosition: seriesPosition,
  );

  MediaItem makeFilm({
    int id = 1,
    String title = 'Dune',
    int? collectionId = 119,
    String? collectionName = 'Dune Collection',
    String releaseDate = '2021-10-22',
  }) => MediaItem(
    id: id,
    title: title,
    overview: '',
    releaseDate: releaseDate,
    collectionId: collectionId,
    collectionName: collectionName,
  );

  setUp(() {
    library = MockBookLibraryRepository();
    adaptations = MockAdaptationRepository();
    media = MockMediaRepository();
    resolver = MixedSagaResolver(
      libraryRepository: library,
      adaptationRepository: adaptations,
      mediaRepository: media,
    );
  });

  setUpAll(() {
    // `any()` in the adaptation stubs below needs a concrete [LibraryBook].
    registerFallbackValue(
      LibraryBook(
        id: 0,
        source: 'manual',
        sourceId: 'manual-0',
        title: '',
        status: BookStatus.toRead,
        currentPage: 0,
        addedAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ),
    );
  });

  group('MixedSagaResolver.forBook', () {
    test('should return null when the book has no series', () async {
      final book = makeBook(seriesName: null);

      final saga = await resolver.forBook(book);

      expect(saga, isNull);
      verifyNever(() => library.getBooks());
    });

    test('should name the saga after the cycle and keep books when no film '
        'collection is known', () async {
      final dune = makeBook();
      final sandworms = makeBook(
        id: 2,
        title: 'Dune: Sandworms',
        seriesName: 'le cycle de dune',
        seriesPosition: 2,
      );
      when(() => library.getBooks()).thenAnswer((_) async => [sandworms, dune]);
      when(
        () => adaptations.adaptationsOfBook(
          any(),
          onlyCached: any(named: 'onlyCached'),
        ),
      ).thenAnswer((_) async => const []);

      final saga = await resolver.forBook(dune);

      expect(saga, isNotNull);
      expect(saga!.name, 'Le Cycle de Dune');
      expect(saga.collectionName, isNull);
      expect(saga.films, isEmpty);
      // Sandworms has a position, Dune none: position null sorts last.
      expect(saga.books.map((b) => b.id), [2, 1]);
    });

    test(
      'should sort the cycle: position first, then year, then title',
      () async {
        final a = makeBook(
          title: 'A',
          seriesName: 'S',
          seriesPosition: 2,
          firstPublishYear: 1990,
        );
        final b = makeBook(
          id: 2,
          title: 'B',
          seriesName: ' S ',
          seriesPosition: 1,
          firstPublishYear: 2000,
        );
        final c = makeBook(
          id: 3,
          title: 'C',
          seriesName: 's',
          firstPublishYear: 1980,
        );
        when(() => library.getBooks()).thenAnswer((_) async => [a, b, c]);
        when(
          () => adaptations.adaptationsOfBook(
            any(),
            onlyCached: any(named: 'onlyCached'),
          ),
        ).thenAnswer((_) async => const []);

        final saga = await resolver.forBook(b);

        expect(saga!.books.map((book) => book.id), [2, 1, 3]);
      },
    );

    test('should use the TMDB collection name and films when known', () async {
      final dune = makeBook();
      when(() => library.getBooks()).thenAnswer((_) async => [dune]);
      when(
        () => adaptations.adaptationsOfBook(
          any(),
          onlyCached: any(named: 'onlyCached'),
        ),
      ).thenAnswer(
        (_) async => const [
          AdaptationLink(tmdbId: 438631, type: MediaType.movie),
        ],
      );
      final partOne = makeFilm(id: 438631);
      final partTwo = makeFilm(
        id: 438632,
        title: 'Dune: Part Two',
        releaseDate: '2024-03-01',
      );
      when(() => media.getMediaDetails(438631)).thenAnswer(
        (_) async => MediaDetails(
          item: partOne,
          cast: const [],
          collection: [partOne, partTwo],
        ),
      );

      final saga = await resolver.forBook(dune);

      expect(saga!.name, 'Dune Collection');
      expect(saga.collectionName, 'Dune Collection');
      expect(saga.films.map((f) => f.id), [438631, 438632]);
    });

    test('should stay silent and keep the books when details fail', () async {
      final dune = makeBook();
      when(() => library.getBooks()).thenAnswer((_) async => [dune]);
      when(
        () => adaptations.adaptationsOfBook(
          any(),
          onlyCached: any(named: 'onlyCached'),
        ),
      ).thenAnswer(
        (_) async => const [
          AdaptationLink(tmdbId: 438631, type: MediaType.movie),
        ],
      );
      when(() => media.getMediaDetails(438631)).thenThrow(Exception('offline'));

      final saga = await resolver.forBook(dune);

      expect(saga, isNotNull);
      expect(saga!.name, 'Le Cycle de Dune');
      expect(saga.films, isEmpty);
    });

    test('should pick the collection with the most linked films, tie broken by '
        'the smallest collectionId', () async {
      final dune = makeBook();
      when(() => library.getBooks()).thenAnswer((_) async => [dune]);
      when(
        () => adaptations.adaptationsOfBook(
          any(),
          onlyCached: any(named: 'onlyCached'),
        ),
      ).thenAnswer(
        (_) async => const [
          AdaptationLink(tmdbId: 10, type: MediaType.movie),
          AdaptationLink(tmdbId: 11, type: MediaType.movie),
          AdaptationLink(tmdbId: 20, type: MediaType.movie),
        ],
      );
      // Collection 119 holds the two most-linked films, 120 only one.
      when(() => media.getMediaDetails(10)).thenAnswer(
        (_) async => MediaDetails(
          item: makeFilm(id: 10),
          cast: const [],
          collection: [makeFilm(id: 10), makeFilm(id: 11)],
        ),
      );
      when(() => media.getMediaDetails(11)).thenAnswer(
        (_) async => MediaDetails(
          item: makeFilm(id: 11),
          cast: const [],
          collection: [makeFilm(id: 10), makeFilm(id: 11)],
        ),
      );
      when(() => media.getMediaDetails(20)).thenAnswer(
        (_) async => MediaDetails(
          item: makeFilm(id: 20, collectionId: 120),
          cast: const [],
          collection: [makeFilm(id: 20, collectionId: 120)],
        ),
      );

      final saga = await resolver.forBook(dune);

      expect(saga!.collectionName, 'Dune Collection');
      expect(saga.films.map((f) => f.id), [10, 11]);
    });
    test(
      'should read the collection from the linked film, since TMDB '
      'collection parts carry no collection id, and look it up once',
      () async {
        final dune = makeBook();
        when(() => library.getBooks()).thenAnswer((_) async => [dune]);
        when(
          () => adaptations.adaptationsOfBook(
            any(),
            onlyCached: any(named: 'onlyCached'),
          ),
        ).thenAnswer(
          (_) async => const [
            AdaptationLink(tmdbId: 10, type: MediaType.movie),
            AdaptationLink(tmdbId: 11, type: MediaType.movie),
          ],
        );
        // Parts as returned by `/collection/{id}`: no `belongs_to_collection`.
        final parts = [
          makeFilm(id: 10, collectionId: null, collectionName: null),
          makeFilm(
            id: 11,
            releaseDate: '2024-03-01',
            collectionId: null,
            collectionName: null,
          ),
        ];
        when(() => media.getMediaDetails(10)).thenAnswer(
          (_) async => MediaDetails(
            item: makeFilm(id: 10),
            cast: const [],
            collection: parts,
          ),
        );

        final saga = await resolver.forBook(dune);

        expect(saga!.collectionName, 'Dune Collection');
        expect(saga.films.map((f) => f.id), [10, 11]);
        verifyNever(() => media.getMediaDetails(11));
      },
    );

    test('should break a tie between collections by the smallest id', () async {
      final dune = makeBook();
      when(() => library.getBooks()).thenAnswer((_) async => [dune]);
      when(
        () => adaptations.adaptationsOfBook(
          any(),
          onlyCached: any(named: 'onlyCached'),
        ),
      ).thenAnswer(
        (_) async => const [
          AdaptationLink(tmdbId: 30, type: MediaType.movie),
          AdaptationLink(tmdbId: 20, type: MediaType.movie),
        ],
      );
      when(() => media.getMediaDetails(30)).thenAnswer(
        (_) async => MediaDetails(
          item: makeFilm(id: 30, collectionId: 130, collectionName: 'B'),
          cast: const [],
          collection: [makeFilm(id: 30, collectionId: null)],
        ),
      );
      when(() => media.getMediaDetails(20)).thenAnswer(
        (_) async => MediaDetails(
          item: makeFilm(id: 20, collectionId: 120, collectionName: 'A'),
          cast: const [],
          collection: [makeFilm(id: 20, collectionId: null)],
        ),
      );

      final saga = await resolver.forBook(dune);

      expect(saga!.collectionName, 'A');
      expect(saga.films.map((f) => f.id), [20]);
    });
  });

  group('MixedSagaResolver.booksForCollection', () {
    test('should only use the cache to link books to the collection', () async {
      final dune = makeBook(seriesName: null);
      final partOne = makeFilm(id: 438631);
      final partTwo = makeFilm(id: 438632);
      final collection = [partOne, partTwo];

      when(() => library.getBooks()).thenAnswer((_) async => [dune]);
      when(
        () => adaptations.adaptationsOfBook(
          any(),
          onlyCached: any(named: 'onlyCached'),
        ),
      ).thenAnswer(
        (_) async => const [
          AdaptationLink(tmdbId: 438631, type: MediaType.movie),
          AdaptationLink(tmdbId: 999, type: MediaType.tv),
        ],
      );

      final books = await resolver.booksForCollection(collection);

      expect(books.map((b) => b.id), [1]);
      verify(
        () => adaptations.adaptationsOfBook(dune, onlyCached: true),
      ).called(1);
    });

    test('should expand a linked book to its whole cycle, sorted', () async {
      final dune = makeBook(seriesPosition: 1);
      final sandworms = makeBook(
        id: 2,
        title: 'Dune: Sandworms',
        seriesPosition: 2,
      );
      final other = makeBook(id: 3, title: 'Other', seriesName: null);
      final collection = [makeFilm(id: 10)];

      when(
        () => library.getBooks(),
      ).thenAnswer((_) async => [dune, sandworms, other]);
      when(
        () => adaptations.adaptationsOfBook(
          dune,
          onlyCached: any(named: 'onlyCached'),
        ),
      ).thenAnswer(
        (_) async => const [AdaptationLink(tmdbId: 10, type: MediaType.movie)],
      );
      when(
        () => adaptations.adaptationsOfBook(
          sandworms,
          onlyCached: any(named: 'onlyCached'),
        ),
      ).thenAnswer((_) async => const []);
      when(
        () => adaptations.adaptationsOfBook(
          other,
          onlyCached: any(named: 'onlyCached'),
        ),
      ).thenAnswer((_) async => const []);

      final books = await resolver.booksForCollection(collection);

      expect(books.map((b) => b.id), [1, 2]);
    });

    test('should ignore a book linked only by a TV series', () async {
      final book = makeBook(seriesName: null);
      when(() => library.getBooks()).thenAnswer((_) async => [book]);
      when(
        () => adaptations.adaptationsOfBook(
          any(),
          onlyCached: any(named: 'onlyCached'),
        ),
      ).thenAnswer(
        (_) async => const [AdaptationLink(tmdbId: 10, type: MediaType.tv)],
      );

      final books = await resolver.booksForCollection([makeFilm(id: 10)]);

      expect(books, isEmpty);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/features/books/data/datasources/adaptation_cache.dart';
import 'package:mediavore/features/books/data/models/wikidata_models.dart';
import 'package:mediavore/features/books/data/repositories/adaptation_repository_impl.dart';
import 'package:mediavore/features/books/domain/entities/adaptation_link.dart';
import 'package:mediavore/features/books/domain/entities/book_sources.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/domain/entities/source_book_link.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/mocks.dart';

void main() {
  const openLibrarySource = BookSources.openLibrary;

  late MockWikidataDataSource wikidata;
  late MockAdaptationCache cache;
  late MockBookLibraryRepository library;
  late AdaptationRepositoryImpl repository;

  setUp(() {
    wikidata = MockWikidataDataSource();
    cache = MockAdaptationCache();
    library = MockBookLibraryRepository();
    repository = AdaptationRepositoryImpl(
      wikidataDataSource: wikidata,
      cache: cache,
      libraryRepository: library,
      localeService: FakeLocaleService(),
    );

    when(() => library.getBooks()).thenAnswer((_) async => <LibraryBook>[]);
    when(() => cache.readAdaptations(any())).thenReturn(null);
    when(() => cache.readSourceBooks(any())).thenReturn(null);
    when(() => cache.writeAdaptations(any(), any())).thenAnswer((_) async {});
    when(() => cache.writeAdaptationsFailure(any())).thenAnswer((_) async {});
    when(() => cache.writeSourceBooks(any(), any())).thenAnswer((_) async {});
    when(() => cache.writeSourceBooksFailure(any())).thenAnswer((_) async {});
    when(
      () => wikidata.findAdaptations(
        openLibraryWorkId: any(named: 'openLibraryWorkId'),
        isbn13: any(named: 'isbn13'),
        language: any(named: 'language'),
      ),
    ).thenAnswer((_) async => const <WikidataAdaptation>[]);
    when(
      () => wikidata.findSourceBooks(
        tmdbId: any(named: 'tmdbId'),
        isTv: any(named: 'isTv'),
        language: any(named: 'language'),
      ),
    ).thenAnswer((_) async => const <WikidataBook>[]);
  });

  final now = DateTime(2026, 12);

  LibraryBook book({
    int id = 1,
    String source = openLibrarySource,
    String sourceId = 'OL893415W',
    String? isbn13,
    String title = 'Dune',
    int? firstPublishYear,
    List<String> linkedMedia = const [],
  }) => LibraryBook(
    id: id,
    source: source,
    sourceId: sourceId,
    isbn13: isbn13,
    title: title,
    firstPublishYear: firstPublishYear,
    status: BookStatus.read,
    currentPage: 0,
    addedAt: now,
    updatedAt: now,
    linkedMedia: linkedMedia,
  );

  group('manualLinksOf', () {
    test('should parse valid id:type entries and mark them manual', () {
      final links = AdaptationRepositoryImpl.manualLinksOf([
        '841:movie',
        '19566:tv',
        '438631:movie',
      ]);
      expect(links, [
        const AdaptationLink(tmdbId: 841, type: MediaType.movie, manual: true),
        const AdaptationLink(tmdbId: 19566, type: MediaType.tv, manual: true),
        const AdaptationLink(
          tmdbId: 438631,
          type: MediaType.movie,
          manual: true,
        ),
      ]);
    });

    test('should skip malformed, unknown-type and non-positive id entries', () {
      expect(
        AdaptationRepositoryImpl.manualLinksOf([
          'not a link',
          '841:',
          ':movie',
          'abc:movie',
          '0:movie',
          '-5:tv',
          '841:unknown',
        ]),
        isEmpty,
      );
    });

    test('should deduplicate repeated id:type pairs', () {
      expect(
        AdaptationRepositoryImpl.manualLinksOf(['841:movie', '841:movie']),
        hasLength(1),
      );
    });
  });

  group('adaptationsOfBook', () {
    test('should return only manual links and never query Wikidata', () async {
      final entry = book(linkedMedia: ['841:movie', '19566:tv']);

      final links = await repository.adaptationsOfBook(entry);

      expect(links, [
        const AdaptationLink(tmdbId: 841, type: MediaType.movie, manual: true),
        const AdaptationLink(tmdbId: 19566, type: MediaType.tv, manual: true),
      ]);
      verifyNever(
        () => wikidata.findAdaptations(
          openLibraryWorkId: any(named: 'openLibraryWorkId'),
          isbn13: any(named: 'isbn13'),
          language: any(named: 'language'),
        ),
      );
      verifyNever(() => cache.readAdaptations(any()));
    });

    test(
      'should fall back to Wikidata for a book without manual links',
      () async {
        when(
          () => wikidata.findAdaptations(openLibraryWorkId: 'OL893415W'),
        ).thenAnswer(
          (_) async => const [
            WikidataAdaptation(tmdbId: 841, isTv: false, label: 'Dune'),
          ],
        );

        final links = await repository.adaptationsOfBook(book());

        verify(
          () => cache.writeAdaptations(
            'wikidata_adaptation_book_OL893415W_none',
            any(),
          ),
        ).called(1);
        expect(links, [
          const AdaptationLink(
            tmdbId: 841,
            type: MediaType.movie,
            title: 'Dune',
          ),
        ]);
      },
    );

    test('should use the ISBN-13 of the book for an isbn source', () async {
      final entry = book(
        source: BookSources.isbn,
        sourceId: '978-0-14-032872-1',
      );

      await repository.adaptationsOfBook(entry);

      verify(
        () => wikidata.findAdaptations(
          openLibraryWorkId: any(named: 'openLibraryWorkId'),
          isbn13: '9780140328721',
          language: any(named: 'language'),
        ),
      ).called(1);
    });
  });

  group('adaptationsOfSource', () {
    test('should return cached adaptations without a network call', () async {
      when(() => cache.readAdaptations(any())).thenReturn(
        const CachedAdaptations([
          WikidataAdaptation(tmdbId: 841, isTv: false, label: 'Dune'),
        ]),
      );

      final links = await repository.adaptationsOfSource(
        source: openLibrarySource,
        sourceId: 'OL893415W',
      );

      expect(links, [
        const AdaptationLink(tmdbId: 841, type: MediaType.movie, title: 'Dune'),
      ]);
      verifyNever(
        () => wikidata.findAdaptations(
          openLibraryWorkId: any(named: 'openLibraryWorkId'),
          isbn13: any(named: 'isbn13'),
          language: any(named: 'language'),
        ),
      );
    });

    test('should return [] when the cache recorded a failed request', () async {
      when(
        () => cache.readAdaptations(any()),
      ).thenReturn(const CachedAdaptations([], failed: true));

      expect(
        await repository.adaptationsOfSource(
          source: openLibrarySource,
          sourceId: 'OL893415W',
        ),
        isEmpty,
      );
      verifyNever(
        () => wikidata.findAdaptations(
          openLibraryWorkId: any(named: 'openLibraryWorkId'),
          isbn13: any(named: 'isbn13'),
          language: any(named: 'language'),
        ),
      );
    });

    test('should not fetch when onlyCached and the cache is empty', () async {
      expect(
        await repository.adaptationsOfSource(
          source: openLibrarySource,
          sourceId: 'OL893415W',
          onlyCached: true,
        ),
        isEmpty,
      );
      verifyNever(
        () => wikidata.findAdaptations(
          openLibraryWorkId: any(named: 'openLibraryWorkId'),
          isbn13: any(named: 'isbn13'),
          language: any(named: 'language'),
        ),
      );
    });

    test(
      'should return [] without a cache or network when no id is known',
      () async {
        final manualBook = book(
          source: BookSources.manual,
          sourceId: 'local-1',
        );

        expect(await repository.adaptationsOfBook(manualBook), isEmpty);
        verifyNever(() => cache.readAdaptations(any()));
        verifyNever(
          () => wikidata.findAdaptations(
            openLibraryWorkId: any(named: 'openLibraryWorkId'),
            isbn13: any(named: 'isbn13'),
            language: any(named: 'language'),
          ),
        );
      },
    );

    test('should record a failure and return [] when Wikidata fails', () async {
      when(
        () => wikidata.findAdaptations(
          openLibraryWorkId: any(named: 'openLibraryWorkId'),
          isbn13: any(named: 'isbn13'),
          language: any(named: 'language'),
        ),
      ).thenThrow(const ServerException('unexpected response'));

      final links = await repository.adaptationsOfSource(
        source: openLibrarySource,
        sourceId: 'OL893415W',
      );

      expect(links, isEmpty);
      verify(() => cache.writeAdaptationsFailure(any())).called(1);
    });

    test(
      'should return [] without recording a failure on a network error',
      () async {
        when(
          () => wikidata.findAdaptations(
            openLibraryWorkId: any(named: 'openLibraryWorkId'),
            isbn13: any(named: 'isbn13'),
            language: any(named: 'language'),
          ),
        ).thenThrow(const NetworkException('offline'));

        final links = await repository.adaptationsOfSource(
          source: openLibrarySource,
          sourceId: 'OL893415W',
        );

        expect(links, isEmpty);
        verifyNever(() => cache.writeAdaptationsFailure(any()));
        verifyNever(() => cache.writeAdaptations(any(), any()));
      },
    );

    test('should pass the app language to Wikidata', () async {
      final french = AdaptationRepositoryImpl(
        wikidataDataSource: wikidata,
        cache: cache,
        libraryRepository: library,
        localeService: FakeLocaleService('fr-FR'),
      );

      await french.adaptationsOfSource(
        source: openLibrarySource,
        sourceId: 'OL893415W',
      );

      verify(
        () => wikidata.findAdaptations(
          openLibraryWorkId: 'OL893415W',
          isbn13: any(named: 'isbn13'),
          language: 'fr',
        ),
      ).called(1);
    });
  });

  group('sourceBooksOfMedia', () {
    test('should return [] for a manual or unknown media type', () async {
      expect(await repository.sourceBooksOfMedia(0, MediaType.movie), isEmpty);
      expect(
        await repository.sourceBooksOfMedia(841, MediaType.person),
        isEmpty,
      );
      verifyNever(() => library.getBooks());
      verifyNever(() => cache.readSourceBooks(any()));
    });

    test(
      'should list library books linked to the title first, deduplicated',
      () async {
        when(() => library.getBooks()).thenAnswer(
          (_) async => [
            book(
              firstPublishYear: 1965,
              isbn13: '9780441172719',
              linkedMedia: ['841:movie'],
            ),
            // Same book under its ISBN: skipped as a duplicate key.
            book(
              id: 2,
              source: BookSources.isbn,
              sourceId: '9780441172719',
              linkedMedia: ['841:movie'],
            ),
            // Not linked to 841: ignored.
            book(id: 3, sourceId: 'OL111W', title: 'Other', linkedMedia: []),
          ],
        );

        when(
          () => cache.readSourceBooks('wikidata_adaptation_media_movie_841'),
        ).thenReturn(null);
        when(
          () => wikidata.findSourceBooks(tmdbId: 841, isTv: false),
        ).thenAnswer((_) async => const <WikidataBook>[]);

        final books = await repository.sourceBooksOfMedia(841, MediaType.movie);

        expect(books, [
          const SourceBookLink(
            source: openLibrarySource,
            sourceId: 'OL893415W',
            title: 'Dune',
            isbn13: '9780441172719',
            year: 1965,
            inLibrary: true,
          ),
        ]);
        verify(
          () => cache.writeSourceBooks(
            'wikidata_adaptation_media_movie_841',
            const <WikidataBook>[],
          ),
        ).called(1);
      },
    );

    test('should merge Wikidata books with library links, deduplicating by '
        'open library key and ISBN', () async {
      when(() => library.getBooks()).thenAnswer(
        (_) async => [
          book(linkedMedia: ['841:movie']),
        ],
      );
      when(
        () => cache.readSourceBooks('wikidata_adaptation_media_movie_841'),
      ).thenReturn(null);
      when(() => wikidata.findSourceBooks(tmdbId: 841, isTv: false)).thenAnswer(
        (_) async => const [
          // Same work key as the library book: skipped.
          WikidataBook(label: 'Dune', openLibraryWorkId: 'OL893415W'),
          // Another work: kept, not in the library.
          WikidataBook(
            label: 'Dune Messiah',
            openLibraryWorkId: 'OL893531W',
            year: 1969,
          ),
        ],
      );

      final books = await repository.sourceBooksOfMedia(841, MediaType.movie);

      expect(books, [
        const SourceBookLink(
          source: openLibrarySource,
          sourceId: 'OL893415W',
          title: 'Dune',
          inLibrary: true,
        ),
        const SourceBookLink(
          source: openLibrarySource,
          sourceId: 'OL893531W',
          title: 'Dune Messiah',
          year: 1969,
        ),
      ]);
    });

    test('should deduplicate a Wikidata result that matches a library link '
        'by ISBN', () async {
      // Library book known by its work key and ISBN.
      when(() => library.getBooks()).thenAnswer(
        (_) async => [
          book(isbn13: '9780441172719', linkedMedia: ['841:movie']),
        ],
      );
      when(
        () => cache.readSourceBooks('wikidata_adaptation_media_movie_841'),
      ).thenReturn(null);
      when(() => wikidata.findSourceBooks(tmdbId: 841, isTv: false)).thenAnswer(
        (_) async => const [
          // Same edition, without a work key: skipped via the ISBN.
          WikidataBook(label: 'Dune', isbn13: '9780441172719'),
        ],
      );

      final books = await repository.sourceBooksOfMedia(841, MediaType.movie);

      expect(books, hasLength(1));
      expect(books.single.source, BookSources.openLibrary);
      expect(books.single.inLibrary, isTrue);
    });

    test('should use the cached source books without a network call', () async {
      when(() => library.getBooks()).thenAnswer((_) async => <LibraryBook>[]);
      when(() => cache.readSourceBooks(any())).thenReturn(
        const CachedSourceBooks([
          WikidataBook(label: 'Dune', openLibraryWorkId: 'OL893415W'),
        ]),
      );

      final books = await repository.sourceBooksOfMedia(841, MediaType.movie);

      expect(books, hasLength(1));
      expect(books.single.title, 'Dune');
      verifyNever(
        () => wikidata.findSourceBooks(
          tmdbId: any(named: 'tmdbId'),
          isTv: any(named: 'isTv'),
          language: any(named: 'language'),
        ),
      );
    });

    test('should keep the library links and record a failure when Wikidata '
        'fails', () async {
      when(() => library.getBooks()).thenAnswer(
        (_) async => [
          book(linkedMedia: ['841:movie']),
        ],
      );
      when(
        () => wikidata.findSourceBooks(
          tmdbId: 841,
          isTv: false,
          language: any(named: 'language'),
        ),
      ).thenThrow(const ServerException('unexpected response'));

      final books = await repository.sourceBooksOfMedia(841, MediaType.movie);

      expect(books, [
        const SourceBookLink(
          source: openLibrarySource,
          sourceId: 'OL893415W',
          title: 'Dune',
          inLibrary: true,
        ),
      ]);
      verify(() => cache.writeSourceBooksFailure(any())).called(1);
    });

    test('should keep the library links without recording a failure on a '
        'network error', () async {
      when(() => library.getBooks()).thenAnswer(
        (_) async => [
          book(linkedMedia: ['841:movie']),
        ],
      );
      when(
        () => wikidata.findSourceBooks(
          tmdbId: 841,
          isTv: false,
          language: any(named: 'language'),
        ),
      ).thenThrow(const NetworkException('offline'));

      final books = await repository.sourceBooksOfMedia(841, MediaType.movie);

      expect(books, [
        const SourceBookLink(
          source: openLibrarySource,
          sourceId: 'OL893415W',
          title: 'Dune',
          inLibrary: true,
        ),
      ]);
      verifyNever(() => cache.writeSourceBooksFailure(any()));
    });

    test('should map a Wikidata TV series id to a series', () async {
      when(() => cache.readSourceBooks(any())).thenReturn(null);

      await repository.sourceBooksOfMedia(19566, MediaType.tv);

      verify(
        () => wikidata.findSourceBooks(
          tmdbId: 19566,
          isTv: true,
          language: any(named: 'language'),
        ),
      ).called(1);
      verify(
        () => cache.readSourceBooks('wikidata_adaptation_media_tv_19566'),
      ).called(1);
    });
  });

  group('addManualLink / removeManualLink', () {
    test(
      'should delegate to the library and return the updated book',
      () async {
        final updated = book(linkedMedia: ['841:movie']);
        when(
          () => library.addLinkedMedia(1, 841, MediaType.movie),
        ).thenAnswer((_) async => updated);
        when(
          () => library.removeLinkedMedia(1, 841, MediaType.movie),
        ).thenAnswer((_) async => book());

        expect(
          await repository.addManualLink(1, 841, MediaType.movie),
          same(updated),
        );
        verify(() => library.addLinkedMedia(1, 841, MediaType.movie)).called(1);

        await repository.removeManualLink(1, 841, MediaType.movie);
        verify(
          () => library.removeLinkedMedia(1, 841, MediaType.movie),
        ).called(1);
      },
    );
  });

  group('integration with the real cache', () {
    test(
      'should show adaptations again once back online after a network error',
      () async {
        var now = DateTime(2026, 12, 1, 12);
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final repository = AdaptationRepositoryImpl(
          wikidataDataSource: wikidata,
          cache: AdaptationCache(prefs, clock: () => now),
          libraryRepository: library,
          localeService: FakeLocaleService(),
        );

        when(
          () => wikidata.findAdaptations(
            openLibraryWorkId: 'OL893415W',
            isbn13: any(named: 'isbn13'),
            language: any(named: 'language'),
          ),
        ).thenThrow(const NetworkException('offline'));

        // Visit while offline: no adaptations, nothing is cached as failed.
        expect(
          await repository.adaptationsOfSource(
            source: openLibrarySource,
            sourceId: 'OL893415W',
          ),
          isEmpty,
        );

        when(
          () => wikidata.findAdaptations(
            openLibraryWorkId: 'OL893415W',
            isbn13: any(named: 'isbn13'),
            language: any(named: 'language'),
          ),
        ).thenAnswer(
          (_) async => const [
            WikidataAdaptation(tmdbId: 841, isTv: false, label: 'Dune'),
          ],
        );
        now = now.add(const Duration(minutes: 1));

        // Back online one minute later: the query is retried, not served from
        // a stale failure entry.
        final links = await repository.adaptationsOfSource(
          source: openLibrarySource,
          sourceId: 'OL893415W',
        );
        expect(links, [
          const AdaptationLink(
            tmdbId: 841,
            type: MediaType.movie,
            title: 'Dune',
          ),
        ]);
      },
    );

    test(
      'should show source books again once back online after a network error',
      () async {
        var now = DateTime(2026, 12, 1, 12);
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final repository = AdaptationRepositoryImpl(
          wikidataDataSource: wikidata,
          cache: AdaptationCache(prefs, clock: () => now),
          libraryRepository: library,
          localeService: FakeLocaleService(),
        );

        when(
          () => wikidata.findSourceBooks(
            tmdbId: 841,
            isTv: false,
            language: any(named: 'language'),
          ),
        ).thenThrow(const NetworkException('offline'));

        // Visit while offline: no source books, nothing is cached as failed.
        expect(
          await repository.sourceBooksOfMedia(841, MediaType.movie),
          isEmpty,
        );

        when(
          () => wikidata.findSourceBooks(
            tmdbId: 841,
            isTv: false,
            language: any(named: 'language'),
          ),
        ).thenAnswer(
          (_) async => const [
            WikidataBook(label: 'Dune', openLibraryWorkId: 'OL893415W'),
          ],
        );
        now = now.add(const Duration(minutes: 1));

        // Back online one minute later: the query is retried.
        final books = await repository.sourceBooksOfMedia(841, MediaType.movie);
        expect(books, hasLength(1));
        expect(books.single.title, 'Dune');
      },
    );
  });
}

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_sources.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/presentation/providers/book_search_provider.dart';
import 'package:mediavore/features/search/domain/entities/search_filters.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../helpers/mocks.dart';

const _dune = Book(
  title: 'Dune',
  openLibraryKey: '/works/OL893415W',
  authors: ['Frank Herbert'],
  publishYear: 1965,
);
const _duneDuplicate = Book(
  title: 'Dune',
  openLibraryKey: '/works/OL15000001W',
  authors: ['Frank Herbert'],
  pageCount: 832,
);
const _keyless = Book(title: 'No key', isbn: '123');

LibraryBook _library(String sourceId, BookStatus status) => LibraryBook(
  id: 1,
  source: BookSources.openLibrary,
  sourceId: sourceId,
  title: 'Dune',
  status: status,
  currentPage: 0,
  addedAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

void main() {
  late MockBookRepository repository;

  setUp(() {
    repository = MockBookRepository();
    when(
      () => repository.searchBooks(any(), language: any(named: 'language')),
    ).thenAnswer((_) async => const [_dune, _duneDuplicate, _keyless]);
  });

  group('BookSearchProvider', () {
    test('should group editions, drop keyless books and pass the '
        'app language', () async {
      final provider = BookSearchProvider(
        repository: repository,
        language: () => 'fr',
      );

      await provider.search(' dune ');

      expect(provider.query, 'dune');
      expect(provider.isLoading, isFalse);
      expect(provider.failed, isFalse);
      expect(provider.results, hasLength(1));
      expect(provider.results.single.pageCount, 832);
      verify(() => repository.searchBooks('dune', language: 'fr')).called(1);
    });

    test('should look a valid ISBN up directly', () async {
      when(
        () => repository.fetchBookByIsbn('9780441172719'),
      ).thenAnswer((_) async => _dune);
      final provider = BookSearchProvider(repository: repository);

      await provider.search('0-441-17271-7');

      expect(provider.results, [_dune]);
      verifyNever(
        () => repository.searchBooks(any(), language: any(named: 'language')),
      );
    });

    test('should report a failure without results and retry the same '
        'query', () async {
      when(
        () => repository.searchBooks(any(), language: any(named: 'language')),
      ).thenThrow(const NetworkException('offline'));
      final provider = BookSearchProvider(repository: repository);

      await provider.search('dune');
      expect(provider.failed, isTrue);
      expect(provider.results, isEmpty);

      when(
        () => repository.searchBooks(any(), language: any(named: 'language')),
      ).thenAnswer((_) async => const [_dune]);
      await provider.search('dune');
      expect(provider.failed, isFalse);
      expect(provider.results, [_dune]);
    });

    test('should not search a succeeded query again unless forced', () async {
      final provider = BookSearchProvider(repository: repository);
      await provider.search('dune');
      await provider.search('dune');
      await provider.search('dune', force: true);
      verify(
        () => repository.searchBooks('dune', language: any(named: 'language')),
      ).called(2);
    });

    test('should keep only the latest of overlapping searches', () async {
      final slow = Completer<List<Book>>();
      when(
        () => repository.searchBooks('slow', language: any(named: 'language')),
      ).thenAnswer((_) => slow.future);
      when(
        () => repository.searchBooks('fast', language: any(named: 'language')),
      ).thenAnswer((_) async => const [_dune]);
      final provider = BookSearchProvider(repository: repository);

      final first = provider.search('slow');
      await provider.search('fast');
      slow.complete(const [_duneDuplicate]);
      await first;

      expect(provider.query, 'fast');
      expect(provider.results, [_dune]);
    });

    test('should drop the results of the previous query while the next '
        'one loads', () async {
      final pending = Completer<List<Book>>();
      final provider = BookSearchProvider(repository: repository);
      await provider.search('dune');
      when(
        () => repository.searchBooks(
          'foundation',
          language: any(named: 'language'),
        ),
      ).thenAnswer((_) => pending.future);

      final next = provider.search('foundation');
      expect(provider.isLoading, isTrue);
      expect(provider.results, isEmpty);

      pending.complete(const [_dune]);
      await next;
      expect(provider.results, [_dune]);
    });

    test('should clear the results for a blank query', () async {
      final provider = BookSearchProvider(repository: repository);
      await provider.search('dune');
      await provider.search('  ');
      expect(provider.results, isEmpty);
      expect(provider.query, isEmpty);
    });

    test('should follow the library for status and hide seen', () async {
      final library = MockBookLibraryRepository();
      final stream = StreamController<List<LibraryBook>>();
      when(library.watchBooks).thenAnswer((_) => stream.stream);
      when(
        () => repository.searchBooks(any(), language: any(named: 'language')),
      ).thenAnswer(
        (_) async => const [
          _dune,
          Book(title: 'Other', openLibraryKey: '/works/OL2W'),
        ],
      );
      final provider = BookSearchProvider(
        repository: repository,
        library: library,
      );
      await provider.search('dune');

      stream.add([_library('OL893415W', BookStatus.read)]);
      await pumpEventQueue();

      expect(provider.statusOf(_dune), BookStatus.read);
      expect(
        provider
            .visible(const SearchFilters(hideSeen: true))
            .map((b) => b.title),
        ['Other'],
      );
      expect(provider.visible(const SearchFilters(minRating: 7)), isEmpty);

      provider.dispose();
      await stream.close();
    });
  });

  group('BookSearchProvider.loadTrending', () {
    test('should load once, grouping editions and dropping keyless books, '
        'and refetch on force', () async {
      when(
        () => repository.fetchTrendingBooks(),
      ).thenAnswer((_) async => const [_dune, _duneDuplicate, _keyless]);
      final provider = BookSearchProvider(repository: repository);

      await provider.loadTrending();
      await provider.loadTrending();

      expect(provider.isTrendingLoading, isFalse);
      expect(provider.trendingFailed, isFalse);
      expect(provider.trending, hasLength(1));
      expect(provider.trending.single.pageCount, 832);
      // The repeated call without force did not hit the network again.
      verify(() => repository.fetchTrendingBooks()).called(1);

      await provider.loadTrending(force: true);
      // Force took one more request.
      verify(() => repository.fetchTrendingBooks()).called(1);
    });

    test('should not refetch while a load runs', () async {
      final pending = Completer<List<Book>>();
      when(
        () => repository.fetchTrendingBooks(),
      ).thenAnswer((_) => pending.future);
      final provider = BookSearchProvider(repository: repository);

      final first = provider.loadTrending();
      await provider.loadTrending();
      expect(provider.isTrendingLoading, isTrue);

      pending.complete(const [_dune]);
      await first;

      expect(provider.trending, [_dune]);
      verify(() => repository.fetchTrendingBooks()).called(1);
    });

    test('should report a failure and retry on the next call', () async {
      when(
        () => repository.fetchTrendingBooks(),
      ).thenThrow(const NetworkException('offline'));
      final provider = BookSearchProvider(repository: repository);

      await provider.loadTrending();
      expect(provider.trendingFailed, isTrue);
      expect(provider.trending, isEmpty);

      when(
        () => repository.fetchTrendingBooks(),
      ).thenAnswer((_) async => const [_dune]);
      await provider.loadTrending();

      expect(provider.trendingFailed, isFalse);
      expect(provider.trending, [_dune]);
      verify(() => repository.fetchTrendingBooks()).called(2);
    });

    test('should leave the search results untouched', () async {
      when(
        () => repository.fetchTrendingBooks(),
      ).thenAnswer((_) async => const [_dune]);
      final provider = BookSearchProvider(repository: repository);

      await provider.loadTrending();
      await provider.search('dune');

      expect(provider.trending, [_dune]);
      expect(provider.results, hasLength(1));
      expect(provider.failed, isFalse);
    });

    test(
      'should filter visibleTrending like visible, incl. hide seen',
      () async {
        final library = MockBookLibraryRepository();
        final stream = StreamController<List<LibraryBook>>();
        when(library.watchBooks).thenAnswer((_) => stream.stream);
        when(() => repository.fetchTrendingBooks()).thenAnswer(
          (_) async => const [
            _dune,
            Book(title: 'Other', openLibraryKey: '/works/OL2W'),
          ],
        );
        final provider = BookSearchProvider(
          repository: repository,
          library: library,
        );
        await provider.loadTrending();

        stream.add([_library('OL893415W', BookStatus.read)]);
        await pumpEventQueue();

        expect(
          provider
              .visibleTrending(const SearchFilters(hideSeen: true))
              .map((b) => b.title),
          ['Other'],
        );
        expect(
          provider.visibleTrending(const SearchFilters(minRating: 7)),
          isEmpty,
        );

        provider.dispose();
        await stream.close();
      },
    );
  });
}

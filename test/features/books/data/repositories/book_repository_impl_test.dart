import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/features/books/data/datasources/book_remote_data_source.dart';
import 'package:mediavore/features/books/data/datasources/google_books_data_source.dart';
import 'package:mediavore/features/books/data/repositories/book_repository_impl.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mocktail/mocktail.dart';

class _MockBookRemoteDataSource extends Mock implements BookRemoteDataSource {}

class _MockGoogleBooksDataSource extends Mock
    implements GoogleBooksDataSource {}

void main() {
  late BookRepositoryImpl repository;
  late _MockBookRemoteDataSource mockRemoteDataSource;
  late _MockGoogleBooksDataSource mockGoogleDataSource;

  setUp(() {
    mockRemoteDataSource = _MockBookRemoteDataSource();
    mockGoogleDataSource = _MockGoogleBooksDataSource();
    repository = BookRepositoryImpl(
      remoteDataSource: mockRemoteDataSource,
      googleBooksDataSource: mockGoogleDataSource,
    );
  });

  const tBook = Book(
    isbn: '9780441172719',
    openLibraryKey: '/works/OL893415W',
    title: 'Dune',
    authors: ['Frank Herbert'],
  );

  const tGoogleBook = Book(
    isbn: '9780441172719',
    googleBooksId: 'zyTCAlFPjgYC',
    title: 'Dune (Google Books)',
    authors: ['Frank Herbert'],
  );

  group('BookRepositoryImpl', () {
    test(
      'should return the Open Library book when it matches the ISBN',
      () async {
        when(
          () => mockRemoteDataSource.fetchBookByIsbn('9780441172719'),
        ).thenAnswer((_) async => tBook);

        final result = await repository.fetchBookByIsbn('9780441172719');

        expect(result, tBook);
        verifyNever(() => mockGoogleDataSource.fetchBookByIsbn(any()));
      },
    );

    test(
      'should fall back to Google Books when Open Library has no entry',
      () async {
        when(
          () => mockRemoteDataSource.fetchBookByIsbn('9780441172719'),
        ).thenAnswer((_) async => null);
        when(
          () => mockGoogleDataSource.fetchBookByIsbn('9780441172719'),
        ).thenAnswer((_) async => tGoogleBook);

        final result = await repository.fetchBookByIsbn('9780441172719');

        expect(result, tGoogleBook);
        verify(
          () => mockGoogleDataSource.fetchBookByIsbn('9780441172719'),
        ).called(1);
      },
    );

    test(
      'should fall back to Google Books when Open Library returns a blank title',
      () async {
        when(
          () => mockRemoteDataSource.fetchBookByIsbn(any()),
        ).thenAnswer((_) async => const Book(title: ' '));
        when(
          () => mockGoogleDataSource.fetchBookByIsbn('9780441172719'),
        ).thenAnswer((_) async => tGoogleBook);

        final result = await repository.fetchBookByIsbn('9780441172719');

        expect(result, tGoogleBook);
      },
    );

    test('should fall back to Google Books when Open Library throws', () async {
      when(
        () => mockRemoteDataSource.fetchBookByIsbn(any()),
      ).thenThrow(const NetworkException('offline'));
      when(
        () => mockGoogleDataSource.fetchBookByIsbn('9780441172719'),
      ).thenAnswer((_) async => tGoogleBook);

      final result = await repository.fetchBookByIsbn('9780441172719');

      expect(result, tGoogleBook);
    });

    test('should return null when both sources have no entry', () async {
      when(
        () => mockRemoteDataSource.fetchBookByIsbn(any()),
      ).thenAnswer((_) async => null);
      when(
        () => mockGoogleDataSource.fetchBookByIsbn(any()),
      ).thenAnswer((_) async => null);

      final result = await repository.fetchBookByIsbn('9780441172719');

      expect(result, isNull);
    });

    test(
      'should rethrow a Google Books quota exception when Open Library fails',
      () async {
        when(
          () => mockRemoteDataSource.fetchBookByIsbn(any()),
        ).thenThrow(const NetworkException('offline'));
        when(
          () => mockGoogleDataSource.fetchBookByIsbn(any()),
        ).thenThrow(const QuotaExceededException('Google Books', 'quota'));

        await expectLater(
          repository.fetchBookByIsbn('9780441172719'),
          throwsA(isA<QuotaExceededException>()),
        );
      },
    );

    test(
      'should rethrow the Open Library error when Google Books has no entry',
      () async {
        when(
          () => mockRemoteDataSource.fetchBookByIsbn(any()),
        ).thenThrow(const NetworkException('offline'));
        when(
          () => mockGoogleDataSource.fetchBookByIsbn(any()),
        ).thenAnswer((_) async => null);

        await expectLater(
          repository.fetchBookByIsbn('9780441172719'),
          throwsA(isA<NetworkException>()),
        );
      },
    );

    test(
      'should rethrow the Open Library error when Google Books also fails',
      () async {
        when(
          () => mockRemoteDataSource.fetchBookByIsbn(any()),
        ).thenThrow(const NetworkException('offline'));
        when(
          () => mockGoogleDataSource.fetchBookByIsbn(any()),
        ).thenThrow(const ServerException('Google Books down', 500));

        await expectLater(
          repository.fetchBookByIsbn('9780441172719'),
          throwsA(isA<NetworkException>()),
        );
      },
    );

    test('should delegate fetchBookByWorkKey to remote data source', () async {
      when(
        () => mockRemoteDataSource.fetchBookByWorkKey('/works/OL893415W'),
      ).thenAnswer((_) async => tBook);

      final result = await repository.fetchBookByWorkKey('/works/OL893415W');

      expect(result, tBook);
      verify(
        () => mockRemoteDataSource.fetchBookByWorkKey('/works/OL893415W'),
      ).called(1);
    });

    test('should delegate searchBooks to remote data source', () async {
      when(
        () => mockRemoteDataSource.searchBooks(
          'Dune',
          page: 2,
          limit: 15,
          language: 'fr',
        ),
      ).thenAnswer((_) async => [tBook]);

      final result = await repository.searchBooks(
        'Dune',
        page: 2,
        limit: 15,
        language: 'fr',
      );

      expect(result, [tBook]);
      verify(
        () => mockRemoteDataSource.searchBooks(
          'Dune',
          page: 2,
          limit: 15,
          language: 'fr',
        ),
      ).called(1);
    });

    test('should delegate fetchSubjectBooks to remote data source', () async {
      when(
        () => mockRemoteDataSource.fetchSubjectBooks(
          'Science fiction',
          limit: 25,
        ),
      ).thenAnswer((_) async => [tBook]);

      final result = await repository.fetchSubjectBooks(
        'Science fiction',
        limit: 25,
      );

      expect(result, [tBook]);
      verify(
        () => mockRemoteDataSource.fetchSubjectBooks(
          'Science fiction',
          limit: 25,
        ),
      ).called(1);
    });

    test('should delegate fetchAuthorWorks to remote data source', () async {
      when(
        () => mockRemoteDataSource.fetchAuthorWorks('OL79034A', limit: 30),
      ).thenAnswer((_) async => [tBook]);

      final result = await repository.fetchAuthorWorks('OL79034A', limit: 30);

      expect(result, [tBook]);
      verify(
        () => mockRemoteDataSource.fetchAuthorWorks('OL79034A', limit: 30),
      ).called(1);
    });

    test('should delegate fetchTrendingBooks to remote data source', () async {
      when(
        () => mockRemoteDataSource.fetchTrendingBooks(limit: 10),
      ).thenAnswer((_) async => [tBook]);

      final result = await repository.fetchTrendingBooks(limit: 10);

      expect(result, [tBook]);
      verify(
        () => mockRemoteDataSource.fetchTrendingBooks(limit: 10),
      ).called(1);
    });
  });
}

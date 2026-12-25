import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/features/books/data/datasources/book_remote_data_source.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../helpers/fixture_reader.dart';
import '../../../../helpers/mocks.dart';

void main() {
  late BookRemoteDataSource dataSource;
  late MockDio mockDio;

  setUp(() {
    mockDio = MockDio();
    dataSource = BookRemoteDataSource(mockDio);
  });

  Response<dynamic> okResponse(Object? data, {int statusCode = 200}) =>
      Response<dynamic>(
        requestOptions: RequestOptions(),
        data: data,
        statusCode: statusCode,
      );

  DioException httpError(int statusCode) => DioException(
    requestOptions: RequestOptions(),
    type: DioExceptionType.badResponse,
    response: Response<dynamic>(
      requestOptions: RequestOptions(),
      statusCode: statusCode,
    ),
  );

  group('helpers', () {
    test('should normalize ISBN by stripping hyphens and whitespace', () {
      expect(
        BookRemoteDataSource.normalizeIsbn(' 978-0-14-032872-1 '),
        '9780140328721',
      );
    });

    test('should extract four-digit year from date strings', () {
      expect(BookRemoteDataSource.parseYear('October 1988'), 1988);
      expect(BookRemoteDataSource.parseYear('2023-05-01'), 2023);
      expect(BookRemoteDataSource.parseYear('unknown'), isNull);
      expect(BookRemoteDataSource.parseYear(null), isNull);
    });

    test('should parse description from string or Open Library map', () {
      expect(BookRemoteDataSource.parseDescription('Plain text'), 'Plain text');
      expect(
        BookRemoteDataSource.parseDescription({'value': 'Map description'}),
        'Map description',
      );
      expect(BookRemoteDataSource.parseDescription(123), isNull);
    });

    test('should slugify a subject for the Open Library path', () {
      expect(
        BookRemoteDataSource.subjectSlug('Science fiction'),
        'science_fiction',
      );
      expect(BookRemoteDataSource.subjectSlug('  Sci-Fi  '), 'sci-fi');
      expect(BookRemoteDataSource.subjectSlug('   '), '');
    });

    test(
      'withNoDefaultCover should ask Open Library covers for a 404 on miss',
      () {
        expect(
          BookRemoteDataSource.withNoDefaultCover(
            'https://covers.openlibrary.org/b/id/1-L.jpg',
          ),
          'https://covers.openlibrary.org/b/id/1-L.jpg?default=false',
        );
        // Existing query parameters are kept.
        expect(
          BookRemoteDataSource.withNoDefaultCover(
            'https://covers.openlibrary.org/b/isbn/123-L.jpg?foo=bar',
          ),
          'https://covers.openlibrary.org/b/isbn/123-L.jpg?foo=bar&default=false',
        );
      },
    );

    test('withNoDefaultCover should be idempotent', () {
      const url = 'https://covers.openlibrary.org/b/id/1-L.jpg';
      expect(
        BookRemoteDataSource.withNoDefaultCover(
          BookRemoteDataSource.withNoDefaultCover(url),
        ),
        BookRemoteDataSource.withNoDefaultCover(url),
      );
      // A URL that already sets `default` is left untouched.
      const withDefault =
          'https://covers.openlibrary.org/b/id/1-L.jpg?default=orange';
      expect(BookRemoteDataSource.withNoDefaultCover(withDefault), withDefault);
    });

    test('withNoDefaultCover should leave non-Open-Library URLs unchanged', () {
      const google = 'https://books.google.com/thumb.jpg';
      expect(BookRemoteDataSource.withNoDefaultCover(google), google);
      expect(BookRemoteDataSource.withNoDefaultCover(null), isNull);
      expect(BookRemoteDataSource.withNoDefaultCover(''), isEmpty);
      expect(
        BookRemoteDataSource.withNoDefaultCover('https://openlibrary.org/b/1'),
        'https://openlibrary.org/b/1',
      );
    });
  });

  group('fetchBookByIsbn', () {
    const isbn = '978-0-14-032872-1';
    const normalized = '9780140328721';

    test(
      'should return null without network call when ISBN is empty',
      () async {
        final result = await dataSource.fetchBookByIsbn('  --- ');
        expect(result, isNull);
        verifyNever(
          () => mockDio.get<dynamic>(
            any(),
            queryParameters: any(named: 'queryParameters'),
          ),
        );
      },
    );

    test(
      'should parse book from primary /api/books.json and enrich description from work',
      () async {
        when(
          () => mockDio.get<dynamic>(
            'https://openlibrary.org/api/books.json',
            queryParameters: {
              'bibkeys': 'ISBN:$normalized',
              'format': 'json',
              'jscmd': 'data',
            },
          ),
        ).thenAnswer(
          (_) async => okResponse({
            'ISBN:$normalized': {
              'url': 'https://openlibrary.org/books/OL123M/Fantastic_Mr_Fox',
              'title': 'Fantastic Mr. Fox',
              'authors': [
                {
                  'name': 'Roald Dahl',
                  'url': 'https://openlibrary.org/authors/OL34184A/Roald_Dahl',
                },
              ],
              'cover': {
                'small': 'https://covers.openlibrary.org/b/id/1-S.jpg',
                'large': 'https://covers.openlibrary.org/b/id/1-L.jpg',
              },
              'publishers': [
                {'name': 'Puffin Books'},
              ],
              'publish_date': '1988',
              'number_of_pages': 96,
              'subjects': [
                {'name': 'Foxes'},
                {'name': 'Juvenile Fiction'},
              ],
            },
          }),
        );

        when(
          () => mockDio.get<dynamic>(
            'https://openlibrary.org/isbn/$normalized.json',
          ),
        ).thenAnswer(
          (_) async => okResponse({
            'works': [
              {'key': '/works/OL45804W'},
            ],
          }),
        );

        when(
          () => mockDio.get<dynamic>(
            'https://openlibrary.org/works/OL45804W.json',
          ),
        ).thenAnswer(
          (_) async => okResponse({
            'description': {'value': 'Three mean farmers hunt a clever fox.'},
          }),
        );

        final book = await dataSource.fetchBookByIsbn(isbn);

        expect(book, isNotNull);
        expect(book!.isbn, normalized);
        expect(book.openLibraryKey, '/works/OL45804W');
        expect(book.title, 'Fantastic Mr. Fox');
        expect(book.authors, ['Roald Dahl']);
        expect(book.authorKeys, ['/authors/OL34184A']);
        expect(
          book.coverUrl,
          'https://covers.openlibrary.org/b/id/1-L.jpg?default=false',
        );
        expect(book.publisher, 'Puffin Books');
        expect(book.publishYear, 1988);
        expect(book.pageCount, 96);
        expect(book.description, 'Three mean farmers hunt a clever fox.');
        expect(book.subjects, ['Foxes', 'Juvenile Fiction']);
      },
    );

    test(
      'should fall back to /isbn/<isbn>.json when primary response omits ISBN',
      () async {
        when(
          () => mockDio.get<dynamic>(
            'https://openlibrary.org/api/books.json',
            queryParameters: any(named: 'queryParameters'),
          ),
        ).thenAnswer((_) async => okResponse(<String, dynamic>{}));

        when(
          () => mockDio.get<dynamic>(
            'https://openlibrary.org/isbn/$normalized.json',
          ),
        ).thenAnswer(
          (_) async => okResponse({
            'title': 'Dune',
            'authors': [
              {'key': '/authors/OL79034A'},
            ],
            'covers': [42],
            'publishers': ['Chilton Books'],
            'publish_date': 'August 1965',
            'number_of_pages': 412,
            'description': 'Arrakis, the desert planet.',
            'works': [
              {'key': '/works/OL893415W'},
            ],
          }),
        );

        when(
          () => mockDio.get<dynamic>(
            'https://openlibrary.org/authors/OL79034A.json',
          ),
        ).thenAnswer((_) async => okResponse({'name': 'Frank Herbert'}));

        final book = await dataSource.fetchBookByIsbn(normalized);

        expect(book, isNotNull);
        expect(book!.title, 'Dune');
        expect(book.authors, ['Frank Herbert']);
        expect(book.authorKeys, ['/authors/OL79034A']);
        expect(
          book.coverUrl,
          'https://covers.openlibrary.org/b/id/42-L.jpg?default=false',
        );
        expect(book.publisher, 'Chilton Books');
        expect(book.publishYear, 1965);
        expect(book.pageCount, 412);
        expect(book.description, 'Arrakis, the desert planet.');
        expect(book.openLibraryKey, '/works/OL893415W');
      },
    );

    test(
      'should return null when primary omits ISBN and editions returns 404',
      () async {
        when(
          () => mockDio.get<dynamic>(
            'https://openlibrary.org/api/books.json',
            queryParameters: any(named: 'queryParameters'),
          ),
        ).thenAnswer((_) async => okResponse(<String, dynamic>{}));

        when(
          () => mockDio.get<dynamic>(
            'https://openlibrary.org/isbn/$normalized.json',
          ),
        ).thenThrow(httpError(404));

        final book = await dataSource.fetchBookByIsbn(normalized);
        expect(book, isNull);
      },
    );

    test('should throw NetworkException on connection timeout', () async {
      when(
        () => mockDio.get<dynamic>(
          any(),
          queryParameters: any(named: 'queryParameters'),
        ),
      ).thenThrow(
        DioException(
          requestOptions: RequestOptions(),
          type: DioExceptionType.connectionTimeout,
        ),
      );

      await expectLater(
        dataSource.fetchBookByIsbn(normalized),
        throwsA(isA<NetworkException>()),
      );
    });

    test('should throw ServerException on 500 response', () async {
      when(
        () => mockDio.get<dynamic>(
          any(),
          queryParameters: any(named: 'queryParameters'),
        ),
      ).thenThrow(httpError(500));

      await expectLater(
        dataSource.fetchBookByIsbn(normalized),
        throwsA(
          isA<ServerException>().having((e) => e.statusCode, 'statusCode', 500),
        ),
      );
    });

    test(
      'should throw ParsingException when response payload is not a JSON object',
      () async {
        when(
          () => mockDio.get<dynamic>(
            any(),
            queryParameters: any(named: 'queryParameters'),
          ),
        ).thenAnswer((_) async => okResponse('not a map'));

        await expectLater(
          dataSource.fetchBookByIsbn(normalized),
          throwsA(isA<ParsingException>()),
        );
      },
    );
  });

  group('fetchBookByWorkKey', () {
    test('should return null when work key is blank or 404', () async {
      expect(await dataSource.fetchBookByWorkKey('   '), isNull);

      when(
        () => mockDio.get<dynamic>('https://openlibrary.org/works/OL999W.json'),
      ).thenThrow(httpError(404));

      expect(await dataSource.fetchBookByWorkKey('works/OL999W'), isNull);
    });

    test('should parse work details and resolve author names', () async {
      when(
        () =>
            mockDio.get<dynamic>('https://openlibrary.org/works/OL45804W.json'),
      ).thenAnswer(
        (_) async => okResponse({
          'title': 'Fantastic Mr. Fox',
          'description': 'A clever fox story.',
          'first_publish_date': '1970',
          'covers': [-1, 555],
          'subjects': ['Foxes', 'Children'],
          'authors': [
            {
              'author': {'key': '/authors/OL34184A'},
            },
          ],
        }),
      );

      when(
        () => mockDio.get<dynamic>(
          'https://openlibrary.org/authors/OL34184A.json',
        ),
      ).thenAnswer((_) async => okResponse({'name': 'Roald Dahl'}));

      final book = await dataSource.fetchBookByWorkKey('/works/OL45804W');

      expect(book, isNotNull);
      expect(book!.openLibraryKey, '/works/OL45804W');
      expect(book.title, 'Fantastic Mr. Fox');
      expect(book.authors, ['Roald Dahl']);
      expect(book.authorKeys, ['/authors/OL34184A']);
      expect(
        book.coverUrl,
        'https://covers.openlibrary.org/b/id/555-L.jpg?default=false',
      );
      expect(book.publishYear, 1970);
      expect(book.description, 'A clever fox story.');
      expect(book.subjects, ['Foxes', 'Children']);
    });
  });

  group('searchBooks', () {
    test(
      'should return empty list without network call for blank query',
      () async {
        final result = await dataSource.searchBooks('   ');
        expect(result, isEmpty);
        verifyNever(
          () => mockDio.get<dynamic>(
            any(),
            queryParameters: any(named: 'queryParameters'),
          ),
        );
      },
    );

    test(
      'should parse search docs, prefer ISBN-13, and fall back to ISBN cover',
      () async {
        when(
          () => mockDio.get<dynamic>(
            'https://openlibrary.org/search.json',
            queryParameters: any(named: 'queryParameters'),
          ),
        ).thenAnswer(
          (_) async => okResponse({
            'docs': [
              {
                'key': '/works/OL893415W',
                'title': 'Dune',
                'author_name': ['Frank Herbert'],
                'author_key': ['OL79034A'],
                'isbn': ['0441172717', '9780441172719'],
                'cover_i': 12345,
                'publisher': ['Ace Books'],
                'first_publish_year': 1965,
                'number_of_pages_median': 535,
                'subject': ['Science Fiction'],
                'language': ['eng'],
              },
              {
                'key': '/works/OL111W',
                'title': 'No Cover Id Book',
                'author_name': ['Jane Doe'],
                'isbn': ['1234567890'],
              },
              {
                // Missing both isbn and key -> skipped
                'title': 'Orphan Book',
              },
            ],
          }),
        );

        final results = await dataSource.searchBooks(
          'Dune',
          page: 2,
          limit: 10,
        );

        verify(
          () => mockDio.get<dynamic>(
            'https://openlibrary.org/search.json',
            queryParameters: {
              'q': 'Dune',
              'page': 2,
              'limit': 10,
              'fields':
                  'key,title,author_name,author_key,isbn,cover_i,publisher,'
                  'first_publish_year,number_of_pages_median,subject,language',
            },
          ),
        ).called(1);

        expect(results, hasLength(2));
        expect(results[0].isbn, '9780441172719');
        expect(results[0].openLibraryKey, '/works/OL893415W');
        expect(results[0].authors, ['Frank Herbert']);
        expect(results[0].authorKeys, ['/authors/OL79034A']);
        expect(
          results[0].coverUrl,
          'https://covers.openlibrary.org/b/id/12345-L.jpg?default=false',
        );
        expect(results[0].publisher, 'Ace Books');
        expect(results[0].publishYear, 1965);
        expect(results[0].pageCount, 535);
        expect(results[0].subjects, ['Science Fiction']);
        expect(results[0].language, 'eng');

        expect(results[1].isbn, '1234567890');
        expect(
          results[1].coverUrl,
          'https://covers.openlibrary.org/b/isbn/1234567890-L.jpg?default=false',
        );
      },
    );

    test('should ask for the edition in the app language and use its title, '
        'cover and ISBN while keeping the work key', () async {
      when(
        () => mockDio.get<dynamic>(
          'https://openlibrary.org/search.json',
          queryParameters: any(named: 'queryParameters'),
        ),
      ).thenAnswer(
        (_) async => okResponse({
          'docs': [
            {
              'key': '/works/OL1W',
              'title': 'The Stranger',
              'cover_i': 1,
              'editions': {
                'numFound': 2,
                'docs': [
                  {
                    'key': '/books/OL2M',
                    'title': "L'Étranger",
                    'language': ['fre'],
                    'cover_i': 2,
                    'isbn': ['9782070360024'],
                  },
                ],
              },
            },
            {
              // Edition in another language: the work is kept as is.
              'key': '/works/OL3W',
              'title': 'Dune',
              'cover_i': 3,
              'editions': {
                'docs': [
                  {
                    'title': 'Dune (ed. en)',
                    'language': ['eng'],
                  },
                ],
              },
            },
            {
              // Malformed editions are ignored.
              'key': '/works/OL4W',
              'title': 'Malformed',
              'editions': 'oops',
            },
          ],
        }),
      );

      final results = await dataSource.searchBooks('etranger', language: 'fr');

      final captured =
          verify(
                () => mockDio.get<dynamic>(
                  'https://openlibrary.org/search.json',
                  queryParameters: captureAny(named: 'queryParameters'),
                ),
              ).captured.single
              as Map<String, dynamic>;
      expect(captured['lang'], 'fr');
      expect(captured['fields'] as String, contains('editions.language'));

      expect(results, hasLength(3));
      expect(results[0].title, "L'Étranger");
      expect(results[0].openLibraryKey, '/works/OL1W');
      expect(
        results[0].coverUrl,
        'https://covers.openlibrary.org/b/id/2-L.jpg?default=false',
      );
      expect(results[0].isbn, '9782070360024');
      expect(results[0].language, 'fre');
      expect(results[1].title, 'Dune');
      expect(
        results[1].coverUrl,
        'https://covers.openlibrary.org/b/id/3-L.jpg?default=false',
      );
      expect(results[2].title, 'Malformed');
    });

    test('should not send lang for an unknown app language', () async {
      when(
        () => mockDio.get<dynamic>(
          'https://openlibrary.org/search.json',
          queryParameters: any(named: 'queryParameters'),
        ),
      ).thenAnswer((_) async => okResponse({'docs': <Object>[]}));

      await dataSource.searchBooks('Dune', language: 'xx');

      final captured =
          verify(
                () => mockDio.get<dynamic>(
                  'https://openlibrary.org/search.json',
                  queryParameters: captureAny(named: 'queryParameters'),
                ),
              ).captured.single
              as Map<String, dynamic>;
      expect(captured.containsKey('lang'), isFalse);
      expect(BookRemoteDataSource.marcLanguage('FR'), 'fre');
    });

    test('should throw NetworkException when search fails offline', () async {
      when(
        () => mockDio.get<dynamic>(
          any(),
          queryParameters: any(named: 'queryParameters'),
        ),
      ).thenThrow(
        DioException(
          requestOptions: RequestOptions(),
          type: DioExceptionType.connectionError,
        ),
      );

      await expectLater(
        dataSource.searchBooks('Dune'),
        throwsA(isA<NetworkException>()),
      );
    });
  });

  group('fetchAuthor', () {
    test('should return null without a network call for a blank key', () async {
      expect(await dataSource.fetchAuthor('   '), isNull);
      verifyNever(() => mockDio.get<dynamic>(any()));
    });

    test('should return null when the author does not exist (404)', () async {
      when(
        () =>
            mockDio.get<dynamic>('https://openlibrary.org/authors/OL999A.json'),
      ).thenThrow(httpError(404));

      expect(await dataSource.fetchAuthor('/authors/OL999A'), isNull);
    });

    test('should parse author details including photo and bio', () async {
      when(
        () => mockDio.get<dynamic>(
          'https://openlibrary.org/authors/OL79034A.json',
        ),
      ).thenAnswer(
        (_) async => okResponse({
          'name': 'Frank Herbert',
          'bio': {'value': 'Author of Dune.'},
          'photos': [-1, 12345],
          'birth_date': '8 October 1920',
          'death_date': '11 February 1986',
        }),
      );

      final author = await dataSource.fetchAuthor('/authors/OL79034A');

      expect(author, isNotNull);
      expect(author!.key, '/authors/OL79034A');
      expect(author.name, 'Frank Herbert');
      expect(author.bio, 'Author of Dune.');
      expect(
        author.photoUrl,
        'https://covers.openlibrary.org/a/id/12345-L.jpg?default=false',
      );
      expect(author.birthDate, '8 October 1920');
      expect(author.deathDate, '11 February 1986');
    });

    test(
      'should parse a plain string bio and no photo when none is usable',
      () async {
        when(
          () => mockDio.get<dynamic>(
            'https://openlibrary.org/authors/OL79034A.json',
          ),
        ).thenAnswer(
          (_) async => okResponse({
            'name': 'Frank Herbert',
            'bio': 'A desert planet.',
            'photos': [-1, 'not-an-id'],
          }),
        );

        final author = await dataSource.fetchAuthor('OL79034A');

        expect(author!.bio, 'A desert planet.');
        expect(author.photoUrl, isNull);
      },
    );

    test(
      'should throw NetworkException when the author fetch fails offline',
      () async {
        when(() => mockDio.get<dynamic>(any())).thenThrow(
          DioException(
            requestOptions: RequestOptions(),
            type: DioExceptionType.connectionTimeout,
          ),
        );

        await expectLater(
          dataSource.fetchAuthor('/authors/OL79034A'),
          throwsA(isA<NetworkException>()),
        );
      },
    );
  });

  group('fetchSubjectBooks', () {
    test('should parse the works of the subject fixture', () async {
      when(
        () => mockDio.get<dynamic>(
          'https://openlibrary.org/subjects/science_fiction.json',
          queryParameters: any(named: 'queryParameters'),
        ),
      ).thenAnswer(
        (_) async =>
            okResponse(jsonDecode(fixture('openlibrary/subject_works.json'))),
      );

      final books = await dataSource.fetchSubjectBooks('Science fiction');

      expect(books, hasLength(4));
      expect(books[0].openLibraryKey, '/works/OL893415W');
      expect(books[0].title, 'Dune');
      // Authors come from the `authors: [{key, name}]` array of the subject
      // API, normalized to `/authors/<key>`.
      expect(books[0].authors, ['Frank Herbert']);
      expect(books[0].authorKeys, ['/authors/OL79034A']);
      expect(books[0].coverUrl, BookRemoteDataSource.coverUrlFromId(11481354));
      expect(books[0].publishYear, 1965);
      expect(books[0].pageCount, 412);
      expect(books[0].subjects, ['Science fiction']);
      // `cover_id` and `first_publish_date` are accepted too.
      expect(books[1].openLibraryKey, '/works/OL9113816M');
      expect(books[1].title, 'Foundation');
      expect(books[1].authors, ['Isaac Asimov']);
      expect(books[1].coverUrl, BookRemoteDataSource.coverUrlFromId(1234567));
      expect(books[1].publishYear, 1951);
      expect(books[1].pageCount, 255);
      expect(books[1].subjects, ['Science fiction']);
      // A work whose `authors` entry has no name still parses.
      expect(books[2].title, 'Untitled Work');
      expect(books[2].authors, isEmpty);
      expect(books[2].authorKeys, ['/authors/OL1000000A']);
      // The structured `authors` array wins over `author_name`, and bare or
      // suffixed keys are normalized the same way.
      expect(books[3].title, 'Array Author Book');
      expect(books[3].authors, ['Structured Author']);
      expect(books[3].authorKeys, [
        '/authors/OL7777777A',
        '/authors/OL8888888A',
      ]);
      // A doc with an empty title is dropped.
    });

    test(
      'should return empty without a network call when subject is blank',
      () async {
        expect(await dataSource.fetchSubjectBooks('   '), isEmpty);
        verifyNever(
          () => mockDio.get<dynamic>(
            any(),
            queryParameters: any(named: 'queryParameters'),
          ),
        );
      },
    );
  });

  group('fetchAuthorWorks', () {
    test(
      'should parse the entries of the author fixture and fill the name',
      () async {
        when(
          () => mockDio.get<dynamic>(
            'https://openlibrary.org/authors/OL79034A/works.json',
            queryParameters: any(named: 'queryParameters'),
          ),
        ).thenAnswer(
          (_) async =>
              okResponse(jsonDecode(fixture('openlibrary/author_works.json'))),
        );
        when(
          () => mockDio.get<dynamic>(
            'https://openlibrary.org/authors/OL79034A.json',
          ),
        ).thenAnswer((_) async => okResponse({'name': 'Frank Herbert'}));

        final books = await dataSource.fetchAuthorWorks('OL79034A');

        expect(books, hasLength(2));
        expect(books[0].openLibraryKey, '/works/OL893415W');
        expect(books[0].title, 'Dune');
        // The author name comes from the author record.
        expect(books[0].authors, ['Frank Herbert']);
        expect(books[1].title, 'Dune Messiah');
        expect(books[1].publishYear, 1969);
        expect(books[1].pageCount, 256);
      },
    );

    test(
      'should return empty without a network call when key is blank',
      () async {
        expect(await dataSource.fetchAuthorWorks('   '), isEmpty);
        verifyNever(
          () => mockDio.get<dynamic>(
            any(),
            queryParameters: any(named: 'queryParameters'),
          ),
        );
      },
    );

    test('should parse works with year and cover', () async {
      when(
        () => mockDio.get<dynamic>(
          'https://openlibrary.org/authors/OL79034A.json',
        ),
      ).thenAnswer((_) async => okResponse({'name': 'Frank Herbert'}));
      when(
        () => mockDio.get<dynamic>(
          'https://openlibrary.org/authors/OL79034A/works.json',
          queryParameters: {'limit': 50},
        ),
      ).thenAnswer(
        (_) async => okResponse({
          'entries': [
            {
              'key': '/works/OL893415W',
              'title': 'Dune',
              'first_publish_date': '1965',
              'covers': [42, -1],
            },
            {
              'key': '/works/OL893531W',
              'title': 'Dune Messiah',
              'first_publish_year': 1969,
              'covers': [43],
            },
            // No key or title -> skipped.
            {'key': '/works/OL999W'},
          ],
        }),
      );

      final works = await dataSource.fetchAuthorWorks('/authors/OL79034A');

      expect(works, hasLength(2));
      expect(works[0].openLibraryKey, '/works/OL893415W');
      expect(works[0].title, 'Dune');
      expect(works[0].publishYear, 1965);
      expect(
        works[0].coverUrl,
        'https://covers.openlibrary.org/b/id/42-L.jpg?default=false',
      );
      expect(works[1].publishYear, 1969);
      expect(
        works[1].coverUrl,
        'https://covers.openlibrary.org/b/id/43-L.jpg?default=false',
      );
    });

    test('should send the requested limit', () async {
      when(
        () => mockDio.get<dynamic>(
          'https://openlibrary.org/authors/OL79034A.json',
        ),
      ).thenAnswer((_) async => okResponse({'name': 'Frank Herbert'}));
      when(
        () => mockDio.get<dynamic>(
          'https://openlibrary.org/authors/OL79034A/works.json',
          queryParameters: {'limit': 12},
        ),
      ).thenAnswer((_) async => okResponse({'entries': <Object>[]}));

      await dataSource.fetchAuthorWorks('/authors/OL79034A', limit: 12);

      verify(
        () => mockDio.get<dynamic>(
          'https://openlibrary.org/authors/OL79034A/works.json',
          queryParameters: {'limit': 12},
        ),
      ).called(1);
    });

    test(
      'should throw ParsingException when the payload is not a JSON object',
      () async {
        when(
          () => mockDio.get<dynamic>(
            any(),
            queryParameters: any(named: 'queryParameters'),
          ),
        ).thenAnswer((_) async => okResponse('not a map'));

        await expectLater(
          dataSource.fetchAuthorWorks('OL79034A'),
          throwsA(isA<ParsingException>()),
        );
      },
    );
  });

  group('fetchTrendingBooks', () {
    test('should parse the works of the trending fixture', () async {
      when(
        () => mockDio.get<dynamic>(
          'https://openlibrary.org/trending/weekly.json',
          queryParameters: any(named: 'queryParameters'),
        ),
      ).thenAnswer(
        (_) async =>
            okResponse(jsonDecode(fixture('openlibrary/trending_weekly.json'))),
      );

      final books = await dataSource.fetchTrendingBooks();

      expect(books, hasLength(2));
      expect(books[0].title, 'The Housemaid');
      expect(books[0].authors, ['Freida McFadden']);
      expect(books[0].publishYear, 2022);
      expect(books[0].pageCount, 352);
      expect(books[0].subjects, ['Thrillers (Fiction)']);
      expect(books[1].title, 'Tomorrow, and Tomorrow, and Tomorrow');
      expect(books[1].publishYear, 2022);
      expect(books[1].pageCount, 401);
    });
  });
}

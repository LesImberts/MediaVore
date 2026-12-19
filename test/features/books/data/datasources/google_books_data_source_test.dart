import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/features/books/data/datasources/google_books_data_source.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../helpers/fixture_reader.dart';
import '../../../../helpers/mocks.dart';

void main() {
  late GoogleBooksDataSource dataSource;
  late MockDio mockDio;
  late FakeGoogleBooksKeyStore keyStore;

  setUp(() {
    mockDio = MockDio();
    keyStore = FakeGoogleBooksKeyStore('secret-key');
    dataSource = GoogleBooksDataSource(dio: mockDio, keyStore: keyStore);
  });

  Response<dynamic> okResponse(Object? data) => Response<dynamic>(
    requestOptions: RequestOptions(),
    data: data,
    statusCode: 200,
  );

  DioException httpError(int statusCode, [Object? data]) => DioException(
    requestOptions: RequestOptions(),
    type: DioExceptionType.badResponse,
    response: Response<dynamic>(
      requestOptions: RequestOptions(),
      data: data,
      statusCode: statusCode,
    ),
  );

  void mockVolumes(Object? data) {
    when(
      () => mockDio.get<dynamic>(
        any(),
        queryParameters: any(named: 'queryParameters'),
      ),
    ).thenAnswer((_) async => okResponse(data));
  }

  /// A `books#volumes` response wrapping [items].
  Map<String, dynamic> volumesResponse(List<Object?> items) => {
    'kind': 'books#volumes',
    'totalItems': items.length,
    'items': items,
  };

  void mockError(int statusCode, [Object? data]) {
    when(
      () => mockDio.get<dynamic>(
        any(),
        queryParameters: any(named: 'queryParameters'),
      ),
    ).thenThrow(httpError(statusCode, data));
  }

  const isbn = '9780618640157';

  group('GoogleBooksDataSource', () {
    test(
      'should query Google Books with an ISBN and return the first volume',
      () async {
        final payload =
            jsonDecode(fixture('google_books/volume_found.json'))
                as Map<String, dynamic>;
        mockVolumes(payload);

        final book = await dataSource.fetchBookByIsbn(isbn);

        verify(
          () => mockDio.get<dynamic>(
            'https://www.googleapis.com/books/v1/volumes',
            queryParameters: {'q': 'isbn:$isbn', 'key': 'secret-key'},
          ),
        ).called(1);
        expect(book, isNotNull);
        expect(book!.title, 'The Lord of the Rings');
        expect(book.googleBooksId, 'zyTCAlFPjgYC');
        expect(book.isbn, isbn);
        expect(book.authors, ['J.R.R. Tolkien']);
        expect(book.publisher, 'Houghton Mifflin Harcourt');
        expect(book.publishYear, 2005);
        expect(book.pageCount, 1178);
        expect(book.description, 'One Ring to rule them all.');
        expect(book.subjects, ['Fiction', 'Fantasy']);
        expect(book.language, 'en');
        // http:// thumbnails are rewritten to https:// for Android.
        expect(book.coverUrl, startsWith('https://'));
        expect(book.coverUrl, isNot(contains('http://')));
        expect(book.openLibraryKey, isNull);
      },
    );

    test('should return null when Google Books reports no volume', () async {
      mockVolumes(jsonDecode(fixture('google_books/no_volumes.json')));

      final book = await dataSource.fetchBookByIsbn(isbn);

      expect(book, isNull);
    });

    test('should return null without requesting when no key is set', () async {
      await keyStore.save('');

      final book = await dataSource.fetchBookByIsbn(isbn);

      expect(book, isNull);
      verifyNever(
        () => mockDio.get<dynamic>(
          any(),
          queryParameters: any(named: 'queryParameters'),
        ),
      );
    });

    test(
      'should return null without requesting when the ISBN is invalid',
      () async {
        final book = await dataSource.fetchBookByIsbn('12345');

        expect(book, isNull);
        verifyNever(
          () => mockDio.get<dynamic>(
            any(),
            queryParameters: any(named: 'queryParameters'),
          ),
        );
      },
    );

    test('should throw a quota exception on a 429 response', () async {
      mockError(429, jsonDecode(fixture('google_books/quota_429.json')));

      await expectLater(
        dataSource.fetchBookByIsbn(isbn),
        throwsA(
          isA<QuotaExceededException>()
              .having((e) => e.source, 'source', 'Google Books')
              .having((e) => e.cause, 'cause', isNotNull),
        ),
      );
    });

    test(
      'should throw an invalid key exception on an API_KEY_INVALID response',
      () async {
        mockError(
          400,
          jsonDecode(fixture('google_books/invalid_key_400.json')),
        );

        await expectLater(
          dataSource.fetchBookByIsbn(isbn),
          throwsA(
            isA<InvalidApiKeyException>()
                .having((e) => e.reason, 'reason', ApiKeyRejection.invalid)
                .having((e) => e.cause, 'cause', isA<DioException>()),
          ),
        );
      },
    );

    test(
      'should throw an invalid key exception on a legacy keyInvalid reason',
      () async {
        mockError(400, {
          'error': {
            'code': 400,
            'errors': [
              {'reason': 'keyInvalid'},
            ],
          },
        });

        await expectLater(
          dataSource.fetchBookByIsbn(isbn),
          throwsA(
            isA<InvalidApiKeyException>()
                .having((e) => e.reason, 'reason', ApiKeyRejection.invalid)
                .having((e) => e.cause, 'cause', isA<DioException>()),
          ),
        );
      },
    );

    test('should throw a service-disabled exception on an accessNotConfigured '
        'response', () async {
      mockError(
        403,
        jsonDecode(fixture('google_books/service_disabled_403.json')),
      );

      await expectLater(
        dataSource.fetchBookByIsbn(isbn),
        throwsA(
          isA<InvalidApiKeyException>()
              .having(
                (e) => e.reason,
                'reason',
                ApiKeyRejection.serviceDisabled,
              )
              .having((e) => e.cause, 'cause', isA<DioException>()),
        ),
      );
    });

    test(
      'should throw a service-disabled exception when only the details carry '
      'the reason',
      () async {
        mockError(403, {
          'error': {
            'code': 403,
            'status': 'PERMISSION_DENIED',
            'errors': [
              {'reason': 'forbidden'},
            ],
            'details': [
              {'reason': 'SERVICE_DISABLED'},
            ],
          },
        });

        await expectLater(
          dataSource.fetchBookByIsbn(isbn),
          throwsA(
            isA<InvalidApiKeyException>().having(
              (e) => e.reason,
              'reason',
              ApiKeyRejection.serviceDisabled,
            ),
          ),
        );
      },
    );

    test(
      'should throw a service-blocked exception on an API_KEY_SERVICE_BLOCKED '
      'response',
      () async {
        mockError(
          403,
          jsonDecode(fixture('google_books/service_blocked_403.json')),
        );

        await expectLater(
          dataSource.fetchBookByIsbn(isbn),
          throwsA(
            isA<InvalidApiKeyException>()
                .having(
                  (e) => e.reason,
                  'reason',
                  ApiKeyRejection.serviceBlocked,
                )
                .having((e) => e.cause, 'cause', isA<DioException>()),
          ),
        );
      },
    );

    test('should map a forbidden response with an unknown reason to a generic '
        'server error', () async {
      mockError(403, {
        'error': {
          'code': 403,
          'status': 'PERMISSION_DENIED',
          'errors': [
            {'reason': 'forbidden'},
          ],
          'details': [
            {
              '@type': 'type.googleapis.com/google.rpc.ErrorInfo',
              'reason': 'SOMETHING_ELSE',
            },
          ],
        },
      });

      await expectLater(
        dataSource.fetchBookByIsbn(isbn),
        throwsA(
          allOf(isA<ServerException>(), isNot(isA<InvalidApiKeyException>())),
        ),
      );
    });

    test('should prefer the quota error over a disabled service', () async {
      mockError(403, {
        'error': {
          'code': 403,
          'errors': [
            {'reason': 'dailyLimitExceeded'},
          ],
          'details': [
            {
              '@type': 'type.googleapis.com/google.rpc.ErrorInfo',
              'reason': 'SERVICE_DISABLED',
            },
          ],
        },
      });

      await expectLater(
        dataSource.fetchBookByIsbn(isbn),
        throwsA(isA<QuotaExceededException>()),
      );
    });

    test('should map a quota error reason even without a 429 status', () async {
      mockError(403, {
        'error': {
          'code': 403,
          'message': 'daily limit',
          'errors': [
            {'reason': 'dailyLimitExceeded'},
          ],
        },
      });

      await expectLater(
        dataSource.fetchBookByIsbn(isbn),
        throwsA(
          isA<QuotaExceededException>().having(
            (e) => e.source,
            'source',
            'Google Books',
          ),
        ),
      );
    });

    test(
      'should throw a server exception on an unrelated HTTP error',
      () async {
        mockError(500);

        await expectLater(
          dataSource.fetchBookByIsbn(isbn),
          throwsA(
            isA<ServerException>().having(
              (e) => e.statusCode,
              'statusCode',
              500,
            ),
          ),
        );
      },
    );

    test('should return null when the only volume has a blank title', () async {
      mockVolumes(
        volumesResponse([
          {
            'id': 'v1',
            'volumeInfo': {'title': '  '},
          },
        ]),
      );

      final book = await dataSource.fetchBookByIsbn(isbn);

      expect(book, isNull);
    });

    test(
      'should fall back to smallThumbnail and keep the requested ISBN',
      () async {
        mockVolumes(
          volumesResponse([
            {
              'id': null,
              'volumeInfo': {
                'title': 'No identifiers',
                'imageLinks': {
                  'smallThumbnail': 'http://books.google.com/small.jpg',
                },
              },
            },
          ]),
        );

        final book = await dataSource.fetchBookByIsbn(isbn);

        expect(book, isNotNull);
        expect(book!.isbn, isbn);
        expect(book.googleBooksId, isNull);
        expect(book.coverUrl, 'https://books.google.com/small.jpg');
      },
    );
  });
}

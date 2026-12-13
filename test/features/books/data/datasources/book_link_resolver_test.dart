import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/features/books/data/datasources/book_link_resolver.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../helpers/fixture_reader.dart';
import '../../../../helpers/mocks.dart';

void main() {
  late MockDio mockDio;
  late MockBookRepository mockBooks;
  late BookLinkResolver resolver;

  setUp(() {
    mockDio = MockDio();
    mockBooks = MockBookRepository();
    resolver = BookLinkResolver(mockDio, mockBooks);
  });

  Response<ResponseBody> webPage(String fixtureName) => Response<ResponseBody>(
    requestOptions: RequestOptions(),
    data: ResponseBody.fromBytes(fixtureBytes(fixtureName), 200),
    statusCode: 200,
  );

  Response<ResponseBody> webHtml(String html) => Response<ResponseBody>(
    requestOptions: RequestOptions(),
    data: ResponseBody.fromBytes(utf8.encode(html), 200),
    statusCode: 200,
  );

  DioException httpError(int statusCode) => DioException(
    requestOptions: RequestOptions(),
    type: DioExceptionType.badResponse,
    response: Response<dynamic>(
      requestOptions: RequestOptions(),
      statusCode: statusCode,
    ),
  );

  group('normalizeBookLink', () {
    test('should trim and complete the scheme', () {
      expect(
        BookLinkResolver.normalizeBookLink('  example.org/book  '),
        'https://example.org/book',
      );
      expect(
        BookLinkResolver.normalizeBookLink('https://example.org/book'),
        'https://example.org/book',
      );
      expect(BookLinkResolver.normalizeBookLink('not a url'), 'not a url');
      expect(BookLinkResolver.normalizeBookLink(''), '');
    });
  });

  group('Open Library links', () {
    test('should resolve a /works link through the book repository', () async {
      when(
        () => mockBooks.fetchBookByWorkKey('/works/OL45804W'),
      ).thenAnswer((_) async => const Book(title: 'The Stranger'));

      final book = await resolver.resolve(
        'https://openlibrary.org/works/OL45804W',
      );

      expect(book.title, 'The Stranger');
      verify(() => mockBooks.fetchBookByWorkKey('/works/OL45804W')).called(1);
      verifyNever(
        () => mockDio.get<ResponseBody>(any(), options: any(named: 'options')),
      );
    });

    test('should resolve an /isbn link through the book repository', () async {
      when(
        () => mockBooks.fetchBookByIsbn('9782070360024'),
      ).thenAnswer((_) async => const Book(title: "L'Étranger"));

      final book = await resolver.resolve(
        'https://openlibrary.org/isbn/9782070360024',
      );

      expect(book.title, "L'Étranger");
      verify(() => mockBooks.fetchBookByIsbn('9782070360024')).called(1);
    });

    test('should throw notFound when the work lookup finds nothing', () async {
      when(
        () => mockBooks.fetchBookByWorkKey(any()),
      ).thenAnswer((_) async => null);

      await expectLater(
        resolver.resolve('https://openlibrary.org/works/OL4040404W'),
        throwsA(
          isA<BookLinkException>().having(
            (e) => e.reason,
            'reason',
            BookLinkFailure.notFound,
          ),
        ),
      );
    });

    test('should throw network when the work lookup fails', () async {
      when(
        () => mockBooks.fetchBookByWorkKey(any()),
      ).thenThrow(const ParsingException('broken payload'));

      await expectLater(
        resolver.resolve('https://openlibrary.org/works/OL45804W'),
        throwsA(
          isA<BookLinkException>().having(
            (e) => e.reason,
            'reason',
            BookLinkFailure.network,
          ),
        ),
      );
    });

    test('should scrape other Open Library paths like any web page', () async {
      when(
        () => mockDio.get<ResponseBody>(
          'https://openlibrary.org/authors/OL23919A',
          options: any(named: 'options'),
        ),
      ).thenAnswer((_) async => webPage('book_links/og_books_only.html'));

      final book = await resolver.resolve(
        'https://openlibrary.org/authors/OL23919A',
      );

      expect(book.title, 'Le Rouge et le Noir');
      verifyNever(() => mockBooks.fetchBookByWorkKey(any()));
      verifyNever(() => mockBooks.fetchBookByIsbn(any()));
    });
  });

  group('scraped book pages', () {
    test(
      'should extract a book from a JSON-LD @graph page (Babelio)',
      () async {
        when(
          () => mockDio.get<ResponseBody>(
            'https://www.babelio.com/livres/Camus-Letranger/3874',
            options: any(named: 'options'),
          ),
        ).thenAnswer((_) async => webPage('book_links/babelio_letranger.html'));

        final book = await resolver.resolve(
          'https://www.babelio.com/livres/Camus-Letranger/3874',
        );

        expect(book.title, "L'Étranger");
        expect(book.authors, ['Albert Camus']);
        expect(book.isbn, '9782070360024');
        expect(book.pageCount, 184);
        expect(book.publisher, 'Gallimard');
        expect(book.publishYear, 1972);
        expect(
          book.coverUrl,
          'https://www.babelio.com/couv/CVT_LEtranger_6254.jpg',
        );
        expect(book.description, isNotEmpty);
        // The page is served in ISO-8859-1: nothing may decode to U+FFFD.
        expect(book.description, isNot(contains('\uFFFD')));
      },
    );

    test('should extract a real Livre de Poche page (@id authors and '
        'publisher)', () async {
      when(
        () => mockDio.get<ResponseBody>(
          'https://www.livredepoche.com/livre/'
          'je-voudrais-pas-crever-edition-collector-9782253915492/',
          options: any(named: 'options'),
        ),
      ).thenAnswer(
        (_) async =>
            webPage('book_links/livredepoche_je_voudrais_pas_crever.html'),
      );

      final book = await resolver.resolve(
        'https://www.livredepoche.com/livre/'
        'je-voudrais-pas-crever-edition-collector-9782253915492/',
      );

      // The JSON-LD name keeps its subtitle: extracting is per field and the
      // suffix strip only touches a trailing og:site_name / known suffix.
      expect(book.title, 'Je voudrais pas crever - Édition collector');
      expect(book.authors, ['Boris Vian']);
      expect(book.isbn, '9782253915492');
      expect(book.pageCount, 96);
      expect(book.publishYear, 2026);
      // Both author and publisher are {"@id": …} nodes of the same @graph:
      // their names are resolved through the Person / Organization nodes.
      expect(book.publisher, 'Livre de Poche');
      expect(book.coverUrl, startsWith('https://media.hachette.fr/'));
      expect(book.description, isNotEmpty);
    });

    test('should prefer the JSON-LD book over misleading meta tags', () async {
      when(
        () => mockDio.get<ResponseBody>(
          'https://example.org/condamne',
          options: any(named: 'options'),
        ),
      ).thenAnswer(
        (_) async => webPage('book_links/jsonld_graph_workexample.html'),
      );

      final book = await resolver.resolve('https://example.org/condamne');

      // The og:title and books:isbn tags are deliberately wrong: the JSON-LD
      // @graph Book node and its workExample edition win.
      expect(book.title, "Le Dernier Jour d'un Condamné");
      expect(book.isbn, '9782253001010');
      expect(book.pageCount, 128);
      expect(book.publishYear, 1829);
      expect(book.authors, ['Victor Hugo']);
    });

    test('should read a list-valued isbn on a workExample edition', () async {
      const html = '''
<html><head><script type="application/ld+json">
{"@type": "Book", "name": "Notre-Dame de Paris",
 "workExample": [{"@type": "Book", "isbn": ["9782253001011", "9782253001010"],
   "numberOfPages": 940}]}
</script></head></html>''';
      when(
        () => mockDio.get<ResponseBody>(
          'https://example.org/notre-dame',
          options: any(named: 'options'),
        ),
      ).thenAnswer((_) async => webHtml(html));

      final book = await resolver.resolve('https://example.org/notre-dame');

      // The first ISBN has a bad check digit: the second one is kept.
      expect(book.isbn, '9782253001010');
      expect(book.pageCount, 940);
    });

    test(
      'should resolve list-valued JSON-LD fields and @id references',
      () async {
        when(
          () => mockDio.get<ResponseBody>(
            'https://example.org/travailleurs',
            options: any(named: 'options'),
          ),
        ).thenAnswer(
          (_) async => webPage('book_links/jsonld_list_fields.html'),
        );

        final book = await resolver.resolve('https://example.org/travailleurs');

        // isbn is a list: the first entry has a bad check digit and is skipped,
        // the second validates. image is a list whose first usable entry is an
        // ImageObject. author and publisher are plain @id references.
        expect(book.title, 'Les Travailleurs de la mer');
        expect(book.authors, ['Victor Hugo']);
        expect(book.isbn, '9782253001010');
        expect(book.pageCount, 736);
        expect(book.coverUrl, 'https://example.org/cover-object.jpg');
        expect(book.publisher, 'Hetzel');
        expect(book.publishYear, 1866);
      },
    );

    test(
      'should fall back to the meta ISBN when the JSON-LD one is invalid',
      () async {
        when(
          () => mockDio.get<ResponseBody>(
            'https://example.org/fallback',
            options: any(named: 'options'),
          ),
        ).thenAnswer(
          (_) async => webPage('book_links/jsonld_invalid_isbn_fallback.html'),
        );

        final book = await resolver.resolve('https://example.org/fallback');

        expect(book.title, "L'Étranger");
        expect(book.authors, ['Albert Camus']);
        expect(book.isbn, '9782070360024');
        expect(book.pageCount, 184);
      },
    );

    test('should fall back to og:* and books:* meta tags', () async {
      when(
        () => mockDio.get<ResponseBody>(
          'https://example.org/rouge',
          options: any(named: 'options'),
        ),
      ).thenAnswer((_) async => webPage('book_links/og_books_only.html'));

      final book = await resolver.resolve('https://example.org/rouge');

      expect(book.title, 'Le Rouge et le Noir');
      expect(book.authors, ['Stendhal']);
      expect(book.isbn, '9782253011552');
      expect(book.pageCount, 512);
    });

    test(
      'should keep an author name containing a colon and drop the meta author '
      'URL',
      () async {
        when(
          () => mockDio.get<ResponseBody>(
            'https://example.org/petit-prince',
            options: any(named: 'options'),
          ),
        ).thenAnswer(
          (_) async => webHtml('''
            <!DOCTYPE html>
            <html lang="fr">
              <head>
                <meta property="og:title" content="Le Petit Prince" />
                <meta property="books:author"
                  content="https://www.babelio.com/auteur/x" />
              </head>
              <body>
                <script type="application/ld+json">
                  {
                    "@context": "https://schema.org",
                    "@type": "Book",
                    "name": "Le Petit Prince",
                    "author": "Saint-Exupéry: Antoine"
                  }
                </script>
              </body>
            </html>
          '''),
        );

        final book = await resolver.resolve('https://example.org/petit-prince');

        // The colon in « Saint-Exupéry: Antoine » is not a URL scheme: the
        // JSON-LD author is kept, and the meta author URL is dropped.
        expect(book.title, 'Le Petit Prince');
        expect(book.authors, ['Saint-Exupéry: Antoine']);
      },
    );

    test('should keep an og:title subtitle separated by " - "', () async {
      when(
        () => mockDio.get<ResponseBody>(
          'https://example.org/crever',
          options: any(named: 'options'),
        ),
      ).thenAnswer((_) async => webPage('book_links/og_subtitle_kept.html'));

      final book = await resolver.resolve('https://example.org/crever');

      // No og:site_name and no known suffix: the subtitle stays whole.
      expect(book.title, 'Je voudrais pas crever - Édition collector');
      expect(book.authors, ['Boris Vian']);
      expect(book.isbn, '9782253915492');
      expect(book.pageCount, 96);
    });

    test(
      'should strip a trailing " | Livre de Poche" that equals og:site_name',
      () async {
        when(
          () => mockDio.get<ResponseBody>(
            'https://example.org/suffix',
            options: any(named: 'options'),
          ),
        ).thenAnswer((_) async => webPage('book_links/og_site_suffix.html'));

        final book = await resolver.resolve('https://example.org/suffix');

        expect(book.title, 'Je voudrais pas crever');
        expect(book.authors, ['Boris Vian']);
        expect(book.isbn, '9782253915492');
        expect(book.pageCount, 96);
      },
    );

    test(
      'should read an ISBN and page count from itemprop meta tags',
      () async {
        when(
          () => mockDio.get<ResponseBody>(
            'https://example.org/itemprop',
            options: any(named: 'options'),
          ),
        ).thenAnswer((_) async => webPage('book_links/og_itemprop_isbn.html'));

        final book = await resolver.resolve('https://example.org/itemprop');

        // itemprop is parsed like any property/name meta tag (D).
        expect(book.isbn, '9782070360024');
        expect(book.pageCount, 184);
        expect(book.title, "L'Étranger");
      },
    );

    test('should drop an ISBN that does not validate', () async {
      when(
        () => mockDio.get<ResponseBody>(
          'https://example.org/miserables',
          options: any(named: 'options'),
        ),
      ).thenAnswer((_) async => webPage('book_links/og_invalid_isbn.html'));

      final book = await resolver.resolve('https://example.org/miserables');

      // The only ISBN has a bad check digit and no fallback exists, so it is
      // dropped; the " - " title keeps its subtitle, no site suffix matches.
      expect(book.title, 'Les Misérables - Éditions Hugo');
      expect(book.authors, ['Victor Hugo']);
      expect(book.isbn, isNull);
      expect(book.pageCount, 1488);
    });

    test('should strip the site suffix of a Wikipedia title', () async {
      when(
        () => mockDio.get<ResponseBody>(
          'https://fr.wikipedia.org/wiki/L%27%C3%89tranger',
          options: any(named: 'options'),
        ),
      ).thenAnswer(
        (_) async => webPage('book_links/wikipedia_letranger_fr.html'),
      );

      final book = await resolver.resolve(
        'https://fr.wikipedia.org/wiki/L%27%C3%89tranger',
      );

      // The JSON-LD node is an Article (not a Book) and is skipped; the
      // og:title « L'Étranger — Wikipédia » loses its known suffix.
      expect(book.title, "L'Étranger");
      expect(book.authors, isEmpty);
      expect(book.isbn, isNull);
      expect(book.coverUrl, contains('upload.wikimedia.org'));
    });

    test('should throw noMetadata when the page exposes no book', () async {
      when(
        () => mockDio.get<ResponseBody>(
          'https://example.org/bare',
          options: any(named: 'options'),
        ),
      ).thenAnswer((_) async => webPage('book_links/no_metadata.html'));

      await expectLater(
        resolver.resolve('https://example.org/bare'),
        throwsA(
          isA<BookLinkException>().having(
            (e) => e.reason,
            'reason',
            BookLinkFailure.noMetadata,
          ),
        ),
      );
    });
  });

  group('invalid links and errors', () {
    test(
      'should throw invalidUrl without a network call for non-URLs',
      () async {
        await expectLater(
          resolver.resolve('not a url'),
          throwsA(
            isA<BookLinkException>().having(
              (e) => e.reason,
              'reason',
              BookLinkFailure.invalidUrl,
            ),
          ),
        );
        await expectLater(
          resolver.resolve('   '),
          throwsA(
            isA<BookLinkException>().having(
              (e) => e.reason,
              'reason',
              BookLinkFailure.invalidUrl,
            ),
          ),
        );
        // Only http(s) links are valid: a mailto: link is rejected too.
        await expectLater(
          resolver.resolve('mailto:author@example.org'),
          throwsA(
            isA<BookLinkException>().having(
              (e) => e.reason,
              'reason',
              BookLinkFailure.invalidUrl,
            ),
          ),
        );
        verifyNever(
          () =>
              mockDio.get<ResponseBody>(any(), options: any(named: 'options')),
        );
        verifyNever(() => mockBooks.fetchBookByWorkKey(any()));
        verifyNever(() => mockBooks.fetchBookByIsbn(any()));
      },
    );

    test('should throw notFound when the page answers 404', () async {
      when(
        () => mockDio.get<ResponseBody>(
          'https://example.org/gone',
          options: any(named: 'options'),
        ),
      ).thenThrow(httpError(404));

      await expectLater(
        resolver.resolve('https://example.org/gone'),
        throwsA(
          isA<BookLinkException>().having(
            (e) => e.reason,
            'reason',
            BookLinkFailure.notFound,
          ),
        ),
      );
    });

    test('should throw notFound when the site blocks the request', () async {
      when(
        () => mockDio.get<ResponseBody>(
          'https://example.org/blocked',
          options: any(named: 'options'),
        ),
      ).thenThrow(httpError(403));

      await expectLater(
        resolver.resolve('https://example.org/blocked'),
        throwsA(
          isA<BookLinkException>().having(
            (e) => e.reason,
            'reason',
            BookLinkFailure.notFound,
          ),
        ),
      );
    });

    test('should throw network on transport failures', () async {
      when(
        () => mockDio.get<ResponseBody>(
          'https://example.org/offline',
          options: any(named: 'options'),
        ),
      ).thenThrow(
        DioException(
          requestOptions: RequestOptions(),
          type: DioExceptionType.connectionTimeout,
        ),
      );

      await expectLater(
        resolver.resolve('https://example.org/offline'),
        throwsA(
          isA<BookLinkException>().having(
            (e) => e.reason,
            'reason',
            BookLinkFailure.network,
          ),
        ),
      );
    });

    test('should fetch scraped pages with a desktop user agent', () async {
      when(
        () => mockDio.get<ResponseBody>(
          'https://example.org/rouge',
          options: any(named: 'options'),
        ),
      ).thenAnswer((_) async => webPage('book_links/og_books_only.html'));

      await resolver.resolve('https://example.org/rouge');

      final options =
          verify(
                () => mockDio.get<ResponseBody>(
                  'https://example.org/rouge',
                  options: captureAny(named: 'options'),
                ),
              ).captured.single
              as Options;
      expect(options.responseType, ResponseType.stream);
      expect(options.headers?['User-Agent'], contains('Mozilla'));
    });
  });
}

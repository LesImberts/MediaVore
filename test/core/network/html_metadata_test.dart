import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/network/html_metadata.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fixture_reader.dart';
import '../../helpers/mocks.dart';

void main() {
  group('decodeHtmlEntities', () {
    test('should decode named, decimal and hex entities', () {
      expect(decodeHtmlEntities('A &amp; B'), 'A & B');
      expect(decodeHtmlEntities('&lt;tag&gt;'), '<tag>');
      expect(decodeHtmlEntities('&#39;quoted&#39;'), "'quoted'");
      expect(decodeHtmlEntities('&#x27;hex&#x27;'), "'hex'");
      expect(decodeHtmlEntities('a&nbsp;b'), 'a\u00a0b');
    });

    test('should decode nested encodings up to a small depth', () {
      expect(decodeHtmlEntities('&amp;lt;'), '<');
    });

    test('should leave unknown entities untouched', () {
      expect(decodeHtmlEntities('&unknown; &#xZZ;'), '&unknown; &#xZZ;');
    });
  });

  group('withHttpsScheme', () {
    test('should add https:// when no scheme is present', () {
      expect(withHttpsScheme('example.org/book'), 'https://example.org/book');
      expect(
        withHttpsScheme('babelio.com/livres/3874'),
        'https://babelio.com/livres/3874',
      );
    });

    test('should keep an existing scheme', () {
      expect(
        withHttpsScheme('http://example.org/book'),
        'http://example.org/book',
      );
      expect(
        withHttpsScheme('https://example.org/book'),
        'https://example.org/book',
      );
    });

    test('should leave whitespace inputs unchanged', () {
      expect(withHttpsScheme('not a url'), 'not a url');
    });
  });

  group('parseMetaTags', () {
    test('should parse og tags whatever the attribute order, and decode '
        'entities', () {
      final meta = parseMetaTags(fixture('video_links/web_og.html'));

      expect(meta['og:title'], 'The Best Video & Guide');
      expect(meta['og:image'], 'https://example.com/poster.jpg');
      expect(meta['og:description'], 'A video about "things" and \'more\'');
      expect(meta['og:video:duration'], 'PT1H2M3S');
      expect(meta['description'], 'The plain meta description');
    });

    test('should keep the first occurrence of a duplicated property and '
        'lowercase keys', () {
      const html = '''
        <meta property="OG:Title" content="First" />
        <meta content="Second" property="og:title" />
      ''';
      expect(parseMetaTags(html)['og:title'], 'First');
    });

    test('should read itemprop meta tags like property/name ones', () {
      const html = '''
        <meta itemprop="isbn" content="9782070360024" />
        <meta itemprop="numberOfPages" content="184" />
      ''';
      expect(parseMetaTags(html)['isbn'], '9782070360024');
      expect(parseMetaTags(html)['numberofpages'], '184');
    });

    test('should return an empty map for a page without meta tags', () {
      expect(parseMetaTags('<html><head></head><body></body></html>'), isEmpty);
    });
  });

  group('extractJsonLd', () {
    test('should flatten @graph documents into their nodes', () {
      const html = '''
        <script type="application/ld+json">
        {"@context":"https://schema.org","@graph":[
          {"@type":"WebSite","name":"Publisher Home"},
          {"@type":"Book","name":"The Book"}
        ]}
        </script>
      ''';
      final nodes = extractJsonLd(html);
      expect(nodes, hasLength(2));
      expect(nodes[0]['@type'], 'WebSite');
      expect(nodes[1]['name'], 'The Book');
    });

    test('should flatten top-level arrays', () {
      const html = '''
        <script type="application/ld+json">
        [{"@type":"Book","name":"A"},{"@type":"CreativeWork","name":"B"}]
        </script>
      ''';
      final nodes = extractJsonLd(html);
      expect(nodes, hasLength(2));
      expect(nodes.first['name'], 'A');
    });

    test('should return the object itself when it has no @graph', () {
      const html = '''
        <script type="application/ld+json">
        {"@type":"Book","name":"A"}
        </script>
      ''';
      final nodes = extractJsonLd(html);
      expect(nodes, hasLength(1));
      expect(nodes.single['@type'], 'Book');
    });

    test('should skip invalid JSON and non-object blocks', () {
      const html = '''
        <script type="application/ld+json">not json</script>
        <script type="application/ld+json">42</script>
        <script type="application/ld+json">"a string"</script>
        <script type="application/ld+json">[1, 2]</script>
      ''';
      expect(extractJsonLd(html), isEmpty);
    });
  });

  group('decodeHtmlBytes', () {
    test('should decode UTF-8 when no charset is declared', () {
      expect(
        decodeHtmlBytes(utf8.encode("<title>L'Étranger</title>")),
        "<title>L'Étranger</title>",
      );
    });

    test('should decode Latin-1 bytes declared by the Content-Type header', () {
      expect(
        decodeHtmlBytes(
          latin1.encode("L'Étranger"),
          contentType: 'text/html; charset=ISO-8859-1',
        ),
        "L'Étranger",
      );
    });

    test('should decode Latin-1 bytes declared by a meta charset', () {
      final bytes = latin1.encode(
        '<head><meta charset="iso-8859-1"><title>Crème</title></head>',
      );
      expect(decodeHtmlBytes(bytes), contains('<title>Crème</title>'));
    });

    test('should map the Windows-1252 range 0x80-0x9F', () {
      // 0x92 = right single quote, 0x9C = « œ », 0x85 = ellipsis.
      final bytes = [0x6C, 0x92, 0x9C, 0x75, 0x76, 0x72, 0x65, 0x85];
      expect(
        decodeHtmlBytes(bytes, contentType: 'text/html; charset=windows-1252'),
        'l\u2019œuvre\u2026',
      );
    });

    test('should let the header charset win over the meta one', () {
      final bytes = utf8.encode(
        '<meta charset="iso-8859-1"><title>Étranger</title>',
      );
      expect(
        decodeHtmlBytes(bytes, contentType: 'text/html; charset=UTF-8'),
        contains('<title>Étranger</title>'),
      );
    });
  });

  group('fetchHtmlPage', () {
    late MockDio mockDio;

    setUp(() {
      mockDio = MockDio();
    });

    Response<ResponseBody> webPage(List<int> bytes) => Response<ResponseBody>(
      requestOptions: RequestOptions(),
      data: ResponseBody.fromBytes(bytes, 200),
      statusCode: 200,
    );

    test('should stream the page and stop at </head>', () async {
      const head = '<html><head><title>T</title></head>';
      final body = '<body>${'x' * 1000}</body></html>';
      when(
        () => mockDio.get<ResponseBody>(
          'https://example.org/p',
          options: any(named: 'options'),
        ),
      ).thenAnswer(
        (_) async => Response<ResponseBody>(
          requestOptions: RequestOptions(),
          data: ResponseBody(
            Stream<Uint8List>.fromIterable([
              Uint8List.fromList(utf8.encode(head)),
              Uint8List.fromList(utf8.encode(body)),
            ]),
            200,
          ),
          statusCode: 200,
        ),
      );

      final html = await fetchHtmlPage(mockDio, 'https://example.org/p');
      // The body chunk is never read: reading stops as soon as `</head>` has
      // been seen.
      expect(html, head);
    });

    test('should read the whole page when stopAtHeadEnd is false', () async {
      const content =
          '<html><head></head><body>book json-ld here</body></html>';
      when(
        () => mockDio.get<ResponseBody>(
          'https://example.org/p',
          options: any(named: 'options'),
        ),
      ).thenAnswer((_) async => webPage(utf8.encode(content)));

      final html = await fetchHtmlPage(
        mockDio,
        'https://example.org/p',
        stopAtHeadEnd: false,
      );
      expect(html, content);
    });

    test(
      'should fetch with a desktop user agent and a stream response',
      () async {
        when(
          () => mockDio.get<ResponseBody>(
            'https://example.org/p',
            options: any(named: 'options'),
          ),
        ).thenAnswer((_) async => webPage(utf8.encode('<html></html>')));

        await fetchHtmlPage(mockDio, 'https://example.org/p');

        final options =
            verify(
                  () => mockDio.get<ResponseBody>(
                    'https://example.org/p',
                    options: captureAny(named: 'options'),
                  ),
                ).captured.single
                as Options;
        expect(options.responseType, ResponseType.stream);
        expect(options.headers?['User-Agent'], contains('Mozilla'));
      },
    );

    test('should not catch DioException', () async {
      when(
        () => mockDio.get<ResponseBody>(
          'https://example.org/p',
          options: any(named: 'options'),
        ),
      ).thenThrow(
        DioException(
          requestOptions: RequestOptions(),
          type: DioExceptionType.connectionTimeout,
        ),
      );

      await expectLater(
        fetchHtmlPage(mockDio, 'https://example.org/p'),
        throwsA(isA<DioException>()),
      );
    });
  });
}

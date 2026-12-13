import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/core/network/html_metadata.dart';
import 'package:mediavore/core/utils/json_maps.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/repositories/book_repository.dart';
import 'package:mediavore/features/books/domain/services/isbn.dart';
import 'package:mediavore/features/media_details/data/datasources/video_link_resolver.dart';

/// Resolves the metadata of a book link (Babelio, a publisher page, Wikipedia
/// or any other web page) so the manual book form can prefill its fields.
///
/// Open Library `/works/…` and `/isbn/…` links are answered directly by the
/// [BookRepository]; any other page is scraped for JSON-LD and `<meta>` tags.
///
/// Extraction is per field: each field takes the first non-empty value, in the
/// source order JSON-LD `Book` node → meta tags → `<title>`. Only the ISBN is
/// stricter: the first candidate that validates through [Isbn.toIsbn13] wins,
/// so a broken JSON-LD ISBN falls through to the meta one. A page with no
/// title at all yields [BookLinkFailure.noMetadata].
///
/// Throws a [BookLinkException] with [BookLinkFailure.invalidUrl] for links
/// that are not URLs, [BookLinkFailure.notFound] when the page or the book
/// does not exist (HTTP 404), [BookLinkFailure.network] on transport failures,
/// and [BookLinkFailure.noMetadata] when nothing usable could be extracted.
@lazySingleton
class BookLinkResolver {
  /// The dedicated, timeout-bounded network client of [videoLinkDioName].
  final Dio dio;

  /// Answers the Open Library work and ISBN lookups.
  final BookRepository books;

  BookLinkResolver(@Named(videoLinkDioName) this.dio, this.books);

  /// Trims [raw] and completes its scheme when missing. Inputs carrying
  /// whitespace or an unknown scheme are returned as-is so [resolve] can
  /// reject them without a network call.
  static String normalizeBookLink(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return trimmed;
    return withHttpsScheme(trimmed);
  }

  Future<Book> resolve(String link) async {
    final normalized = normalizeBookLink(link);
    final uri = Uri.tryParse(normalized);
    final validScheme =
        uri != null && (uri.isScheme('http') || uri.isScheme('https'));
    if (normalized.isEmpty || uri == null || uri.host.isEmpty || !validScheme) {
      throw const BookLinkException(
        BookLinkFailure.invalidUrl,
        'Invalid book link',
      );
    }
    final openLibrary = _openLibraryLookup(uri);
    if (openLibrary != null) {
      final Book? book;
      try {
        book = await openLibrary();
      } on AppException catch (e) {
        throw BookLinkException(
          BookLinkFailure.network,
          'Open Library lookup failed',
          e,
        );
      }
      if (book == null) {
        throw const BookLinkException(
          BookLinkFailure.notFound,
          'Book not found on Open Library',
        );
      }
      return book;
    }
    return _scrape(normalized);
  }

  /// Returns the Open Library repository lookup for [uri] when it points to a
  /// work or ISBN page; any other Open Library path falls back to scraping.
  Future<Book?> Function()? _openLibraryLookup(Uri uri) {
    final host = uri.host.toLowerCase();
    if (host != 'openlibrary.org' && !host.endsWith('.openlibrary.org')) {
      return null;
    }
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.length >= 2 && segments.first == 'works') {
      final key = '/${segments.take(2).join('/')}';
      return () => books.fetchBookByWorkKey(key);
    }
    if (segments.length >= 2 && segments.first == 'isbn') {
      return () => books.fetchBookByIsbn(segments[1]);
    }
    return null;
  }

  /// Fetches [url] and extracts a book from its JSON-LD or meta tags.
  Future<Book> _scrape(String url) async {
    final String html;
    try {
      // JSON-LD blocks live in the body of real pages (Babelio, Wikipedia),
      // so the whole bounded document is read.
      html = await fetchHtmlPage(dio, url, stopAtHeadEnd: false);
    } on DioException catch (e) {
      throw _mapDioException(e);
    }
    final book = _bookFromHtml(html);
    if (book == null) {
      throw const BookLinkException(
        BookLinkFailure.noMetadata,
        'No book metadata in page',
      );
    }
    return book;
  }

  Never _mapDioException(DioException e) {
    // Sites answer 400 for malformed requests, 401/403 for bot blocks and
    // 404/410 for deleted or renamed pages.
    const notFoundCodes = {400, 401, 403, 404, 410};
    if (notFoundCodes.contains(e.response?.statusCode)) {
      throw BookLinkException(
        BookLinkFailure.notFound,
        'Book page not found',
        e,
      );
    }
    throw BookLinkException(BookLinkFailure.network, 'Request failed', e);
  }

  /// Builds a [Book] by merging, field by field, the JSON-LD `Book` node, the
  /// meta tags and the `<title>` of [html]. Returns `null` when no title at
  /// all can be found (the caller turns that into `noMetadata`).
  Book? _bookFromHtml(String html) {
    final nodes = extractJsonLd(html);
    final jsonLdBook = _firstBookNode(nodes);
    final meta = parseMetaTags(html);
    final siteName = meta['og:site_name'];

    final title =
        _stringOf(jsonLdBook?['name']) ??
        _cleanedTitle(meta['og:title'] ?? meta['twitter:title'], siteName) ??
        _titleFromHtml(html, siteName);
    if (title == null) return null;

    final edition = jsonLdBook == null ? null : _editionOf(jsonLdBook);
    final jsonAuthors = jsonLdBook == null
        ? const <String>[]
        : _jsonLdAuthorNames(jsonLdBook['author'], nodes);
    final metaAuthors = _metaAuthors(meta);

    return Book(
      title: decodeHtmlEntities(title),
      authors: jsonAuthors.isNotEmpty ? jsonAuthors : metaAuthors,
      isbn: _firstValidIsbn([
        if (jsonLdBook != null) ..._jsonLdIsbnValues(jsonLdBook['isbn']),
        if (edition != null) edition.$1,
        meta['books:isbn'],
        meta['book:isbn'],
        meta['isbn'],
      ]),
      coverUrl:
          _imageUrl(jsonLdBook?['image']) ??
          meta['og:image'] ??
          meta['twitter:image'],
      publisher: jsonLdBook == null
          ? null
          : _stringOf(_nameOf(jsonLdBook['publisher'], nodes)),
      publishYear:
          _yearOf(jsonLdBook?['datePublished']) ??
          _yearOf(meta['book:release_date']),
      pageCount:
          _positiveInt(jsonLdBook?['numberOfPages']) ??
          edition?.$2 ??
          _positiveInt(meta['books:page_count'] ?? meta['numberofpages']),
      description:
          _stringOf(jsonLdBook?['description']) ?? meta['og:description'],
    );
  }

  /// The first schema.org `Book` node of [nodes], or `null`.
  static Map<String, Object?>? _firstBookNode(
    List<Map<String, Object?>> nodes,
  ) {
    for (final node in nodes) {
      if (_isBookNode(node)) return node;
    }
    return null;
  }

  /// Whether [node] is a schema.org Book (its `@type` is `Book` itself or a
  /// list containing it, including full `/Book` URLs).
  static bool _isBookNode(Map<String, Object?> node) {
    final type = node['@type'];
    if (type is String) return _isBookType(type);
    if (type is List) return type.any((t) => t is String && _isBookType(t));
    return false;
  }

  static bool _isBookType(String type) => type.split('/').last == 'Book';

  /// The first validating ISBN-13 of [candidates], or `null` when none
  /// validates: a broken ISBN falls through to the next candidate.
  static String? _firstValidIsbn(Iterable<String?> candidates) {
    for (final raw in candidates) {
      final isbn13 = Isbn.toIsbn13(raw);
      if (isbn13 != null) return isbn13;
    }
    return null;
  }

  /// The ISBN values of a JSON-LD `isbn` field: a string, or a list of
  /// strings.
  static List<String> _jsonLdIsbnValues(Object? value) {
    final values = <String>[];
    void add(Object? entry) {
      final text = _stringOf(entry);
      if (text != null && !values.contains(text)) values.add(text);
    }

    if (value is List) {
      for (final entry in value) {
        add(entry);
      }
    } else {
      add(value);
    }
    return values;
  }

  /// ISBN and page count of the edition recorded under `workExample` /
  /// `hasPart` (the page node often describes the work while the edition
  /// carries the barcode and the number of pages).
  static (String?, int?)? _editionOf(Map<String, Object?> node) {
    for (final key in const ['workExample', 'hasPart']) {
      for (final entry in jsonObjectList(node[key])) {
        final isbn = _firstValidIsbn(_jsonLdIsbnValues(entry['isbn']));
        final pages = _positiveInt(entry['numberOfPages']);
        if (isbn != null || pages != null) return (isbn, pages);
      }
      final single = jsonObject(node[key]);
      if (single != null) {
        final isbn = _firstValidIsbn(_jsonLdIsbnValues(single['isbn']));
        final pages = _positiveInt(single['numberOfPages']);
        if (isbn != null || pages != null) return (isbn, pages);
      }
    }
    return null;
  }

  /// Authors of a JSON-LD `author` field: a string, a `Person` object (whose
  /// `name` may live on the node its `@id` points to) or a list of both.
  /// URLs are skipped and names deduplicated.
  static List<String> _jsonLdAuthorNames(
    Object? value,
    List<Map<String, Object?>> nodes,
  ) {
    final names = <String>[];
    void add(Object? entry) {
      final name = _stringOf(_nameOf(entry, nodes) ?? entry);
      if (name == null || _isUrl(name) || names.contains(name)) return;
      names.add(name);
    }

    if (value is List) {
      for (final entry in value) {
        add(entry);
      }
    } else {
      add(value);
    }
    return names;
  }

  /// Authors of a `books:author` / `book:author` / `author` meta tag, split on
  /// commas, URLs skipped and names deduplicated.
  static List<String> _metaAuthors(Map<String, String> meta) {
    final raw = meta['books:author'] ?? meta['book:author'] ?? meta['author'];
    if (raw == null || raw.isEmpty) return const [];
    final names = <String>[];
    for (final part in raw.split(',')) {
      final name = part.trim();
      if (name.isEmpty || _isUrl(name) || names.contains(name)) continue;
      names.add(name);
    }
    return names;
  }

  /// The `name` of [value]: a plain string, the `name` of an object, or — when
  /// the object only carries a JSON-LD `@id` — the `name` of the node with
  /// that `@id` in [nodes].
  static Object? _nameOf(Object? value, List<Map<String, Object?>> nodes) {
    if (value is String) return value;
    final object = jsonObject(value);
    if (object == null) return null;
    final name = _stringOf(object['name']);
    if (name != null) return name;
    final id = _stringOf(object['@id']);
    if (id == null) return null;
    for (final node in nodes) {
      if (_stringOf(node['@id']) == id) return _stringOf(node['name']);
    }
    return null;
  }

  /// Cleans the title of a meta tag / `<title>`: HTML entities are decoded and
  /// a trailing site suffix is stripped.
  static String? _cleanedTitle(String? raw, String? siteName) {
    if (raw == null) return null;
    final cleaned = _stripSiteSuffix(decodeHtmlEntities(raw), siteName);
    return cleaned.isEmpty ? null : cleaned;
  }

  /// The text of the `<title>` tag of [html], cleaned; `null` when there is
  /// none.
  static String? _titleFromHtml(String html, String? siteName) {
    final match = RegExp(
      r'<title[^>]*>(.*?)</title>',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(html);
    final raw = match?.group(1)?.trim();
    if (raw == null || raw.isEmpty) return null;
    final title = _stripSiteSuffix(decodeHtmlEntities(raw), siteName);
    return title.isEmpty ? null : title;
  }

  /// The known site suffixes stripped from titles, e.g. « L'Étranger —
  /// Wikipédia ».
  static const Set<String> _knownSiteSuffixes = {
    'wikipédia',
    'wikipedia',
    'babelio',
  };

  /// Strips [title] only when its trailing segment (after the LAST separator)
  /// is [siteName] or one of the well-known suffixes, compared case-
  /// insensitively. Subtitle separators like « Je voudrais pas crever -
  /// Édition collector » are kept untouched.
  static String _stripSiteSuffix(String title, String? siteName) {
    final trimmed = title.trim();
    final marker = RegExp(r'\s+(?:-|—|–|\|)\s+');
    Match? last;
    for (final match in marker.allMatches(trimmed)) {
      last = match;
    }
    if (last == null) return trimmed;
    final main = trimmed.substring(0, last.start).trim();
    final suffix = trimmed.substring(last.end).trim();
    if (main.isEmpty || suffix.isEmpty) return trimmed;
    final normalized = suffix.toLowerCase();
    if (siteName != null && normalized == siteName.trim().toLowerCase()) {
      return main;
    }
    return _knownSiteSuffixes.contains(normalized) ? main : trimmed;
  }

  /// A non-empty trimmed string, or `null`.
  static String? _stringOf(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  /// The `url` of an image: a plain URL string, an object with a `url`, or a
  /// list of both (the first usable entry wins).
  static String? _imageUrl(Object? value) {
    if (value is String) return _stringOf(value);
    if (value is List) {
      for (final entry in value) {
        final url = _imageUrl(entry);
        if (url != null) return url;
      }
      return null;
    }
    final object = jsonObject(value);
    return object == null ? null : _stringOf(object['url']);
  }

  /// Whether [value] is an http(s) link (author URLs and the like to skip).
  /// Only an explicit `http://` or `https://` prefix counts: a colon inside a
  /// name such as « Camus: Albert » must not be read as a URL scheme.
  static bool _isUrl(String value) {
    final lower = value.toLowerCase();
    return lower.startsWith('http://') || lower.startsWith('https://');
  }

  /// [value] as a strictly positive int: a number, or a numeric string.
  static int? _positiveInt(Object? value) {
    if (value is num && value > 0) return value.toInt();
    if (value is String) {
      final parsed = int.tryParse(value.trim());
      if (parsed != null && parsed > 0) return parsed;
    }
    return null;
  }

  /// The leading 4-digit year of [value] (e.g. `1972` from `1972-01-07`).
  static int? _yearOf(Object? value) {
    final text = _stringOf(value);
    if (text == null) return null;
    return int.tryParse(RegExp(r'^\d{4}').firstMatch(text)?.group(0) ?? '');
  }
}

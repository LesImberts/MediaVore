import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/core/network/dio_error_mapper.dart';
import 'package:mediavore/core/utils/json_maps.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_author.dart';

/// Fetches book metadata from the Open Library API.
@lazySingleton
class BookRemoteDataSource {
  static const String _baseUrl = 'https://openlibrary.org';
  static const String _coversBaseUrl = 'https://covers.openlibrary.org';

  final Dio dio;

  BookRemoteDataSource(this.dio);

  /// Strips hyphens and whitespace from [raw] ISBN strings.
  static String normalizeIsbn(String raw) =>
      raw.replaceAll(RegExp(r'[-\s]'), '').trim();

  /// Builds a cover image URL from an ISBN.
  static String coverUrlFromIsbn(String isbn) =>
      '$_coversBaseUrl/b/isbn/$isbn-L.jpg?default=false';

  /// Builds a cover image URL from an Open Library cover ID.
  static String coverUrlFromId(int coverId) =>
      '$_coversBaseUrl/b/id/$coverId-L.jpg?default=false';

  /// Builds a photo URL from an Open Library author photo ID.
  static String authorPhotoUrlFromId(int photoId) =>
      '$_coversBaseUrl/a/id/$photoId-L.jpg?default=false';

  /// Requests an Open Library cover without the default placeholder.
  ///
  /// Open Library serves a transparent 1×1 GIF when a cover is missing, so the
  /// app would paint an empty box; `default=false` makes the request return
  /// HTTP 404 instead, letting the widgets fall back to their title
  /// placeholder. Idempotent: an URL that already has a `default` parameter, or
  /// that is not hosted on `covers.openlibrary.org`, is returned unchanged.
  static String? withNoDefaultCover(String? url) {
    if (url == null || url.isEmpty) return url;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host != 'covers.openlibrary.org') return url;
    if (uri.queryParameters.containsKey('default')) return url;
    final query = uri.query.isEmpty
        ? 'default=false'
        : '${uri.query}&default=false';
    return uri.replace(query: query).toString();
  }

  /// Extracts the first four-digit year from a date string, if any.
  static int? parseYear(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return null;
    final match = RegExp(r'\d{4}').firstMatch(dateStr);
    if (match == null) return null;
    return int.tryParse(match.group(0)!);
  }

  /// Extracts a description string from either a raw [String] or an
  /// Open Library `{"value": "..."}` object.
  @visibleForTesting
  static String? parseDescription(Object? raw) {
    if (raw is String) return raw;
    final map = jsonObject(raw);
    final value = map?['value'];
    return value is String ? value : null;
  }

  /// Looks up a book by its ISBN (10 or 13 digit) using Open Library.
  ///
  /// Tries `/api/books.json` first and falls back to `/isbn/<isbn>.json` when
  /// the primary endpoint has no entry for [isbn]. Returns `null` when [isbn]
  /// is empty or Open Library reports no matching book.
  ///
  /// Throws an [AppException] on network, server (except 404), or parsing
  /// failures.
  Future<Book?> fetchBookByIsbn(String isbn) async {
    final normalized = normalizeIsbn(isbn);
    if (normalized.isEmpty) return null;

    return guardDioRequest('fetching book by ISBN', () async {
      final response = await dio.get<dynamic>(
        '$_baseUrl/api/books.json',
        queryParameters: {
          'bibkeys': 'ISBN:$normalized',
          'format': 'json',
          'jscmd': 'data',
        },
      );

      final data = jsonObject(response.data);
      if (data == null) {
        throw const ParsingException(
          'Expected JSON object from Open Library books API',
        );
      }

      final key = 'ISBN:$normalized';
      final bookData = jsonObject(data[key]);
      if (bookData == null) {
        return _fetchFromEditionsApi(normalized);
      }

      final authors = <String>[];
      final authorKeys = <String>[];
      for (final author in jsonObjectList(bookData['authors'])) {
        final name = author['name'];
        if (name is String && name.isNotEmpty) {
          authors.add(name);
        }
        final url = author['url'];
        if (url is String) {
          final extracted = _extractKeyFromUrl(url, 'authors');
          if (extracted != null) authorKeys.add(extracted);
        }
      }

      String? coverUrl;
      final cover = jsonObject(bookData['cover']);
      if (cover != null) {
        final candidate = cover['large'] ?? cover['medium'] ?? cover['small'];
        if (candidate is String && candidate.isNotEmpty) {
          coverUrl = withNoDefaultCover(candidate);
        }
      }
      coverUrl ??= coverUrlFromIsbn(normalized);

      String? publisher;
      final publishers = jsonObjectList(bookData['publishers']);
      if (publishers.isNotEmpty) {
        final name = publishers.first['name'];
        if (name is String && name.isNotEmpty) {
          publisher = name;
        }
      }

      final subjects = <String>[];
      for (final subject in jsonObjectList(bookData['subjects'])) {
        final name = subject['name'];
        if (name is String && name.isNotEmpty) {
          subjects.add(name);
        }
      }

      final editionDetails = await _fetchEditionDetails(normalized);

      return Book(
        isbn: normalized,
        openLibraryKey:
            editionDetails.workKey ??
            _extractKeyFromUrl(bookData['url'] as String?, 'books'),
        title: (bookData['title'] as String?) ?? '',
        authors: authors,
        authorKeys: authorKeys,
        coverUrl: coverUrl,
        publisher: publisher,
        publishYear: parseYear(bookData['publish_date'] as String?),
        pageCount: (bookData['number_of_pages'] as num?)?.toInt(),
        description: editionDetails.description,
        subjects: subjects,
      );
    });
  }

  /// Fetches book metadata for an Open Library work key (e.g. `/works/OL45804W`).
  ///
  /// Returns `null` when [workKey] is empty or the work returns HTTP 404.
  /// Throws an [AppException] on network, server, or parsing failures.
  Future<Book?> fetchBookByWorkKey(String workKey) async {
    final normalizedKey = _normalizeWorkKey(workKey);
    if (normalizedKey == null) return null;

    return guardDioRequest('fetching book work details', () async {
      final data = await _getJsonOrNullOn404('$_baseUrl$normalizedKey.json');
      if (data == null) return null;

      final authors = <String>[];
      final authorKeys = <String>[];
      for (final entry in jsonObjectList(data['authors'])) {
        final authorRef = jsonObject(entry['author']);
        final authorKey = authorRef?['key'];
        if (authorKey is String && authorKey.isNotEmpty) {
          authorKeys.add(authorKey);
          final name = await _fetchAuthorName(authorKey);
          if (name != null) authors.add(name);
        }
      }

      String? coverUrl;
      final covers = data['covers'];
      if (covers is List) {
        for (final id in covers) {
          if (id is int && id > 0) {
            coverUrl = coverUrlFromId(id);
            break;
          }
        }
      }

      final subjects = jsonStringList(data['subjects']);

      return Book(
        openLibraryKey: normalizedKey,
        title: (data['title'] as String?) ?? '',
        authors: authors,
        authorKeys: authorKeys,
        coverUrl: coverUrl,
        publishYear: parseYear(data['first_publish_date'] as String?),
        description: parseDescription(data['description']),
        subjects: subjects,
      );
    });
  }

  /// Open Library (MARC, ISO 639-2/B) codes of the app languages.
  static const Map<String, String> _marcLanguages = {'en': 'eng', 'fr': 'fre'};

  /// Open Library language code of an ISO 639-1 [code] (`fr` -> `fre`), or
  /// `null` when unknown.
  @visibleForTesting
  static String? marcLanguage(String? code) =>
      code == null ? null : _marcLanguages[code.toLowerCase()];

  static const String _searchFields =
      'key,title,author_name,author_key,isbn,cover_i,publisher,'
      'first_publish_year,number_of_pages_median,subject,language';

  /// Fields of the edition Open Library picks for the requested language.
  static const String _editionFields =
      ',editions,editions.key,editions.title,editions.language,'
      'editions.cover_i,editions.isbn';

  /// Searches books by title, author, or general query on Open Library.
  ///
  /// Results are works (one per work key). When [language] (ISO 639-1, e.g.
  /// `fr`) is a known app language, Open Library is asked for the edition in
  /// that language, whose title, cover and ISBN then replace the work's.
  ///
  /// Returns an empty list immediately when [query] is blank.
  /// Throws an [AppException] on network, server, or parsing failures.
  Future<List<Book>> searchBooks(
    String query, {
    int page = 1,
    int limit = 20,
    String? language,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final marc = marcLanguage(language);

    return guardDioRequest('searching books', () async {
      final response = await dio.get<dynamic>(
        '$_baseUrl/search.json',
        queryParameters: {
          'q': trimmed,
          'page': page,
          'limit': limit,
          'fields': marc == null
              ? _searchFields
              : _searchFields + _editionFields,
          if (marc != null) 'lang': language!.toLowerCase(),
        },
      );

      final data = jsonObject(response.data);
      if (data == null) {
        throw const ParsingException(
          'Expected JSON object from Open Library search API',
        );
      }

      final docs = jsonObjectList(data['docs']);
      final books = <Book>[];

      for (final doc in docs) {
        final title = doc['title'];
        if (title is! String || title.isEmpty) continue;

        final isbn = _pickPreferredIsbn(doc['isbn']);
        final openLibraryKey = doc['key'] as String?;
        if (isbn == null && openLibraryKey == null) continue;

        final authors = jsonStringList(doc['author_name']);
        final authorKeys = [
          for (final key in jsonStringList(doc['author_key']))
            key.startsWith('/authors/') ? key : '/authors/$key',
        ];

        final coverId = (doc['cover_i'] as num?)?.toInt();
        String? coverUrl;
        if (coverId != null && coverId > 0) {
          coverUrl = coverUrlFromId(coverId);
        } else if (isbn != null) {
          coverUrl = coverUrlFromIsbn(isbn);
        }

        final publishers = jsonStringList(doc['publisher']);
        final languages = jsonStringList(doc['language']);

        final work = Book(
          isbn: isbn,
          openLibraryKey: openLibraryKey,
          title: title,
          authors: authors,
          authorKeys: authorKeys,
          coverUrl: coverUrl,
          publisher: publishers.isNotEmpty ? publishers.first : null,
          publishYear: (doc['first_publish_year'] as num?)?.toInt(),
          pageCount: (doc['number_of_pages_median'] as num?)?.toInt(),
          subjects: jsonStringList(doc['subject']),
          language: languages.isNotEmpty ? languages.first : null,
        );
        books.add(marc == null ? work : _withEdition(work, doc, marc));
      }

      return books;
    });
  }

  /// Fetches an author by its Open Library key (e.g. `/authors/OL23919A`).
  ///
  /// Returns `null` when the author does not exist. Throws an [AppException]
  /// on network, server, or parsing failures.
  Future<BookAuthor?> fetchAuthor(String authorKey) async {
    final normalizedKey = _normalizeAuthorKey(authorKey);
    if (normalizedKey == null) return null;

    return guardDioRequest('fetching author details', () async {
      final data = await _getJsonOrNullOn404('$_baseUrl$normalizedKey.json');
      if (data == null) return null;

      String? photoUrl;
      final photos = data['photos'];
      if (photos is List) {
        for (final id in photos) {
          if (id is int && id > 0) {
            photoUrl = authorPhotoUrlFromId(id);
            break;
          }
        }
      }

      final name = data['name'];
      return BookAuthor(
        key: normalizedKey,
        name: name is String && name.isNotEmpty ? name : '',
        bio: parseDescription(data['bio']),
        photoUrl: photoUrl,
        birthDate: data['birth_date'] as String?,
        deathDate: data['death_date'] as String?,
      );
    });
  }

  /// Applies to [work] the title, cover and ISBN of the first edition of
  /// [doc] written in [marc]; the work key stays the book's identity.
  static Book _withEdition(Book work, Map<String, dynamic> doc, String marc) {
    final editions = jsonObjectList(jsonObject(doc['editions'])?['docs']);
    for (final edition in editions) {
      if (!jsonStringList(edition['language']).contains(marc)) continue;
      final title = edition['title'];
      final coverId = (edition['cover_i'] as num?)?.toInt();
      final isbn = _pickPreferredIsbn(edition['isbn']);
      return work.copyWith(
        title: title is String && title.trim().isNotEmpty ? title : null,
        coverUrl: coverId != null && coverId > 0
            ? coverUrlFromId(coverId)
            : null,
        isbn: isbn,
        language: marc,
      );
    }
    return work;
  }

  /// Fetches the works of an Open Library subject
  /// (`GET /subjects/<subject>.json`).
  Future<List<Book>> fetchSubjectBooks(String subject, {int limit = 20}) async {
    final slug = _subjectSlug(subject);
    if (slug.isEmpty) return const [];

    return guardDioRequest('fetching subject books', () async {
      final response = await dio.get<dynamic>(
        '$_baseUrl/subjects/$slug.json',
        queryParameters: {'limit': limit},
      );
      final data = jsonObject(response.data);
      if (data == null) {
        throw const ParsingException(
          'Expected JSON object from Open Library subject API',
        );
      }
      return _booksFromWorkDocs(jsonObjectList(data['works']));
    });
  }

  /// Fetches the works of an Open Library author
  /// (`GET /authors/<key>/works.json`).
  Future<List<Book>> fetchAuthorWorks(
    String authorKey, {
    int limit = 50,
  }) async {
    final normalized = _normalizeAuthorKey(authorKey);
    if (normalized == null) return const [];

    return guardDioRequest('fetching author works', () async {
      final response = await dio.get<dynamic>(
        '$_baseUrl$normalized/works.json',
        queryParameters: {'limit': limit},
      );
      final data = jsonObject(response.data);
      if (data == null) {
        throw const ParsingException(
          'Expected JSON object from Open Library author works API',
        );
      }
      final authorName = await _fetchAuthorName(normalized);
      return [
        for (final book in _booksFromWorkDocs(jsonObjectList(data['entries'])))
          book.authors.isEmpty && authorName != null
              ? book.copyWith(authors: [authorName])
              : book,
      ];
    });
  }

  /// Fetches the works trending on Open Library this week
  /// (`GET /trending/weekly.json`).
  Future<List<Book>> fetchTrendingBooks({int limit = 20}) async {
    return guardDioRequest('fetching trending books', () async {
      final response = await dio.get<dynamic>(
        '$_baseUrl/trending/weekly.json',
        queryParameters: {'limit': limit},
      );
      final data = jsonObject(response.data);
      if (data == null) {
        throw const ParsingException(
          'Expected JSON object from Open Library trending API',
        );
      }
      return _booksFromWorkDocs(jsonObjectList(data['works']));
    });
  }

  /// Parses the work documents of the subject, author and trending APIs,
  /// which share the search result fields.
  List<Book> _booksFromWorkDocs(List<Map<String, dynamic>> docs) {
    final books = <Book>[];
    for (final doc in docs) {
      final book = _bookFromWorkDoc(doc);
      if (book != null) books.add(book);
    }
    return books;
  }

  static Book? _bookFromWorkDoc(Map<String, dynamic> doc) {
    final title = doc['title'];
    if (title is! String || title.isEmpty) return null;
    final key = doc['key'];
    final openLibraryKey = key is String && key.isNotEmpty ? key : null;

    final authors = <String>[];
    final authorKeys = <String>[];
    // The subject API documents carry `authors: [{key, name}]`; the search,
    // author and trending sub-APIs also expose the flattened `author_name` /
    // `author_key` fields. Prefer the structured array when present.
    for (final author in jsonObjectList(doc['authors'])) {
      final name = author['name'];
      if (name is String && name.isNotEmpty) authors.add(name);
      final key = author['key'];
      if (key is String && key.isNotEmpty) {
        authorKeys.add(key.startsWith('/authors/') ? key : '/authors/$key');
      }
    }
    if (authors.isEmpty) authors.addAll(jsonStringList(doc['author_name']));
    if (authorKeys.isEmpty) {
      authorKeys.addAll([
        for (final key in jsonStringList(doc['author_key']))
          key.startsWith('/authors/') ? key : '/authors/$key',
      ]);
    }

    int? coverId =
        (doc['cover_i'] as num?)?.toInt() ?? (doc['cover_id'] as num?)?.toInt();
    if (coverId == null || coverId <= 0) {
      final covers = doc['covers'];
      if (covers is List) {
        for (final id in covers) {
          if (id is int && id > 0) {
            coverId = id;
            break;
          }
        }
      }
    }

    return Book(
      openLibraryKey: openLibraryKey,
      title: title,
      authors: authors,
      authorKeys: authorKeys,
      coverUrl: coverId != null && coverId > 0 ? coverUrlFromId(coverId) : null,
      publishYear:
          (doc['first_publish_year'] as num?)?.toInt() ??
          parseYear(doc['first_publish_date'] as String?),
      pageCount:
          (doc['number_of_pages_median'] as num?)?.toInt() ??
          (doc['number_of_pages'] as num?)?.toInt(),
      subjects: jsonStringList(doc['subject'] ?? doc['subjects']),
    );
  }

  /// Open Library subject path segment: lowercase words joined by `_`
  /// (`Science fiction` -> `science_fiction`).
  @visibleForTesting
  static String subjectSlug(String subject) => _subjectSlug(subject);

  static String _subjectSlug(String subject) {
    final trimmed = subject.trim().toLowerCase();
    if (trimmed.isEmpty) return '';
    return trimmed.replaceAll(RegExp(r'\s+'), '_');
  }

  static String? _normalizeAuthorKey(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final match = RegExp(r'/authors/([^/]+)').firstMatch(trimmed);
    if (match != null) return '/authors/${match.group(1)}';
    return trimmed.startsWith('/authors/')
        ? trimmed
        : '/authors/${trimmed.replaceFirst(RegExp(r'^/'), '')}';
  }

  Future<Book?> _fetchFromEditionsApi(String isbn) async {
    final data = await _getJsonOrNullOn404('$_baseUrl/isbn/$isbn.json');
    if (data == null) return null;

    final authors = <String>[];
    final authorKeys = <String>[];
    for (final authorRef in jsonObjectList(data['authors'])) {
      final key = authorRef['key'];
      if (key is String && key.isNotEmpty) {
        authorKeys.add(key);
        final name = await _fetchAuthorName(key);
        if (name != null) authors.add(name);
      }
    }

    String? coverUrl;
    final covers = data['covers'];
    if (covers is List) {
      for (final id in covers) {
        if (id is int && id > 0) {
          coverUrl = coverUrlFromId(id);
          break;
        }
      }
    }
    coverUrl ??= coverUrlFromIsbn(isbn);

    final publishers = jsonStringList(data['publishers']);
    final works = jsonObjectList(data['works']);
    final workKey = works.isNotEmpty ? works.first['key'] as String? : null;

    var description = parseDescription(data['description']);
    if (description == null && workKey != null) {
      description = await _fetchWorkDescription(workKey);
    }

    return Book(
      isbn: isbn,
      openLibraryKey: workKey ?? (data['key'] as String?),
      title: (data['title'] as String?) ?? '',
      authors: authors,
      authorKeys: authorKeys,
      coverUrl: coverUrl,
      publisher: publishers.isNotEmpty ? publishers.first : null,
      publishYear: parseYear(data['publish_date'] as String?),
      pageCount: (data['number_of_pages'] as num?)?.toInt(),
      description: description,
      subjects: jsonStringList(data['subjects']),
    );
  }

  Future<({String? description, String? workKey})> _fetchEditionDetails(
    String isbn,
  ) async {
    try {
      final data = await _getJsonOrNullOn404('$_baseUrl/isbn/$isbn.json');
      if (data == null) return (description: null, workKey: null);

      final works = jsonObjectList(data['works']);
      final workKey = works.isNotEmpty ? works.first['key'] as String? : null;

      var description = parseDescription(data['description']);
      if (description == null && workKey != null) {
        description = await _fetchWorkDescription(workKey);
      }
      return (description: description, workKey: workKey);
    } on DioException {
      // Description enrichment is best-effort after a successful primary fetch.
      return (description: null, workKey: null);
    } on AppException {
      return (description: null, workKey: null);
    }
  }

  Future<String?> _fetchWorkDescription(String workKey) async {
    try {
      final workData = await _getJsonOrNullOn404('$_baseUrl$workKey.json');
      return parseDescription(workData?['description']);
    } on DioException {
      return null;
    } on AppException {
      return null;
    }
  }

  Future<String?> _fetchAuthorName(String authorKey) async {
    try {
      final data = await _getJsonOrNullOn404('$_baseUrl$authorKey.json');
      final name = data?['name'];
      return name is String && name.isNotEmpty ? name : null;
    } on DioException {
      return null;
    } on AppException {
      return null;
    }
  }

  Future<Map<String, dynamic>?> _getJsonOrNullOn404(String url) async {
    try {
      final response = await dio.get<dynamic>(url);
      final data = jsonObject(response.data);
      if (data == null) {
        throw ParsingException('Expected JSON object from $url');
      }
      return data;
    } on DioException catch (e) {
      if (e.type == DioExceptionType.badResponse &&
          e.response?.statusCode == 404) {
        return null;
      }
      rethrow;
    }
  }

  static String? _pickPreferredIsbn(Object? rawIsbns) {
    if (rawIsbns is! List || rawIsbns.isEmpty) return null;
    String? fallback;
    for (final entry in rawIsbns) {
      final value = entry?.toString().trim() ?? '';
      if (value.isEmpty) continue;
      fallback ??= value;
      if (value.length == 13) return value;
    }
    return fallback;
  }

  static String? _normalizeWorkKey(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    return trimmed.startsWith('/') ? trimmed : '/$trimmed';
  }

  static String? _extractKeyFromUrl(String? url, String segment) {
    if (url == null || url.isEmpty) return null;
    final match = RegExp('/$segment/([^/]+)').firstMatch(url);
    if (match == null) return null;
    return '/$segment/${match.group(1)}';
  }
}

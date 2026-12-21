import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/core/network/dio_error_mapper.dart';
import 'package:mediavore/core/security/google_books_key_store.dart';
import 'package:mediavore/core/utils/json_maps.dart';
import 'package:mediavore/features/books/data/datasources/book_remote_data_source.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/services/isbn.dart';

/// Fetches book metadata from the Google Books API, used as the fallback when
/// Open Library has no entry for an ISBN.
@lazySingleton
class GoogleBooksDataSource {
  static const String _baseUrl = 'https://www.googleapis.com/books/v1/volumes';

  /// Google Books error reasons that mean the request quota is exhausted.
  static const Set<String> _quotaReasons = {
    'rateLimitExceeded',
    'dailyLimitExceeded',
    'userRateLimitExceeded',
    'quotaExceeded',
    'RATE_LIMIT_EXCEEDED',
  };

  /// Google Books error reasons that mean the API key was rejected.
  static const Set<String> _invalidKeyReasons = {
    'keyInvalid',
    'API_KEY_INVALID',
  };

  /// Google Books error reasons that mean the API is not enabled in the
  /// project backing the key (e.g. `accessNotConfigured` on `errors[]` and
  /// `SERVICE_DISABLED` on `details[]`).
  static const Set<String> _serviceDisabledReasons = {
    'accessNotConfigured',
    'SERVICE_DISABLED',
  };

  /// Google Books error reasons that mean the key is restricted to other APIs
  /// and cannot call Books API (`API_KEY_SERVICE_BLOCKED` on `details[]`).
  static const Set<String> _serviceBlockedReasons = {'API_KEY_SERVICE_BLOCKED'};

  final Dio dio;
  final GoogleBooksKeyStore keyStore;

  GoogleBooksDataSource({required this.dio, required this.keyStore});

  /// Looks up a book by its ISBN (10 or 13 digit) using the Google Books API.
  ///
  /// Returns `null` without making a request when [isbn] is not a valid ISBN
  /// or no API key is set, and when Google Books reports no matching volume.
  /// Throws a [QuotaExceededException] when the request quota is exhausted, an
  /// [InvalidApiKeyException] when the key is rejected, and an [AppException]
  /// on network, server or parsing failures.
  Future<Book?> fetchBookByIsbn(String isbn) async {
    final isbn13 = Isbn.toIsbn13(isbn);
    if (isbn13 == null || !keyStore.hasValue) return null;

    return guardDioRequest('fetching book from Google Books', () async {
      final response = await _searchVolumes(isbn13);
      final data = jsonObject(response.data);
      if (data == null) {
        throw const ParsingException(
          'Expected JSON object from Google Books API',
        );
      }
      final volumes = jsonObjectList(data['items']);
      if (volumes.isEmpty) return null;
      return _bookFromVolume(isbn13, volumes.first);
    });
  }

  /// `GET /volumes?q=isbn:<isbn13>&key=<key>`. Errors are mapped here so a
  /// quota or invalid-key response becomes its own exception before
  /// [guardDioRequest] flattens them.
  Future<Response<dynamic>> _searchVolumes(String isbn13) async {
    try {
      return await dio.get<dynamic>(
        _baseUrl,
        queryParameters: {'q': 'isbn:$isbn13', 'key': keyStore.value},
      );
    } on DioException catch (e) {
      final mapped = _mapError(e);
      if (mapped != null) throw mapped;
      rethrow;
    }
  }

  /// Maps a Google Books [DioException] to the matching [AppException], or
  /// `null` when [guardDioRequest] should normalize it as a generic failure.
  ///
  /// Order matters: quota first, then a rejected key split by
  /// [ApiKeyRejection] so the user is told exactly what to fix (wrong key,
  /// API not enabled, key restricted elsewhere).
  AppException? _mapError(DioException e) {
    final reasons = _errorReasons(e);
    if (e.response?.statusCode == 429 || reasons.any(_quotaReasons.contains)) {
      return QuotaExceededException(
        'Google Books',
        'Google Books API quota exceeded',
        e,
      );
    }
    if (reasons.any(_invalidKeyReasons.contains)) {
      return InvalidApiKeyException(
        'The Google Books API key was rejected',
        cause: e,
      );
    }
    if (reasons.any(_serviceDisabledReasons.contains)) {
      return InvalidApiKeyException(
        'The Google Books API is not enabled for this key',
        reason: ApiKeyRejection.serviceDisabled,
        cause: e,
      );
    }
    if (reasons.any(_serviceBlockedReasons.contains)) {
      return InvalidApiKeyException(
        'The Google Books API key is restricted to other APIs',
        reason: ApiKeyRejection.serviceBlocked,
        cause: e,
      );
    }
    return null;
  }

  /// Every reason of a failed Google Books response: `error.reason`,
  /// `error.errors[].reason` and `error.details[].reason` (the current API
  /// usually reports them on `details[]` only, as `ErrorInfo.reason`).
  ///
  /// The `API_KEY_INVALID` shape was captured live; the
  /// `accessNotConfigured`/`SERVICE_DISABLED` and
  /// `API_KEY_SERVICE_BLOCKED` shapes follow the documented Google error
  /// format.
  static Set<String> _errorReasons(DioException e) {
    final error = jsonObject(jsonObject(e.response?.data)?['error']);
    if (error == null) return const {};
    return {
      for (final entry in [
        error,
        ...jsonObjectList(error['errors']),
        ...jsonObjectList(error['details']),
      ])
        if (entry['reason'] case final String reason when reason.isNotEmpty)
          reason,
    };
  }

  /// Maps the first Google Books [volume] to a [Book] keyed by its volume id;
  /// `null` when the volume has no usable title. [isbn13] keeps the requested
  /// ISBN when the volume lists none.
  static Book? _bookFromVolume(String isbn13, Map<String, dynamic> volume) {
    final info = jsonObject(volume['volumeInfo']);
    if (info == null) return null;
    final title = info['title'];
    if (title is! String || title.trim().isEmpty) return null;

    final volumeId = volume['id'];
    final images = jsonObject(info['imageLinks']);
    final thumbnail = images?['thumbnail'] ?? images?['smallThumbnail'];

    return Book(
      googleBooksId: volumeId is String && volumeId.trim().isNotEmpty
          ? volumeId.trim()
          : null,
      isbn: _isbn13Of(info) ?? isbn13,
      title: title,
      authors: jsonStringList(info['authors']),
      coverUrl: _toHttps(thumbnail as String?),
      publisher: info['publisher'] as String?,
      publishYear: BookRemoteDataSource.parseYear(
        info['publishedDate'] as String?,
      ),
      pageCount: (info['pageCount'] as num?)?.toInt(),
      description: info['description'] as String?,
      subjects: jsonStringList(info['categories']),
      language: info['language'] as String?,
    );
  }

  /// ISBN-13 among the volume's industry identifiers for the book itself
  /// (which may differ from the requested one), or `null` when none is valid.
  static String? _isbn13Of(Map<String, dynamic> info) {
    for (final identifier in jsonObjectList(info['industryIdentifiers'])) {
      final isbn13 = Isbn.toIsbn13(identifier['identifier'] as String?);
      if (isbn13 != null) return isbn13;
    }
    return null;
  }

  /// Rewrites [url] to HTTPS; Google Books serves `http://` thumbnails, which
  /// Android blocks.
  static String? _toHttps(String? url) {
    if (url == null || url.isEmpty) return null;
    return url.startsWith('http://') ? 'https://${url.substring(7)}' : url;
  }
}

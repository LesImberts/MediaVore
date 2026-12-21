/// Base class for all application exceptions.
abstract class AppException implements Exception {
  final String message;
  final dynamic cause;

  const AppException(this.message, [this.cause]);

  @override
  String toString() =>
      '$runtimeType: $message${cause != null ? ' (cause: $cause)' : ''}';
}

/// Exception thrown when there's a server error (4xx or 5xx status codes).
class ServerException extends AppException {
  final int? statusCode;

  const ServerException(super.message, [this.statusCode, super.cause]);
}

/// Exception thrown when there's a network connectivity issue.
class NetworkException extends AppException {
  const NetworkException(super.message, [super.cause]);
}

/// Exception thrown when the API response format is unexpected.
class ParsingException extends AppException {
  const ParsingException(super.message, [super.cause]);
}

/// Exception thrown when required configuration (like API keys) is missing.
class ConfigurationException extends AppException {
  const ConfigurationException(super.message, [super.cause]);
}

/// Exception thrown when a TMDB-only operation is called with a manual media
/// ID (`id < 0`).
class InvalidMediaIdException extends AppException {
  const InvalidMediaIdException(super.message, [super.cause]);
}

/// Exception thrown when the request quota of a remote service is exhausted.
class QuotaExceededException extends AppException {
  /// Name of the service whose quota was exhausted (e.g. 'Google Books').
  final String source;

  const QuotaExceededException(this.source, super.message, [super.cause]);
}

/// Why an API key was rejected by the service using it.
enum ApiKeyRejection {
  /// The key itself was rejected (missing, mistyped or revoked).
  invalid,

  /// The service the key belongs to was not enabled for the Google Cloud
  /// project.
  serviceDisabled,

  /// The key is restricted to other APIs and cannot call the service.
  serviceBlocked,
}

/// Exception thrown when an API key was rejected by the service using it.
class InvalidApiKeyException extends AppException {
  /// Why the key was rejected; defaults to [ApiKeyRejection.invalid].
  final ApiKeyRejection reason;

  const InvalidApiKeyException(
    String message, {
    this.reason = ApiKeyRejection.invalid,
    Object? cause,
  }) : super(message, cause);
}

/// Why a video link could not be resolved to media metadata.
enum VideoLinkFailure { invalidUrl, notFound, network, noMetadata }

/// Exception thrown when resolving a video link to metadata fails.
class VideoLinkException extends AppException {
  final VideoLinkFailure reason;

  const VideoLinkException(this.reason, super.message, [super.cause]);
}

/// Why a book link could not be resolved to book metadata.
enum BookLinkFailure { invalidUrl, notFound, network, noMetadata }

/// Exception thrown when resolving a book link to metadata fails.
class BookLinkException extends AppException {
  final BookLinkFailure reason;

  const BookLinkException(this.reason, super.message, [super.cause]);
}

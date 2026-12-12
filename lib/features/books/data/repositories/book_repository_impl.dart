import 'package:injectable/injectable.dart';
import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/features/books/data/datasources/book_remote_data_source.dart';
import 'package:mediavore/features/books/data/datasources/google_books_data_source.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_author.dart';
import 'package:mediavore/features/books/domain/repositories/book_repository.dart';

/// Remote-backed implementation of [BookRepository].
@LazySingleton(as: BookRepository)
class BookRepositoryImpl implements BookRepository {
  final BookRemoteDataSource remoteDataSource;
  final GoogleBooksDataSource googleBooksDataSource;

  BookRepositoryImpl({
    required this.remoteDataSource,
    required this.googleBooksDataSource,
  });

  @override
  Future<Book?> fetchBookByIsbn(String isbn) async {
    Book? openLibrary;
    AppException? olError;
    StackTrace? olStackTrace;
    try {
      openLibrary = await remoteDataSource.fetchBookByIsbn(isbn);
    } on AppException catch (e, st) {
      // Open Library failed; the Google Books fallback may still answer.
      olError = e;
      olStackTrace = st;
    }
    if (openLibrary != null && openLibrary.title.trim().isNotEmpty) {
      return openLibrary;
    }

    final Book? googleBook;
    try {
      googleBook = await googleBooksDataSource.fetchBookByIsbn(isbn);
    } on AppException catch (e) {
      // Open Library failed too: keep its error unless Google explicitly
      // blames quota or the API key (those deserve their own message). A
      // network failure must not look like "not found".
      if (olError != null &&
          e is! QuotaExceededException &&
          e is! InvalidApiKeyException) {
        Error.throwWithStackTrace(olError, olStackTrace!);
      }
      rethrow;
    }
    // Open Library failed and Google Books has nothing either: report the
    // Open Library error rather than pretending the ISBN was not found.
    if (googleBook == null && olError != null) {
      Error.throwWithStackTrace(olError, olStackTrace!);
    }
    return googleBook;
  }

  @override
  Future<Book?> fetchBookByWorkKey(String workKey) =>
      remoteDataSource.fetchBookByWorkKey(workKey);

  @override
  Future<List<Book>> searchBooks(
    String query, {
    int page = 1,
    int limit = 20,
    String? language,
  }) => remoteDataSource.searchBooks(
    query,
    page: page,
    limit: limit,
    language: language,
  );

  @override
  Future<BookAuthor?> fetchAuthor(String authorKey) =>
      remoteDataSource.fetchAuthor(authorKey);

  @override
  Future<List<Book>> fetchSubjectBooks(String subject, {int limit = 20}) =>
      remoteDataSource.fetchSubjectBooks(subject, limit: limit);

  @override
  Future<List<Book>> fetchAuthorWorks(String authorKey, {int limit = 50}) =>
      remoteDataSource.fetchAuthorWorks(authorKey, limit: limit);

  @override
  Future<List<Book>> fetchTrendingBooks({int limit = 20}) =>
      remoteDataSource.fetchTrendingBooks(limit: limit);
}

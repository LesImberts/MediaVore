import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_author.dart';

/// Repository for fetching book metadata from remote book sources.
abstract class BookRepository {
  /// Fetches book metadata by its ISBN-10 or ISBN-13.
  ///
  /// Open Library is asked first; when it has no entry for [isbn] (or only a
  /// blank-title stub), Google Books is tried as a fallback (with the API key
  /// the user optionally set). Returns `null` when no source matches [isbn].
  /// When Open Library fails and Google Books also fails, the Open Library
  /// error is rethrown — a network failure must not look like "not found" —
  /// unless Google Books blames quota or an invalid API key, in which case
  /// that error is rethrown instead.
  /// Throws an [AppException] on network, server, or parsing failures.
  Future<Book?> fetchBookByIsbn(String isbn);

  /// Fetches book metadata by its Open Library work key (e.g. `/works/OL45804W`).
  ///
  /// Returns `null` when the work does not exist.
  /// Throws an [AppException] on network, server, or parsing failures.
  Future<Book?> fetchBookByWorkKey(String workKey);

  /// Searches books remotely by title, author, ISBN, or free-text query.
  ///
  /// [language] (ISO 639-1) selects the edition used for title and cover.
  /// Throws an [AppException] on network, server, or parsing failures.
  Future<List<Book>> searchBooks(
    String query, {
    int page = 1,
    int limit = 20,
    String? language,
  });

  /// Fetches an author (name, bio, photo, dates) by its Open Library key
  /// (e.g. `/authors/OL23919A`).
  ///
  /// Returns `null` when the author does not exist.
  Future<BookAuthor?> fetchAuthor(String authorKey);

  /// Fetches the most popular works of an Open Library [subject]
  /// (`GET /subjects/<subject>.json`).
  ///
  /// Returns an empty list when [subject] is blank; throws an [AppException]
  /// on network, server, or parsing failures.
  Future<List<Book>> fetchSubjectBooks(String subject, {int limit = 20});

  /// Fetches the works of an Open Library author (bare `OL23919A` or
  /// `/authors/OL23919A`).
  ///
  /// Returns an empty list when [authorKey] is blank; throws an [AppException]
  /// on network, server, or parsing failures.
  Future<List<Book>> fetchAuthorWorks(String authorKey, {int limit = 50});

  /// Fetches the works trending on Open Library this week
  /// (`GET /trending/weekly.json`).
  ///
  /// Throws an [AppException] on network, server, or parsing failures.
  Future<List<Book>> fetchTrendingBooks({int limit = 20});
}

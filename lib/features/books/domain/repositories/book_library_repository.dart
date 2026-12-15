import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';

/// Local persistence of the user's books and their reading state.
///
/// Every mutation that targets a missing book or read throws a
/// [StateError]. Status and page transitions follow `BookProgressRules`;
/// no transition deletes a past read: only [deleteRead] does.
abstract class BookLibraryRepository {
  /// Adds [book] to the library, or returns the existing entry with the same
  /// `(source, sourceId)` — or with the same normalized ISBN-13 across
  /// sources — unchanged.
  ///
  /// Without [source] and [sourceId], the book is keyed by
  /// `BookSources.keyOf`: its normalized Open Library key, else its Google
  /// Books volume id, else its ISBN-13 (`BookSources.isbn`); an
  /// [ArgumentError] is thrown when none is available.
  Future<LibraryBook> addBook(
    Book book, {
    String? source,
    String? sourceId,
    BookStatus status,
  });

  /// Removes a book and all its reads. No-op when absent.
  Future<void> removeBook(int bookId);

  Future<LibraryBook?> getBook(int bookId);

  Future<LibraryBook?> findBySource(String source, String sourceId);

  /// Returns the library entry matching a book: the one keyed
  /// `(source, sourceId)`, else — when [isbn13] normalizes to a non-null
  /// ISBN-13 — the oldest entry carrying that ISBN across all sources.
  /// `null` when none matches.
  Future<LibraryBook?> findMatching({
    required String source,
    required String sourceId,
    String? isbn13,
  });

  /// All books, optionally filtered by [status], most recently updated first.
  Future<List<LibraryBook>> getBooks({BookStatus? status});

  /// Emits [getBooks] now and after every change to books or reads.
  Stream<List<LibraryBook>> watchBooks();

  /// Emits the book keyed `(source, sourceId)` now and after every change,
  /// `null` while it is not in the library. With [isbn13], a book not keyed
  /// this way falls back to the oldest entry carrying the normalized ISBN-13
  /// across all sources.
  Stream<LibraryBook?> watchBook(
    String source,
    String sourceId, {
    String? isbn13,
  });

  /// Sets status, page and update time exactly as given, without transition
  /// rules nor read changes: undoes a change whose previous state is known.
  Future<LibraryBook> restoreProgress(
    int bookId, {
    required BookStatus status,
    required int currentPage,
    required DateTime updatedAt,
  });

  /// Moves the book to [status]. Moving to « Lu » records a read finished at
  /// [finishedAt] (default: now).
  Future<LibraryBook> setStatus(
    int bookId,
    BookStatus status, {
    DateTime? finishedAt,
  });

  /// Sets the current page (clamped); may change the status and record a read
  /// finished at [finishedAt] (default: now).
  Future<LibraryBook> setCurrentPage(
    int bookId,
    int page, {
    DateTime? finishedAt,
  });

  /// Overrides the number of pages (marked manual); clamps the current page.
  Future<LibraryBook> setPageCount(int bookId, int pageCount);

  /// Records a finished read (« Relu ») and moves the book to « Lu ».
  Future<LibraryBook> addRead(int bookId, {DateTime? finishedAt});

  /// Changes the finish date of a read.
  Future<LibraryBook> updateRead(int readId, DateTime finishedAt);

  /// Deletes one read. When it was the last read of a « Lu » book, the book
  /// goes back to « En cours » (page kept).
  Future<LibraryBook> deleteRead(int readId);

  /// Adds the manual link `[tmdbId]:[type]` to the book, deduplicated.
  Future<LibraryBook> addLinkedMedia(int bookId, int tmdbId, MediaType type);

  /// Removes the manual link `[tmdbId]:[type]` from the book; a no-op when
  /// it is absent.
  Future<LibraryBook> removeLinkedMedia(int bookId, int tmdbId, MediaType type);

  /// Sets the series (cycle) of the book.
  ///
  /// [seriesName] is trimmed; an empty name clears the series and resets
  /// [seriesPosition] to `null`. Unlike progress changes, this does not touch
  /// `updatedAt`. Throws a [StateError] when the book is absent.
  Future<LibraryBook> setSeries(
    int bookId, {
    String? seriesName,
    double? seriesPosition,
  });
}

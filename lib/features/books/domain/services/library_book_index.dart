import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_sources.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/domain/services/isbn.dart';

/// In-memory index of a [LibraryBook] list.
///
/// Entries are reachable by their `(source, sourceId)` key and, across all
/// sources, by their ISBN-13: a book already added under another source is
/// still recognized. When several existing entries share an ISBN, the oldest
/// is picked (`addedAt` min, then `id` min), deterministically.
class LibraryBookIndex {
  LibraryBookIndex.from(List<LibraryBook> books)
    : _byKey = {
        for (final book in books) _keyOf(book.source, book.sourceId): book,
      },
      _byIsbn = _indexByIsbn(books);

  final Map<String, LibraryBook> _byKey;
  final Map<String, LibraryBook> _byIsbn;

  /// Entry keyed `(source, sourceId)`, or `null`.
  LibraryBook? byKey(String source, String sourceId) =>
      _byKey[_keyOf(source, sourceId)];

  /// The oldest entry with the normalized ISBN-13 of [raw], or `null`.
  LibraryBook? byIsbn(String? raw) {
    final isbn13 = Isbn.toIsbn13(raw);
    return isbn13 == null ? null : _byIsbn[isbn13];
  }

  /// Entry keyed `(source, sourceId)`, else the oldest one with [isbn].
  LibraryBook? lookupKey(String source, String sourceId, {String? isbn}) =>
      byKey(source, sourceId) ?? byIsbn(isbn);

  /// Entry matching [book]: its `BookSources.keyOf` key, else — when the book
  /// has an ISBN — the oldest entry carrying that ISBN, all sources included.
  LibraryBook? lookup(Book book) {
    final key = BookSources.keyOf(book);
    if (key == null) return null;
    return lookupKey(key.$1, key.$2, isbn: book.isbn);
  }

  /// Whether [book] is in the library (by key or by ISBN-13).
  bool contains(Book book) => lookup(book) != null;

  static String _keyOf(String source, String sourceId) =>
      '$source\u0000$sourceId';

  static Map<String, LibraryBook> _indexByIsbn(List<LibraryBook> books) {
    final byIsbn = <String, LibraryBook>{};
    for (final book in books) {
      final isbn13 = Isbn.toIsbn13(book.isbn13);
      if (isbn13 == null) continue;
      final current = byIsbn[isbn13];
      if (current == null || _isOlder(book, current)) byIsbn[isbn13] = book;
    }
    return byIsbn;
  }

  static bool _isOlder(LibraryBook a, LibraryBook b) {
    final byDate = a.addedAt.compareTo(b.addedAt);
    if (byDate != 0) return byDate < 0;
    return a.id < b.id;
  }
}

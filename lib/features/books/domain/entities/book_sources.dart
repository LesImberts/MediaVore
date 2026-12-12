import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/domain/services/isbn.dart';

/// Known values of `LibraryBook.source`.
///
/// `(source, sourceId)` identifies a book across devices, exports and imports.
abstract final class BookSources {
  /// Open Library; `sourceId` is the bare work or edition key (`OL45804W`).
  static const openLibrary = 'openlibrary';

  /// Open Library result without a work key; `sourceId` is the ISBN-13.
  static const isbn = 'isbn';

  /// Google Books; `sourceId` is the volume id.
  static const google = 'google';

  /// Book entered by hand; `sourceId` is a locally generated identifier.
  static const manual = 'manual';

  /// Default `(source, sourceId)` of a remote [book]: its normalized Open
  /// Library key, else its Google Books volume id, else its ISBN-13; `null`
  /// when it has neither.
  static (String, String)? keyOf(Book book) {
    final olKey = normalizeOpenLibraryKey(book.openLibraryKey);
    if (olKey != null) return (openLibrary, olKey);
    final googleId = book.googleBooksId?.trim();
    if (googleId != null && googleId.isNotEmpty) return (google, googleId);
    final isbn13 = Isbn.toIsbn13(book.isbn);
    if (isbn13 != null) return (isbn, isbn13);
    return null;
  }

  /// Normalizes an Open Library key (`/works/OL45804W`) to its last segment
  /// (`OL45804W`). Returns `null` for a blank key.
  static String? normalizeOpenLibraryKey(String? key) {
    if (key == null) return null;
    final segments = key.split('/').where((s) => s.trim().isNotEmpty);
    if (segments.isEmpty) return null;
    return segments.last.trim();
  }

  /// Open Library work id (`OL45804W`) of [book], or `null` when the book was
  /// not keyed by an Open Library work (ISBN or manual entries).
  static String? workIdOf(LibraryBook book) =>
      workIdOfKey(source: book.source, sourceId: book.sourceId);

  /// Open Library work id (`OL45804W`) for the `(source, sourceId)` pair of a
  /// library book, or `null` when it is not an Open Library work.
  static String? workIdOfKey({
    required String source,
    required String sourceId,
  }) {
    if (source != openLibrary) return null;
    final normalized = normalizeOpenLibraryKey(sourceId);
    if (normalized == null) return null;
    return _workIdPattern.hasMatch(normalized) ? normalized : null;
  }

  static final RegExp _workIdPattern = RegExp(r'^OL\d+W$');
}

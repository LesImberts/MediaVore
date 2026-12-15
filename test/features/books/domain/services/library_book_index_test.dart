import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_sources.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/domain/services/library_book_index.dart';

LibraryBook _entry({
  required int id,
  required String source,
  required String sourceId,
  String? isbn13,
  DateTime? addedAt,
}) => LibraryBook(
  id: id,
  source: source,
  sourceId: sourceId,
  isbn13: isbn13,
  title: 'Dune',
  status: BookStatus.toRead,
  currentPage: 0,
  addedAt: addedAt ?? DateTime(2026),
  updatedAt: DateTime(2026),
);

void main() {
  group('LibraryBookIndex', () {
    test('should find an entry by (source, sourceId)', () {
      final index = LibraryBookIndex.from([
        _entry(id: 1, source: BookSources.openLibrary, sourceId: 'OL1W'),
      ]);

      expect(index.byKey(BookSources.openLibrary, 'OL1W')!.id, 1);
      expect(index.byKey(BookSources.openLibrary, 'OL2W'), isNull);
    });

    test('should match a book by its normalized ISBN across sources', () {
      final index = LibraryBookIndex.from([
        _entry(
          id: 1,
          source: BookSources.google,
          sourceId: 'vol-1',
          isbn13: '9780441172719',
        ),
      ]);

      // ISBN-10 normalizes to the stored ISBN-13.
      const book = Book(title: 'Dune', isbn: '0441172717');
      expect(index.lookup(book)!.id, 1);
      expect(index.byIsbn('9780441172719')!.id, 1);
      expect(index.contains(book), isTrue);
    });

    test('should prefer the key over the ISBN when both match', () {
      final index = LibraryBookIndex.from([
        _entry(id: 1, source: BookSources.openLibrary, sourceId: 'OL1W'),
        _entry(
          id: 2,
          source: BookSources.isbn,
          sourceId: '9780441172719',
          isbn13: '9780441172719',
        ),
      ]);

      const book = Book(
        openLibraryKey: '/works/OL1W',
        isbn: '9780441172719',
        title: 'Dune',
      );
      expect(index.lookup(book)!.id, 1);
    });

    test('should pick the oldest entry when duplicates share an ISBN', () {
      final index = LibraryBookIndex.from([
        _entry(
          id: 2,
          source: BookSources.google,
          sourceId: 'vol-2',
          isbn13: '9780441172719',
          addedAt: DateTime(2026),
        ),
        _entry(
          id: 1,
          source: BookSources.openLibrary,
          sourceId: 'OL1W',
          isbn13: '9780441172719',
          addedAt: DateTime(2025),
        ),
      ]);

      expect(index.byIsbn('9780441172719')!.id, 1);
    });

    test('should pick the lowest id when duplicates were added together', () {
      final index = LibraryBookIndex.from([
        for (final id in [2, 1, 3])
          _entry(
            id: id,
            source: BookSources.google,
            sourceId: 'vol-$id',
            isbn13: '9780441172719',
          ),
      ]);

      expect(index.byIsbn('9780441172719')!.id, 1);
    });

    test('should ignore invalid ISBNs', () {
      final index = LibraryBookIndex.from([
        _entry(id: 1, source: BookSources.openLibrary, sourceId: 'OL1W'),
      ]);

      const book = Book(title: 'No key', isbn: '123');
      expect(index.lookup(book), isNull);
      expect(index.contains(book), isFalse);
    });

    test('should be empty and miss everything', () {
      final index = LibraryBookIndex.from(const []);

      expect(index.byKey('a', 'b'), isNull);
      expect(
        index.lookup(const Book(title: 'Dune', openLibraryKey: '/works/OL1W')),
        isNull,
      );
      expect(
        index.contains(
          const Book(title: 'Dune', openLibraryKey: '/works/OL1W'),
        ),
        isFalse,
      );
    });
  });
}

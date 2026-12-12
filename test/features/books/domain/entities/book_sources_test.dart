import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_sources.dart';

void main() {
  group('BookSources.keyOf', () {
    test('should prefer the normalized Open Library key', () {
      const book = Book(
        title: 'Dune',
        openLibraryKey: '/works/OL893415W',
        isbn: '0441172717',
      );
      expect(BookSources.keyOf(book), (BookSources.openLibrary, 'OL893415W'));
    });

    test('should fall back to the ISBN-13', () {
      const book = Book(title: 'Dune', isbn: '0441172717');
      expect(BookSources.keyOf(book), (BookSources.isbn, '9780441172719'));
    });

    test('should prefer the Google Books id over the ISBN', () {
      const book = Book(
        title: 'Dune',
        googleBooksId: 'zyTCAlFPjgYC',
        isbn: '0441172717',
      );
      expect(BookSources.keyOf(book), (BookSources.google, 'zyTCAlFPjgYC'));
    });

    test('should return null without key nor valid ISBN', () {
      expect(BookSources.keyOf(const Book(title: 'x', isbn: '123')), isNull);
    });
  });
}

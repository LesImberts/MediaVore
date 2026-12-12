import 'package:equatable/equatable.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_sources.dart';

/// A book a film or series is adapted from, as shown on the media page.
///
/// [inLibrary] is `true` when the link comes from a book of the user's
/// library; otherwise it was found by Wikidata.
class SourceBookLink extends Equatable {
  const SourceBookLink({
    required this.source,
    required this.sourceId,
    required this.title,
    this.isbn13,
    this.year,
    this.inLibrary = false,
  });

  final String source;
  final String sourceId;
  final String title;
  final String? isbn13;
  final int? year;
  final bool inLibrary;

  /// Minimal remote metadata for a book Wikidata knows but the library does
  /// not, enough for `BookDetailPage` to display and add it.
  Book toBook() => Book(
    openLibraryKey: source == BookSources.openLibrary ? sourceId : null,
    googleBooksId: source == BookSources.google ? sourceId : null,
    isbn: isbn13 ?? (source == BookSources.isbn ? sourceId : null),
    title: title,
    publishYear: year,
  );

  @override
  List<Object?> get props => [source, sourceId, title, isbn13, year, inLibrary];
}

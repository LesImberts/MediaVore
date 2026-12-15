import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_sources.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/domain/repositories/book_library_repository.dart';
import 'package:mediavore/features/books/domain/repositories/book_repository.dart';
import 'package:mediavore/features/books/domain/services/book_search_rules.dart';
import 'package:mediavore/features/books/domain/services/isbn.dart';
import 'package:mediavore/features/books/domain/services/library_book_index.dart';
import 'package:mediavore/features/search/domain/entities/search_filters.dart';

/// Book results of the Discover search, queried next to TMDB.
///
/// A failure only sets [failed]: the TMDB results are not affected. A query
/// that is a valid ISBN is looked up directly. The library is followed live
/// so results can show their reading state and « hide seen » can drop read
/// books.
class BookSearchProvider extends ChangeNotifier {
  BookSearchProvider({
    required BookRepository repository,
    BookLibraryRepository? library,
    String? Function()? language,
  }) : _repository = repository,
       _language = language {
    if (library != null) {
      _librarySubscription = library.watchBooks().listen(
        _onLibrary,
        onError: (Object error) =>
            debugPrint('BookSearchProvider: library stream failed: $error'),
      );
    }
  }

  final BookRepository _repository;
  final String? Function()? _language;
  StreamSubscription<List<LibraryBook>>? _librarySubscription;

  List<Book> _results = const [];
  LibraryBookIndex _library = LibraryBookIndex.from(const []);
  String _query = '';
  bool _isLoading = false;
  bool _failed = false;
  int _generation = 0;

  /// Grouped results of the last completed search.
  List<Book> get results => _results;

  /// Trimmed query of the last search.
  String get query => _query;

  bool get isLoading => _isLoading;

  /// Whether the last search failed (offline, server error…).
  bool get failed => _failed;

  /// Library entry of [book], if it was added (by key or by ISBN).
  LibraryBook? libraryEntry(Book book) => _library.lookup(book);

  /// Reading status of [book] in the library, `null` when not added.
  BookStatus? statusOf(Book book) => libraryEntry(book)?.status;

  /// Results to show under [filters]: none when they exclude books.
  List<Book> visible(SearchFilters filters) {
    if (!BookSearchRules.allowsBooks(filters)) return const [];
    return BookSearchRules.applyFilters(_results, filters, statusOf: statusOf);
  }

  /// Searches [query]. The same query is not sent again while it is loading
  /// or once it succeeded, unless [force] is set (pull to refresh, retry).
  Future<void> search(String query, {bool force = false}) async {
    final trimmed = query.trim();
    if (trimmed == _query && !force && !_failed) return;

    final generation = ++_generation;
    // Results of another query must not show under this one while it loads.
    if (trimmed != _query) _results = const [];
    _query = trimmed;
    if (trimmed.isEmpty) {
      _results = const [];
      _isLoading = false;
      _failed = false;
      notifyListeners();
      return;
    }

    _isLoading = true;
    _failed = false;
    notifyListeners();

    List<Book> found;
    var failed = false;
    try {
      final isbn = Isbn.toIsbn13(trimmed);
      if (isbn != null) {
        final book = await _repository.fetchBookByIsbn(isbn);
        found = book == null ? const [] : [book];
      } else {
        found = BookSearchRules.groupEditions(
          await _repository.searchBooks(trimmed, language: _language?.call()),
        );
      }
      // A book without key could not be opened nor added.
      found = [
        for (final book in found)
          if (BookSources.keyOf(book) != null) book,
      ];
    } on AppException catch (e) {
      debugPrint('BookSearchProvider: search failed: $e');
      found = const [];
      failed = true;
    }

    // A newer search started meanwhile: its result wins.
    if (generation != _generation) return;
    _results = found;
    _failed = failed;
    _isLoading = false;
    notifyListeners();
  }

  void _onLibrary(List<LibraryBook> books) {
    _library = LibraryBookIndex.from(books);
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_librarySubscription?.cancel());
    super.dispose();
  }
}

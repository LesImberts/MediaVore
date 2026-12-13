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
  List<Book> _trending = const [];
  Map<String, LibraryBook> _library = const {};
  String _query = '';
  bool _isLoading = false;
  bool _failed = false;
  bool _trendingLoading = false;
  bool _trendingFailed = false;
  bool _trendingLoaded = false;
  int _generation = 0;
  int _trendingGeneration = 0;
  bool _disposed = false;

  /// Grouped results of the last completed search.
  List<Book> get results => _results;

  /// Grouped books trending this week, loaded once by [loadTrending].
  List<Book> get trending => _trending;

  /// Trimmed query of the last search.
  String get query => _query;

  bool get isLoading => _isLoading;

  /// Whether the last search failed (offline, server error…).
  bool get failed => _failed;

  bool get isTrendingLoading => _trendingLoading;

  /// Whether [loadTrending] failed; the next call retries.
  bool get trendingFailed => _trendingFailed;

  /// Library entry of [book], if it was added.
  LibraryBook? libraryEntry(Book book) {
    final key = BookSources.keyOf(book);
    return key == null ? null : _library[_libraryKey(key.$1, key.$2)];
  }

  /// Reading status of [book] in the library, `null` when not added.
  BookStatus? statusOf(Book book) => libraryEntry(book)?.status;

  /// Results to show under [filters]: none when they exclude books.
  List<Book> visible(SearchFilters filters) => _visibleFrom(_results, filters);

  /// Trending results to show under [filters], with the same rules as
  /// [visible] (« hide seen » also drops read books).
  List<Book> visibleTrending(SearchFilters filters) =>
      _visibleFrom(_trending, filters);

  List<Book> _visibleFrom(List<Book> books, SearchFilters filters) {
    if (!BookSearchRules.allowsBooks(filters)) return const [];
    return BookSearchRules.applyFilters(books, filters, statusOf: statusOf);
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

  /// Loads the books trending on Open Library this week, once. The network is
  /// not asked again while a load runs, nor after a success unless [force]
  /// (pull to refresh, retry); a failure is retried by the next call.
  /// Editions are grouped and keyless books dropped, like [search]. A failure
  /// only sets [trendingFailed]: the search results are not affected.
  Future<void> loadTrending({bool force = false}) async {
    if (_trendingLoading || (!force && _trendingLoaded)) return;

    final generation = ++_trendingGeneration;
    _trendingLoading = true;
    _trendingFailed = false;
    if (!_disposed) notifyListeners();

    List<Book> found;
    var failed = false;
    try {
      found = BookSearchRules.groupEditions(
        await _repository.fetchTrendingBooks(),
      );
      // A book without key could not be opened nor added.
      found = [
        for (final book in found)
          if (BookSources.keyOf(book) != null) book,
      ];
    } on AppException catch (e) {
      debugPrint('BookSearchProvider: trending failed: $e');
      found = const [];
      failed = true;
    }

    // A newer load started meanwhile: its result wins.
    if (generation != _trendingGeneration) return;
    _trending = found;
    _trendingFailed = failed;
    _trendingLoaded = !failed;
    _trendingLoading = false;
    if (!_disposed) notifyListeners();
  }

  void _onLibrary(List<LibraryBook> books) {
    _library = {for (final b in books) _libraryKey(b.source, b.sourceId): b};
    notifyListeners();
  }

  static String _libraryKey(String source, String sourceId) =>
      '$source\u0000$sourceId';

  @override
  void dispose() {
    _disposed = true;
    unawaited(_librarySubscription?.cancel());
    super.dispose();
  }
}

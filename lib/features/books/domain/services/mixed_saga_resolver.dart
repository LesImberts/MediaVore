import 'package:equatable/equatable.dart';
import 'package:injectable/injectable.dart';
import 'package:mediavore/core/domain/entities/media_details.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/features/books/domain/entities/adaptation_link.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/domain/repositories/adaptation_repository.dart';
import 'package:mediavore/features/books/domain/repositories/book_library_repository.dart';
import 'package:mediavore/features/books/domain/services/series_name.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';

/// A saga mixing the book cycle of the library and the TMDB film collection
/// linked to it, for the detail pages.
class MixedSaga extends Equatable {
  const MixedSaga({
    required this.name,
    required this.books,
    required this.films,
    this.collectionName,
    this.seriesName,
  });

  /// « Saga · {name} »: the TMDB collection name when there is one, else the
  /// cycle name.
  final String name;
  final List<LibraryBook> books;
  final List<MediaItem> films;
  final String? collectionName;
  final String? seriesName;

  @override
  List<Object?> get props => [name, books, films, collectionName, seriesName];
}

/// Resolves the mixed book/film sagas shown on the book and film detail
/// pages.
///
/// Everything reads from local data only: manual links and the Wikidata
/// cache (`onlyCached: true`) — never a network request in the resolver
/// itself. `getMediaDetails` may hit the network for the collection, but its
/// failures stay silent so a saga keeps its books.
@LazySingleton()
class MixedSagaResolver {
  MixedSagaResolver({
    required BookLibraryRepository libraryRepository,
    required AdaptationRepository adaptationRepository,
    required MediaRepository mediaRepository,
  }) : _library = libraryRepository,
       _adaptations = adaptationRepository,
       _media = mediaRepository;

  final BookLibraryRepository _library;
  final AdaptationRepository _adaptations;
  final MediaRepository _media;

  /// The saga of [book], or `null` when the book has no series.
  ///
  /// [MixedSaga.books] are the library books of the same normalized cycle,
  /// sorted by `seriesPosition` (null last), then `firstPublishYear`, then
  /// title. [MixedSaga.films] are the films of the TMDB collection that has
  /// the most films linked to the cycle (tie broken by the smallest
  /// `collectionId`), or the empty list when none is known.
  Future<MixedSaga?> forBook(LibraryBook book) async {
    final series = book.seriesName?.trim() ?? '';
    if (series.isEmpty) return null;

    final books = await cycleBooksOf(book);
    if (books.isEmpty) return null;

    final (collectionName, films) = await _filmsOf(books);
    return MixedSaga(
      name: collectionName ?? series,
      books: books,
      films: films,
      collectionName: collectionName,
      seriesName: series,
    );
  }

  /// Library books linked to a film of [collection] (manual link or Wikidata
  /// cache only), expanded to their whole cycle. A linked book without a
  /// cycle is included alone. Same sort as [forBook].
  Future<List<LibraryBook>> booksForCollection(
    List<MediaItem> collection,
  ) async {
    final ids = {for (final item in collection) item.id};
    final linked = <LibraryBook>[];
    for (final book in await _library.getBooks()) {
      final List<AdaptationLink> links;
      try {
        links = await _adaptations.adaptationsOfBook(book, onlyCached: true);
      } catch (_) {
        continue; // One unreadable book never hides the rest of the saga.
      }
      final linksMovie = links.any(
        (link) => link.type == MediaType.movie && ids.contains(link.tmdbId),
      );
      if (linksMovie) linked.add(book);
    }

    final result = <LibraryBook>[];
    final seen = <int>{};
    for (final book in linked) {
      final hasSeries = (book.seriesName?.trim().isEmpty ?? true) == false;
      final cycle = hasSeries ? await cycleBooksOf(book) : <LibraryBook>[book];
      for (final member in cycle) {
        if (seen.add(member.id)) result.add(member);
      }
    }
    result.sort(_compareBooks);
    return result;
  }

  /// Books of the same normalized cycle as [book], sorted for the saga.
  Future<List<LibraryBook>> cycleBooksOf(LibraryBook book) async {
    final series = SeriesName.normalize(book.seriesName ?? '');
    final cycle = [
      for (final candidate in await _library.getBooks())
        if (SeriesName.normalize(candidate.seriesName ?? '') == series)
          candidate,
    ]..sort(_compareBooks);
    return cycle;
  }

  /// Picks the TMDB collection of the cycle. Returns `(name, films)` or
  /// `(null, [])` when no collection is known; failures stay silent.
  Future<(String?, List<MediaItem>)> _filmsOf(List<LibraryBook> books) async {
    final linkedIds = <int>{};
    for (final book in books) {
      final List<AdaptationLink> links;
      try {
        links = await _adaptations.adaptationsOfBook(book, onlyCached: true);
      } catch (_) {
        continue;
      }
      for (final link in links) {
        if (link.type == MediaType.movie) linkedIds.add(link.tmdbId);
      }
    }
    if (linkedIds.isEmpty) return (null, const <MediaItem>[]);

    // One candidate per collection id, counting the linked films it holds.
    // The collection id and name come from the linked film itself: the parts
    // of a TMDB collection carry no `belongs_to_collection`.
    final candidates = <int, _CollectionCandidate>{};
    final resolved = <int>{};
    for (final id in linkedIds) {
      if (resolved.contains(id)) continue;
      final MediaDetails details;
      try {
        details = await _media.getMediaDetails(id);
      } catch (_) {
        continue; // Offline or server error: keep the books-only saga.
      }
      final collectionId = details.item.collectionId;
      final films = details.collection ?? const <MediaItem>[];
      if (collectionId == null || films.isEmpty) continue;
      final partIds = {for (final film in films) film.id};
      // Other linked films of this collection need no second lookup.
      resolved.addAll(partIds);
      candidates[collectionId] = _CollectionCandidate(
        name: details.item.collectionName,
        films: films,
        linked: linkedIds.where(partIds.contains).length,
      );
    }
    if (candidates.isEmpty) return (null, const <MediaItem>[]);

    final best = candidates.entries.reduce((a, b) {
      if (a.value.linked != b.value.linked) {
        return a.value.linked > b.value.linked ? a : b;
      }
      return a.key < b.key ? a : b;
    });
    return (best.value.name, best.value.films);
  }

  static int _compareBooks(LibraryBook a, LibraryBook b) {
    final positionA = a.seriesPosition;
    final positionB = b.seriesPosition;
    if (positionA != positionB) {
      if (positionA == null) return 1;
      if (positionB == null) return -1;
      final byPosition = positionA.compareTo(positionB);
      if (byPosition != 0) return byPosition;
    }
    final yearA = a.firstPublishYear;
    final yearB = b.firstPublishYear;
    if (yearA != yearB) {
      if (yearA == null) return 1;
      if (yearB == null) return -1;
      final byYear = yearA.compareTo(yearB);
      if (byYear != 0) return byYear;
    }
    return a.title.compareTo(b.title);
  }
}

/// Collection candidate of a cycle, with the number of linked films it holds.
class _CollectionCandidate {
  const _CollectionCandidate({
    required this.name,
    required this.films,
    required this.linked,
  });

  final String? name;
  final List<MediaItem> films;
  final int linked;
}

import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/domain/entities/seen_item.dart';
import 'package:mediavore/core/utils/interleave_deck.dart';
import 'package:mediavore/core/utils/saga_sort.dart';
import 'package:mediavore/core/widgets/media_kind.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_sources.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/domain/repositories/book_library_repository.dart';
import 'package:mediavore/features/books/domain/repositories/book_repository.dart';
import 'package:mediavore/features/books/domain/services/book_suggestion_seeds.dart';
import 'package:mediavore/features/books/domain/services/library_book_index.dart';
import 'package:mediavore/features/media_details/data/models/swipe_decision_model.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';

/// Represents a candidate presented on the Swiper screen.
/// Can be a standalone movie, an entire saga/collection, or a book.
class SwipeCardCandidate {
  final MediaItem item;
  final int? collectionId;
  final String? collectionName;
  final List<MediaItem> sagaItems;

  /// Remote book metadata, when this card is a book. [item] then only carries
  /// the title for the legacy card plumbing.
  final Book? book;

  const SwipeCardCandidate({
    required this.item,
    this.collectionId,
    this.collectionName,
    this.sagaItems = const [],
    this.book,
  });

  /// Book card; [item] holds a placeholder so the card keeps one type.
  factory SwipeCardCandidate.forBook(Book book) => SwipeCardCandidate(
    item: MediaItem(
      id: 0,
      title: book.title,
      overview: book.description ?? '',
      releaseDate: book.publishYear?.toString() ?? '',
    ),
    book: book,
  );

  bool get isSaga => collectionId != null && sagaItems.isNotEmpty;

  bool get isBook => book != null;

  String get title => book?.title ?? item.title;
}

/// Result of an undo operation.
class UndoResult {
  final SwipeCardCandidate restoredCandidate;
  final String decision;
  final String? targetList;

  const UndoResult({
    required this.restoredCandidate,
    required this.decision,
    this.targetList,
  });
}

class SwiperProvider extends ChangeNotifier {
  final MediaRepository repository;
  LibraryProvider? libraryProvider;
  SearchProvider? searchProvider;
  BookRepository? bookRepository;
  BookLibraryRepository? bookLibraryRepository;

  SwiperProvider(
    this.repository, {
    this.libraryProvider,
    this.searchProvider,
    this.bookRepository,
    this.bookLibraryRepository,
  });

  final List<SwipeCardCandidate> _candidates = [];
  final List<
    ({
      SwipeCardCandidate candidate,
      Set<String> markedSeenKeys,
      Set<String> addedKeys,
    })
  >
  _historyStack = [];
  Future<void>? _pendingMutation;

  bool _isLoading = false;
  bool _isFetchingMore = false;
  bool _hasMoreMovies = true;
  bool _hasMoreTv = true;
  int _currentMoviePage = 1;
  int _currentTvPage = 1;

  /// Last discover page the deck draws from.
  static const int _maxPages = 50;

  /// Items of the fetched movie discover pages not examined yet: a page can
  /// hold more titles than the deck needs, the rest is kept for the next load.
  final Queue<MediaItem> _pendingMovies = Queue();

  /// Items of the fetched TV discover pages not examined yet.
  final Queue<MediaItem> _pendingTv = Queue();

  /// In "All", whether the next media card comes from a series, so the deck
  /// alternates one movie and one series.
  bool _nextFromTv = false;

  /// Fetched book suggestions not shown yet.
  final Queue<Book> _pendingBooks = Queue();
  bool _hasMoreBooks = true;
  int _mediaSinceBook = 0;
  List<LibraryBook> _libraryBooks = const [];
  final Set<String> _libraryBookKeys = {};
  LibraryBookIndex _libraryIndex = LibraryBookIndex.from(const []);
  final Set<String> _decidedBookKeys = {};

  MediaKind? _filter;

  int _sessionAddedCount = 0;
  int _sessionSeenCount = 0;
  int _sessionDiscardedCount = 0;

  /// Media decided during this deck session, keyed "id:type".
  final Set<String> _decidedKeys = {};
  final Set<int> _seenSagaCollectionIds = {};

  // External filters passed during refresh/load, keyed "id:type".
  Set<String> _existingListKeys = {};
  Set<String> _seenKeys = {};

  /// Typed key of a media item: the same "id:type" format the library lists
  /// and the seen status use.
  static String _key(int id, MediaType type) => '$id:${type.name}';

  /// Parses a stored media type name back to a [MediaType], falling back to
  /// movie for unknown values. Only movies and series are swiped and legacy
  /// rows carry no type, so movie is the safe default.
  static MediaType _typeFromName(String? name) =>
      MediaType.values.asNameMap()[name] ?? MediaType.movie;

  SearchFilters _filters = const SearchFilters();
  int _loadGeneration = 0;
  Future<void>? _pastDecisionsLoad;

  List<SwipeCardCandidate> get candidates => List.unmodifiable(_candidates);
  SwipeCardCandidate? get currentCandidate =>
      _candidates.isNotEmpty ? _candidates.first : null;

  SearchFilters get filters => _filters;

  /// Kind of title the deck shows; `null` shows movies, series and books.
  MediaKind? get filter => _filter;

  bool get isLoading => _isLoading;
  bool get hasMore {
    final canOfferBooks = bookRepository != null;
    if (_filter == MediaKind.book) {
      return canOfferBooks && (_hasMoreBooks || _pendingBooks.isNotEmpty);
    }
    return _hasMediaLeft ||
        (_filter == null &&
            canOfferBooks &&
            (_hasMoreBooks || _pendingBooks.isNotEmpty));
  }

  /// Whether a movie or series page can still feed the deck.
  bool get _hasMediaLeft => switch (_filter) {
    MediaKind.movie => _hasMoreMovies || _pendingMovies.isNotEmpty,
    MediaKind.series => _hasMoreTv || _pendingTv.isNotEmpty,
    _ =>
      (_hasMoreMovies || _pendingMovies.isNotEmpty) ||
          (_hasMoreTv || _pendingTv.isNotEmpty),
  };

  bool get canUndo => _historyStack.isNotEmpty;

  int get sessionAddedCount => _sessionAddedCount;
  int get sessionSeenCount => _sessionSeenCount;
  int get sessionDiscardedCount => _sessionDiscardedCount;

  /// Initializes the swiper and preloads the first candidate cards.
  Future<void> init({
    Set<String> existingListKeys = const {},
    Set<String> seenKeys = const {},
    SearchFilters? filters,
    MediaKind? filter,
  }) async {
    _existingListKeys = Set.from(existingListKeys);
    _seenKeys = Set.from(seenKeys);
    if (filters != null) {
      _filters = filters;
    }
    _filter = filter;

    _loadGeneration++;
    final generation = _loadGeneration;
    _isFetchingMore = false;
    _isLoading = true;
    notifyListeners();

    try {
      final decisions = _loadPastDecisions();
      _pastDecisionsLoad = decisions;
      await decisions;
      if (generation != _loadGeneration) return;

      _candidates.clear();
      _historyStack.clear();
      _sessionAddedCount = 0;
      _sessionSeenCount = 0;
      _sessionDiscardedCount = 0;
      _currentMoviePage = 1;
      _currentTvPage = 1;
      _hasMoreMovies = true;
      _hasMoreTv = true;
      _nextFromTv = false;
      _pendingMovies.clear();
      _pendingTv.clear();
      _pendingBooks.clear();
      _hasMoreBooks = true;
      _mediaSinceBook = 0;

      await _loadCandidatesUntilThreshold();
    } finally {
      if (generation == _loadGeneration) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Loads the decisions persisted by earlier sessions. Never aborted by a
  /// newer load generation: a deck built by [setFilters] while [init] is
  /// still running must exclude them too.
  Future<void> _loadPastDecisions() async {
    final pastDecisions = await repository.getSwipeDecisions();
    _decidedKeys.clear();
    _seenSagaCollectionIds.clear();
    _decidedBookKeys.clear();
    for (final d in pastDecisions) {
      if (d.mediaType == 'book') {
        final key = _decisionBookKey(d);
        if (key != null) _decidedBookKeys.add(key);
      } else {
        // Use the stored type as-is: parsing it could throw on a value the
        // deck never wrote, and an unknown type must not hide a title.
        _decidedKeys.add('${d.tmdbId}:${d.mediaType}');
      }
      if (d.collectionId != null) {
        _seenSagaCollectionIds.add(d.collectionId!);
      }
    }

    final library = bookLibraryRepository;
    if (library != null) {
      try {
        _libraryBooks = await library.getBooks();
      } catch (_) {
        _libraryBooks = const [];
      }
      _libraryBookKeys
        ..clear()
        ..addAll(_libraryBooks.map(_libraryBookKey).whereType<String>());
      _libraryIndex = LibraryBookIndex.from(_libraryBooks);
    }
  }

  static String? _decisionBookKey(SwipeDecisionModel decision) {
    if (decision.mediaType != 'book') return null;
    final source = decision.source;
    final sourceId = decision.sourceId;
    if (source == null || sourceId == null) return null;
    return '$source:$sourceId';
  }

  static String? _libraryBookKey(LibraryBook book) =>
      '${book.source}:${book.sourceId}';

  static String? _bookKey(Book book) {
    final key = BookSources.keyOf(book);
    return key == null ? null : '${key.$1}:${key.$2}';
  }

  /// Applies new discovery [newFilters] and reloads the deck from page 1,
  /// preserving session decisions and undo history.
  Future<void> setFilters(SearchFilters newFilters) async {
    if (_filters == newFilters) return;
    _filters = newFilters;
    _loadGeneration++;
    final generation = _loadGeneration;

    _candidates.clear();
    _pendingMovies.clear();
    _pendingTv.clear();
    _currentMoviePage = 1;
    _currentTvPage = 1;
    _hasMoreMovies = true;
    _hasMoreTv = true;
    _nextFromTv = false;
    _isFetchingMore = false;
    _isLoading = true;
    notifyListeners();

    try {
      final pendingDecisions = _pastDecisionsLoad;
      if (pendingDecisions != null) {
        try {
          await pendingDecisions;
        } catch (_) {
          // init reports the failure; build the deck with what is known.
        }
        if (generation != _loadGeneration) return;
      }
      await _loadCandidatesUntilThreshold();
    } finally {
      if (generation == _loadGeneration) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Shows only [kind] of title (`null`: movies, series and books) and
  /// reloads the deck, preserving session decisions and undo history.
  Future<void> setFilter(MediaKind? kind) async {
    if (_filter == kind) return;
    _filter = kind;
    _loadGeneration++;
    final generation = _loadGeneration;

    _candidates.clear();
    _pendingMovies.clear();
    _pendingTv.clear();
    _currentMoviePage = 1;
    _currentTvPage = 1;
    _hasMoreMovies = true;
    _hasMoreTv = true;
    _nextFromTv = false;
    _hasMoreBooks = true;
    _mediaSinceBook = 0;
    _isFetchingMore = false;
    _isLoading = true;
    notifyListeners();

    try {
      final pendingDecisions = _pastDecisionsLoad;
      if (pendingDecisions != null) {
        try {
          await pendingDecisions;
        } catch (_) {
          // init reports the failure; build the deck with what is known.
        }
        if (generation != _loadGeneration) return;
      }
      await _loadCandidatesUntilThreshold();
    } finally {
      if (generation == _loadGeneration) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  void updateFilters({Set<String>? existingListKeys, Set<String>? seenKeys}) {
    if (existingListKeys != null) {
      _existingListKeys = Set.from(existingListKeys);
    }
    if (seenKeys != null) _seenKeys = Set.from(seenKeys);

    // Prune any candidates that now match the updated filters
    _candidates.removeWhere(
      (c) =>
          _decidedKeys.contains(_key(c.item.id, c.item.mediaType)) ||
          _existingListKeys.contains(_key(c.item.id, c.item.mediaType)) ||
          _seenKeys.contains(_key(c.item.id, c.item.mediaType)),
    );
    notifyListeners();
  }

  Future<T> _enqueueMutation<T>(Future<T> Function() action) {
    final prev = _pendingMutation;
    final Future<T> next = prev == null ? action() : prev.then((_) => action());
    late final Future<void> tracked;
    tracked = next.then<void>((_) {}, onError: (_) {}).whenComplete(() {
      if (identical(_pendingMutation, tracked)) {
        _pendingMutation = null;
      }
    });
    _pendingMutation = tracked;
    return next;
  }

  /// Swipes right (Accept / Add to list).
  Future<void> swipeRight(String targetList) async {
    if (_candidates.isEmpty) return;

    final candidate = _candidates.removeAt(0);
    final addedKeys = <String>{};
    _historyStack.add((
      candidate: candidate,
      markedSeenKeys: const {},
      addedKeys: addedKeys,
    ));
    final now = DateTime.now();

    if (candidate.isBook) {
      final book = candidate.book!;
      final key = BookSources.keyOf(book);
      if (key != null) {
        final bookKey = '${key.$1}:${key.$2}';
        _libraryBookKeys.add(bookKey);
        _decidedBookKeys.add(bookKey);
      }
      _sessionAddedCount++;
      notifyListeners();
      _checkPrefetch();

      await _enqueueMutation(() async {
        final library = bookLibraryRepository;
        if (library != null) {
          await library.addBook(
            book,
            source: key?.$1,
            sourceId: key?.$2,
            status: BookStatus.toRead,
          );
        }
        await repository.recordSwipeDecision(
          SwipeDecisionModel(
            tmdbId: 0,
            mediaType: 'book',
            title: book.title,
            posterPath: book.coverUrl,
            decision: 'added',
            decidedAt: now,
            source: key?.$1,
            sourceId: key?.$2,
          ),
        );
      });
      return;
    }

    final toAdd = <MediaItem>[];
    final decisions = <SwipeDecisionModel>[];
    if (candidate.isSaga) {
      for (final movie in candidate.sagaItems) {
        if (!_existingListKeys.contains(_key(movie.id, movie.mediaType))) {
          toAdd.add(movie);
          addedKeys.add(_key(movie.id, movie.mediaType));
          _existingListKeys.add(_key(movie.id, movie.mediaType));
        }
        decisions.add(
          SwipeDecisionModel(
            tmdbId: movie.id,
            title: movie.title,
            posterPath: movie.posterPath,
            decision: 'added',
            decidedAt: now,
            targetList: targetList,
            collectionId: candidate.collectionId,
            collectionName: candidate.collectionName,
          ),
        );
        _decidedKeys.add(_key(movie.id, movie.mediaType));
      }
      if (candidate.collectionId != null) {
        _seenSagaCollectionIds.add(candidate.collectionId!);
      }
    } else {
      _existingListKeys.add(_key(candidate.item.id, candidate.item.mediaType));
      _decidedKeys.add(_key(candidate.item.id, candidate.item.mediaType));
      decisions.add(
        SwipeDecisionModel(
          tmdbId: candidate.item.id,
          title: candidate.item.title,
          posterPath: candidate.item.posterPath,
          decision: 'added',
          decidedAt: now,
          targetList: targetList,
          mediaType: candidate.item.mediaType.name,
        ),
      );
    }

    _sessionAddedCount++;
    notifyListeners();
    _checkPrefetch();

    await _enqueueMutation(() async {
      if (candidate.isSaga) {
        if (toAdd.isNotEmpty) {
          if (libraryProvider != null) {
            await libraryProvider!.addAllToList(toAdd, targetList);
          } else {
            for (final movie in toAdd) {
              await repository.addToList(movie, targetList);
            }
          }
        }
        await repository.recordSwipeDecisions(decisions);
      } else {
        if (libraryProvider != null) {
          await libraryProvider!.addToList(candidate.item, targetList);
        } else {
          await repository.addToList(candidate.item, targetList);
        }
        await repository.recordSwipeDecision(decisions.first);
      }
    });
  }

  /// Marks the current movie (or all unseen parts of a saga) as seen.
  Future<void> swipeSeen({DateTime? seenDate}) async {
    if (_candidates.isEmpty) return;
    // Books have no "seen" action: the card hides it.
    if (_candidates.first.isBook) return swipeLeft();

    final candidate = _candidates.removeAt(0);
    final now = DateTime.now();
    final effectiveSeenDate = seenDate ?? now;

    final movies = candidate.isSaga ? candidate.sagaItems : [candidate.item];
    final seenItemsToRecord = <SeenItem>[];
    final markedSeenKeys = <String>{};
    final decisions = <SwipeDecisionModel>[];

    for (final movie in movies) {
      final key = _key(movie.id, movie.mediaType);
      if (!_seenKeys.contains(key)) {
        // A series is marked as seen at its top level: no season, no episode.
        // Its runtime is one episode's, so the series-level record stores none
        // (like the detail page's series-level « Vu »); only movies keep it.
        seenItemsToRecord.add(
          SeenItem(
            tmdbId: movie.id,
            type: movie.mediaType,
            title: movie.title,
            posterPath: movie.posterPath,
            seenDate: effectiveSeenDate,
            runtime: movie.mediaType == MediaType.movie ? movie.runtime : null,
            genres: movie.genres,
          ),
        );
        markedSeenKeys.add(key);
        _seenKeys.add(key);
      }
      _decidedKeys.add(key);
      decisions.add(
        SwipeDecisionModel(
          tmdbId: movie.id,
          title: movie.title,
          posterPath: movie.posterPath,
          decision: 'seen',
          decidedAt: now,
          mediaType: movie.mediaType.name,
          collectionId: candidate.isSaga ? candidate.collectionId : null,
          collectionName: candidate.isSaga ? candidate.collectionName : null,
        ),
      );
    }

    if (candidate.isSaga && candidate.collectionId != null) {
      _seenSagaCollectionIds.add(candidate.collectionId!);
    }

    _historyStack.add((
      candidate: candidate,
      markedSeenKeys: markedSeenKeys,
      addedKeys: const {},
    ));
    _sessionSeenCount++;
    notifyListeners();
    _checkPrefetch();

    await _enqueueMutation(() async {
      if (seenItemsToRecord.length == 1) {
        if (searchProvider != null) {
          await searchProvider!.markAsSeen(seenItemsToRecord.first);
        } else {
          await repository.markAsSeen(seenItemsToRecord.first);
        }
      } else if (seenItemsToRecord.length > 1) {
        if (searchProvider != null) {
          await searchProvider!.markManyAsSeen(seenItemsToRecord);
        } else {
          await repository.markManyAsSeen(seenItemsToRecord);
        }
      }

      if (candidate.isSaga) {
        await repository.recordSwipeDecisions(decisions);
      } else {
        await repository.recordSwipeDecision(decisions.first);
      }
    });
  }

  /// Swipes left (Pass / Discard).
  Future<void> swipeLeft() async {
    if (_candidates.isEmpty) return;

    final candidate = _candidates.removeAt(0);
    _historyStack.add((
      candidate: candidate,
      markedSeenKeys: const {},
      addedKeys: const {},
    ));
    final now = DateTime.now();

    if (candidate.isBook) {
      final book = candidate.book!;
      final key = BookSources.keyOf(book);
      // A discarded book must not be proposed again: keep it out via
      // [_decidedBookKeys] just like [swipeRight] does.
      if (key != null) _decidedBookKeys.add('${key.$1}:${key.$2}');
      _sessionDiscardedCount++;
      notifyListeners();
      _checkPrefetch();

      await _enqueueMutation(() async {
        await repository.recordSwipeDecision(
          SwipeDecisionModel(
            tmdbId: 0,
            mediaType: 'book',
            title: book.title,
            posterPath: book.coverUrl,
            decision: 'discarded',
            decidedAt: now,
            source: key?.$1,
            sourceId: key?.$2,
          ),
        );
      });
      return;
    }

    final movies = candidate.isSaga ? candidate.sagaItems : [candidate.item];
    final decisions = <SwipeDecisionModel>[];
    for (final movie in movies) {
      _decidedKeys.add(_key(movie.id, movie.mediaType));
      decisions.add(
        SwipeDecisionModel(
          tmdbId: movie.id,
          title: movie.title,
          posterPath: movie.posterPath,
          decision: 'discarded',
          decidedAt: now,
          mediaType: movie.mediaType.name,
          collectionId: candidate.isSaga ? candidate.collectionId : null,
          collectionName: candidate.isSaga ? candidate.collectionName : null,
        ),
      );
    }
    if (candidate.isSaga && candidate.collectionId != null) {
      _seenSagaCollectionIds.add(candidate.collectionId!);
    }

    _sessionDiscardedCount++;
    notifyListeners();
    _checkPrefetch();

    await _enqueueMutation(() async {
      if (candidate.isSaga) {
        await repository.recordSwipeDecisions(decisions);
      } else {
        await repository.recordSwipeDecision(decisions.first);
      }
    });
  }

  /// Undoes the last swipe decision.
  Future<UndoResult?> undoLastDecision() async {
    if (_historyStack.isEmpty) return null;

    final lastEntry = _historyStack.removeLast();
    final lastCandidate = lastEntry.candidate;

    return _enqueueMutation(() async {
      final undone = await repository.undoLastSwipeDecision();

      if (undone != null) {
        if (undone.mediaType == 'book') {
          final source = undone.source;
          final sourceId = undone.sourceId;
          if (source != null && sourceId != null) {
            final key = '$source:$sourceId';
            _decidedBookKeys.remove(key);
            if (undone.decision == 'added') {
              _sessionAddedCount = max(0, _sessionAddedCount - 1);
              _libraryBookKeys.remove(key);
              final library = bookLibraryRepository;
              if (library != null) {
                final existing = await library.findBySource(source, sourceId);
                if (existing != null) await library.removeBook(existing.id);
              }
            } else {
              _sessionDiscardedCount = max(0, _sessionDiscardedCount - 1);
            }
          }
          _candidates.insert(0, lastCandidate);
          notifyListeners();
          return UndoResult(
            restoredCandidate: lastCandidate,
            decision: undone.decision,
            targetList: undone.targetList,
          );
        }

        final undoneType = _typeFromName(undone.mediaType);

        if (undone.decision == 'added') {
          _sessionAddedCount = max(0, _sessionAddedCount - 1);
          if (undone.targetList != null) {
            if (lastCandidate.isSaga) {
              for (final movie in lastCandidate.sagaItems) {
                // Every saga film was decided by this swipe, but only the
                // ones actually added (not already in the list) leave it.
                final movieKey = _key(movie.id, movie.mediaType);
                _decidedKeys.remove(movieKey);
                if (!lastEntry.addedKeys.contains(movieKey)) continue;
                if (libraryProvider != null) {
                  await libraryProvider!.removeFromList(
                    movie,
                    undone.targetList!,
                  );
                } else {
                  await repository.removeFromList(
                    movie.id,
                    movie.mediaType,
                    undone.targetList!,
                  );
                }
                _existingListKeys.remove(movieKey);
              }
            } else {
              if (libraryProvider != null) {
                await libraryProvider!.removeFromList(
                  lastCandidate.item,
                  undone.targetList!,
                );
              } else {
                await repository.removeFromList(
                  undone.tmdbId,
                  undoneType,
                  undone.targetList!,
                );
              }
              _existingListKeys.remove(_key(undone.tmdbId, undoneType));
              _decidedKeys.remove(_key(undone.tmdbId, undoneType));
            }
          }
        } else if (undone.decision == 'seen') {
          _sessionSeenCount = max(0, _sessionSeenCount - 1);
          if (lastCandidate.isSaga) {
            for (final movie in lastCandidate.sagaItems) {
              _decidedKeys.remove(_key(movie.id, movie.mediaType));
            }
          } else {
            _decidedKeys.remove(_key(undone.tmdbId, undoneType));
          }
          for (final seenKey in lastEntry.markedSeenKeys) {
            final id = int.parse(seenKey.split(':').first);
            final type = _typeFromName(seenKey.split(':').last);
            if (searchProvider != null) {
              await searchProvider!.removeFromSeen(id, type);
            } else {
              await repository.removeFromSeen(id, type);
            }
            _seenKeys.remove(seenKey);
          }
        } else {
          _sessionDiscardedCount = max(0, _sessionDiscardedCount - 1);
          if (lastCandidate.isSaga) {
            for (final movie in lastCandidate.sagaItems) {
              _decidedKeys.remove(_key(movie.id, movie.mediaType));
            }
          } else {
            _decidedKeys.remove(_key(undone.tmdbId, undoneType));
          }
        }

        // The saga stays in _seenSagaCollectionIds: its card is back in the
        // deck, so a later load must not propose it a second time.
        _candidates.insert(0, lastCandidate);
        notifyListeners();

        return UndoResult(
          restoredCandidate: lastCandidate,
          decision: undone.decision,
          targetList: undone.targetList,
        );
      }

      return null;
    });
  }

  void _checkPrefetch() {
    if (_candidates.length < 3 && !_isFetchingMore && hasMore) {
      unawaited(_loadCandidatesUntilThreshold());
    }
  }

  Future<void> _loadCandidatesUntilThreshold({int targetCount = 4}) async {
    if (_isFetchingMore || !hasMore) return;
    _isFetchingMore = true;
    final generation = _loadGeneration;
    final activeFilters = _filters;
    final kind = _filter;

    try {
      while (_candidates.length < targetCount) {
        if (generation != _loadGeneration) return;

        if (kind == MediaKind.book) {
          final bookCandidate = await _takeBookCandidate();
          if (generation != _loadGeneration) return;
          if (bookCandidate == null) break;
          _candidates.add(bookCandidate);
          continue;
        }

        // In "All", a book follows every three movies or series.
        if (kind == null && bookSlotDue(_mediaSinceBook)) {
          final bookCandidate = await _takeBookCandidate();
          if (generation != _loadGeneration) return;
          _mediaSinceBook = 0;
          if (bookCandidate != null) {
            _candidates.add(bookCandidate);
            continue;
          }
        }

        final item = await _takeNextMedia(activeFilters, generation);
        if (generation != _loadGeneration) return;
        if (item == null) {
          // Media is exhausted: keep filling the deck with books, if any.
          if (kind == null) {
            final bookCandidate = await _takeBookCandidate();
            if (generation != _loadGeneration) return;
            if (bookCandidate != null) {
              _candidates.add(bookCandidate);
              continue;
            }
          }
          break;
        }

        final itemKey = _key(item.id, item.mediaType);
        if (_decidedKeys.contains(itemKey)) continue;
        if (_existingListKeys.contains(itemKey)) continue;
        if (_seenKeys.contains(itemKey)) continue;
        if (_candidates.any(
          (c) => !c.isBook && _key(c.item.id, c.item.mediaType) == itemKey,
        )) {
          continue;
        }

        // Enrich with details to detect collections/sagas
        try {
          final details = await repository.getMediaDetails(
            item.id,
            type: item.mediaType,
          );
          if (generation != _loadGeneration) return;
          final collId = details.item.collectionId;
          final collName = details.item.collectionName;

          if (collId != null &&
              details.collection != null &&
              details.collection!.isNotEmpty) {
            if (_seenSagaCollectionIds.contains(collId)) continue;

            final sagaSorted = sortSagaByDate(details.collection!);
            _seenSagaCollectionIds.add(collId);

            _candidates.add(
              SwipeCardCandidate(
                item: details.item,
                collectionId: collId,
                collectionName: collName ?? details.item.title,
                sagaItems: sagaSorted,
              ),
            );
            if (kind == null) _mediaSinceBook++;
          } else {
            _candidates.add(SwipeCardCandidate(item: details.item));
            if (kind == null) _mediaSinceBook++;
          }
        } catch (_) {
          if (generation != _loadGeneration) return;
          _candidates.add(SwipeCardCandidate(item: item));
          if (kind == null) _mediaSinceBook++;
        }
      }
    } catch (_) {
      // In case of network errors, preserve existing candidates
    } finally {
      if (generation == _loadGeneration) {
        _isFetchingMore = false;
        notifyListeners();
      }
    }
  }

  /// Takes the next movie or series to examine, fetching the discover pages
  /// of the active kind(s) as needed. In "All", the returned item alternates
  /// between a movie and a series. Returns `null` once every media page is
  /// exhausted, or when [generation] is no longer the active load generation:
  /// a stale response must not feed a deck it no longer belongs to.
  Future<MediaItem?> _takeNextMedia(
    SearchFilters activeFilters,
    int generation,
  ) async {
    if (_filter != MediaKind.series &&
        _pendingMovies.isEmpty &&
        _hasMoreMovies) {
      final pageItems = await _fetchMediaPage(
        MediaType.movie,
        activeFilters,
        generation,
      );
      if (generation != _loadGeneration) return null;
      if (pageItems == null || pageItems.isEmpty) {
        _hasMoreMovies = false;
      } else {
        _pendingMovies.addAll(pageItems);
      }
    }
    if (_filter != MediaKind.movie && _pendingTv.isEmpty && _hasMoreTv) {
      final pageItems = await _fetchMediaPage(
        MediaType.tv,
        activeFilters,
        generation,
      );
      if (generation != _loadGeneration) return null;
      if (pageItems == null || pageItems.isEmpty) {
        _hasMoreTv = false;
      } else {
        _pendingTv.addAll(pageItems);
      }
    }
    if (generation != _loadGeneration) return null;

    // Alternate the queues in "All" so the deck mixes both kinds.
    _nextFromTv = !_nextFromTv;
    if (_nextFromTv && _pendingTv.isNotEmpty) {
      return _pendingTv.removeFirst();
    }
    if (_pendingMovies.isNotEmpty) {
      return _pendingMovies.removeFirst();
    }
    if (_pendingTv.isNotEmpty) {
      return _pendingTv.removeFirst();
    }
    return null;
  }

  /// Fetches the next discover page of [type]. Returns `null` when the deck
  /// reached [_maxPages], or when [generation] is no longer the active load
  /// generation — a filter change happened while the request was in flight.
  /// An empty page ends that type's deck.
  ///
  /// The page counter only advances once the request succeeded AND the load
  /// generation is still current: a failed or stale page is proposed again on
  /// the next load, instead of being silently skipped or polluting a newer
  /// deck.
  Future<List<MediaItem>?> _fetchMediaPage(
    MediaType type,
    SearchFilters activeFilters,
    int generation,
  ) async {
    final page = type == MediaType.tv ? _currentTvPage : _currentMoviePage;
    if (page > _maxPages) return null;
    final items = activeFilters.isEmpty
        ? await repository.discoverMedia(type: type, page: page)
        : await repository.discoverMedia(
            type: type,
            page: page,
            filters: activeFilters,
            genresMatchAny: true,
          );
    if (generation != _loadGeneration) return null;
    if (type == MediaType.tv) {
      _currentTvPage++;
    } else {
      _currentMoviePage++;
    }
    return items;
  }

  /// Takes the next book candidate: a fetched suggestion not in the library
  /// and not decided yet, or `null` when the book deck is exhausted.
  Future<SwipeCardCandidate?> _takeBookCandidate() async {
    if (bookRepository == null) return null;
    while (true) {
      if (_pendingBooks.isEmpty) {
        if (!_hasMoreBooks) return null;
        await _fetchBooks();
        if (_pendingBooks.isEmpty) return null;
      }
      final book = _pendingBooks.removeFirst();
      final key = _bookKey(book);
      if (key == null) continue;
      if (_decidedBookKeys.contains(key)) continue;
      if (_libraryBookKeys.contains(key) || _libraryIndex.contains(book)) {
        continue;
      }
      if (_candidates.any((c) => c.isBook && _bookKey(c.book!) == key)) {
        continue;
      }
      return SwipeCardCandidate.forBook(book);
    }
  }

  /// Fills [_pendingBooks] from the subjects and authors of the library, or
  /// from Open Library's trending works when the library gives no seed.
  Future<void> _fetchBooks() async {
    final repository = bookRepository;
    if (repository == null) {
      _hasMoreBooks = false;
      return;
    }
    final books = <Book>[];
    try {
      final seeds = bookSuggestionSeeds(_libraryBooks);
      for (final subject in seeds.subjects) {
        books.addAll(await repository.fetchSubjectBooks(subject));
      }
      for (final authorId in seeds.authorIds) {
        books.addAll(await repository.fetchAuthorWorks(authorId));
      }
      if (_isOfferable(books)) {
        _addFetchedBooks(books);
        return;
      }
      final trending = await repository.fetchTrendingBooks();
      _addFetchedBooks(trending);
    } catch (_) {
      // Open Library is optional: keep the media deck usable when it fails.
    } finally {
      if (_pendingBooks.isEmpty) _hasMoreBooks = false;
    }
  }

  /// Whether [book] can still join the deck: it has a key, is not decided,
  /// is not in the library (by key or by ISBN), is not already queued and is
  /// not shown already.
  bool _isBookNew(Book book) {
    final key = _bookKey(book);
    if (key == null) return false;
    if (_decidedBookKeys.contains(key)) return false;
    if (_libraryBookKeys.contains(key) || _libraryIndex.contains(book)) {
      return false;
    }
    if (_candidates.any((c) => c.isBook && _bookKey(c.book!) == key)) {
      return false;
    }
    return !_pendingBooks.any((b) => _bookKey(b) == key);
  }

  bool _isOfferable(Iterable<Book> books) => books.any(_isBookNew);

  void _addFetchedBooks(Iterable<Book> books) {
    for (final book in books) {
      if (_isBookNew(book)) _pendingBooks.add(book);
    }
  }
}

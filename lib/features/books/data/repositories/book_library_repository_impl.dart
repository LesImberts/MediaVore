import 'dart:async';

import 'package:injectable/injectable.dart';
import 'package:isar_community/isar.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/features/books/data/models/book_model.dart';
import 'package:mediavore/features/books/data/models/book_read_model.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_sources.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/domain/repositories/book_library_repository.dart';
import 'package:mediavore/features/books/domain/services/book_progress_rules.dart';
import 'package:mediavore/features/books/domain/services/isbn.dart';

/// Isar implementation of [BookLibraryRepository].
@LazySingleton(as: BookLibraryRepository)
class BookLibraryRepositoryImpl implements BookLibraryRepository {
  final Isar _isar;
  final DateTime Function() _now;

  BookLibraryRepositoryImpl(
    this._isar, {
    @ignoreParam DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  @override
  Future<LibraryBook> addBook(
    Book book, {
    String? source,
    String? sourceId,
    BookStatus status = BookStatus.toRead,
  }) async {
    final isbn13 = Isbn.toIsbn13(book.isbn);
    final (key, id) = _identify(book, source, sourceId);
    final bookId = await _isar.writeTxn(() async {
      final existing = await _isar.bookModels.getBySourceSourceId(key, id);
      if (existing != null) return existing.id;
      // Same ISBN under another source: keep the existing entry unchanged.
      if (isbn13 != null) {
        final byIsbn = await _isar.bookModels
            .where()
            .isbn13EqualTo(isbn13)
            .findAll();
        if (byIsbn.isNotEmpty) return byIsbn.reduce(_olderModel).id;
      }
      final now = _now();
      final pageCount = (book.pageCount ?? 0) > 0 ? book.pageCount : null;
      final model = BookModel()
        ..source = key
        ..sourceId = id
        ..isbn13 = isbn13
        ..title = book.title
        ..authors = List.of(book.authors)
        ..authorIds = book.authorKeys
            .map(BookSources.normalizeOpenLibraryKey)
            .whereType<String>()
            .toList()
        ..coverUrl = book.coverUrl
        ..firstPublishYear = book.publishYear
        ..pageCount = pageCount
        ..subjects = List.of(book.subjects)
        ..addedAt = now
        ..updatedAt = now;
      final change = BookProgressRules.applyStatus(
        status: BookStatus.toRead,
        currentPage: 0,
        pageCount: pageCount,
        target: status,
      );
      model
        ..status = change.status
        ..currentPage = change.currentPage;
      final newId = await _isar.bookModels.put(model);
      if (change.finishesReading) {
        await _isar.bookReadModels.put(
          BookReadModel()
            ..bookId = newId
            ..finishedAt = now,
        );
      }
      return newId;
    });
    return (await getBook(bookId))!;
  }

  /// Resolves the `(source, sourceId)` key of a book to add.
  static (String, String) _identify(
    Book book,
    String? source,
    String? sourceId,
  ) {
    if (sourceId != null && sourceId.trim().isNotEmpty) {
      return (source ?? BookSources.openLibrary, sourceId.trim());
    }
    if (source != null && source != BookSources.openLibrary) {
      throw ArgumentError('A sourceId is required for source "$source".');
    }
    final key = BookSources.keyOf(book);
    if (key != null && (source == null || key.$1 == source)) return key;
    throw ArgumentError(
      'A book needs a sourceId, an Open Library key or an ISBN.',
    );
  }

  @override
  Future<void> removeBook(int bookId) async {
    await _isar.writeTxn(() async {
      await _isar.bookReadModels.where().bookIdEqualTo(bookId).deleteAll();
      await _isar.bookModels.delete(bookId);
    });
  }

  @override
  Future<LibraryBook?> getBook(int bookId) async {
    final model = await _isar.bookModels.get(bookId);
    if (model == null) return null;
    return _toEntity(model, await _readsOf(bookId));
  }

  @override
  Future<LibraryBook?> findBySource(String source, String sourceId) async {
    final model = await _isar.bookModels.getBySourceSourceId(source, sourceId);
    if (model == null) return null;
    return _toEntity(model, await _readsOf(model.id));
  }

  @override
  Future<LibraryBook?> findMatching({
    required String source,
    required String sourceId,
    String? isbn13,
  }) async {
    final bySource = await _isar.bookModels.getBySourceSourceId(
      source,
      sourceId,
    );
    if (bySource != null)
      return _toEntity(bySource, await _readsOf(bySource.id));
    final normalized = Isbn.toIsbn13(isbn13);
    if (normalized == null) return null;
    final byIsbn = await _isar.bookModels
        .where()
        .isbn13EqualTo(normalized)
        .findAll();
    if (byIsbn.isEmpty) return null;
    final oldest = byIsbn.reduce(_olderModel);
    return _toEntity(oldest, await _readsOf(oldest.id));
  }

  @override
  Future<List<LibraryBook>> getBooks({BookStatus? status}) async {
    final models = status == null
        ? await _isar.bookModels.where().sortByUpdatedAtDesc().findAll()
        : await _isar.bookModels
              .where()
              .statusEqualTo(status)
              .sortByUpdatedAtDesc()
              .findAll();
    final reads = status == null
        ? await _isar.bookReadModels.where().sortByFinishedAt().findAll()
        : await _isar.bookReadModels
              .where()
              .anyOf<BookModel, BookReadModel>(
                models,
                (q, m) => q.bookIdEqualTo(m.id),
              )
              .sortByFinishedAt()
              .findAll();
    final readsByBook = <int, List<BookReadModel>>{};
    for (final read in reads) {
      (readsByBook[read.bookId] ??= []).add(read);
    }
    return [
      for (final model in models) _toEntity(model, readsByBook[model.id] ?? []),
    ];
  }

  @override
  Stream<List<LibraryBook>> watchBooks() {
    late final StreamController<List<LibraryBook>> controller;
    final subscriptions = <StreamSubscription<void>>[];
    var pending = Future<void>.value();

    void emit() {
      pending = pending.then((_) async {
        if (controller.isClosed) return;
        try {
          final books = await getBooks();
          if (!controller.isClosed) controller.add(books);
        } catch (error, stackTrace) {
          if (!controller.isClosed) controller.addError(error, stackTrace);
        }
      });
    }

    controller = StreamController<List<LibraryBook>>(
      onListen: () {
        subscriptions
          ..add(_isar.bookModels.watchLazy().listen((_) => emit()))
          ..add(_isar.bookReadModels.watchLazy().listen((_) => emit()));
        emit();
      },
      onCancel: () async {
        for (final s in subscriptions) {
          await s.cancel();
        }
        subscriptions.clear();
      },
    );
    return controller.stream;
  }

  @override
  Stream<LibraryBook?> watchBook(
    String source,
    String sourceId, {
    String? isbn13,
  }) {
    final normalized = Isbn.toIsbn13(isbn13);
    return watchBooks().map((books) {
      final bySource = books
          .where((b) => b.source == source && b.sourceId == sourceId)
          .firstOrNull;
      if (bySource != null) return bySource;
      if (normalized == null) return null;
      LibraryBook? oldest;
      for (final book in books) {
        if (Isbn.toIsbn13(book.isbn13) != normalized) continue;
        if (oldest == null || _isOlder(book, oldest)) oldest = book;
      }
      return oldest;
    });
  }

  /// The older of two entries sharing a key candidate: `addedAt` first, then
  /// id, deterministically.
  static bool _isOlder(LibraryBook a, LibraryBook b) {
    final byDate = a.addedAt.compareTo(b.addedAt);
    if (byDate != 0) return byDate < 0;
    return a.id < b.id;
  }

  @override
  Future<LibraryBook> restoreProgress(
    int bookId, {
    required BookStatus status,
    required int currentPage,
    required DateTime updatedAt,
  }) async {
    await _isar.writeTxn(() async {
      final model = await _requireBook(bookId);
      model
        ..status = status
        ..currentPage = BookProgressRules.clampPage(
          currentPage,
          model.pageCount,
        )
        ..updatedAt = updatedAt;
      await _isar.bookModels.put(model);
    });
    return (await getBook(bookId))!;
  }

  @override
  Future<LibraryBook> setStatus(
    int bookId,
    BookStatus status, {
    DateTime? finishedAt,
  }) {
    return _mutate(bookId, (model) {
      final change = BookProgressRules.applyStatus(
        status: model.status,
        currentPage: model.currentPage,
        pageCount: model.pageCount,
        target: status,
      );
      return (change, finishedAt);
    });
  }

  @override
  Future<LibraryBook> setCurrentPage(
    int bookId,
    int page, {
    DateTime? finishedAt,
  }) {
    return _mutate(bookId, (model) {
      final change = BookProgressRules.applyPage(
        status: model.status,
        pageCount: model.pageCount,
        requestedPage: page,
      );
      return (change, finishedAt);
    });
  }

  @override
  Future<LibraryBook> setPageCount(int bookId, int pageCount) async {
    if (pageCount <= 0) {
      throw ArgumentError.value(pageCount, 'pageCount', 'must be positive');
    }
    await _isar.writeTxn(() async {
      final model = await _requireBook(bookId);
      model
        ..pageCount = pageCount
        ..pageCountIsManual = true
        ..currentPage = BookProgressRules.clampPage(
          model.currentPage,
          pageCount,
        )
        ..updatedAt = _now();
      await _isar.bookModels.put(model);
    });
    return (await getBook(bookId))!;
  }

  @override
  Future<LibraryBook> addRead(int bookId, {DateTime? finishedAt}) {
    return _mutate(bookId, (model) {
      final total = model.pageCount;
      final change = BookProgressChange(
        status: BookStatus.read,
        currentPage: total != null && total > 0 ? total : model.currentPage,
        finishesReading: true,
      );
      return (change, finishedAt);
    });
  }

  @override
  Future<LibraryBook> updateRead(int readId, DateTime finishedAt) async {
    final bookId = await _isar.writeTxn(() async {
      final read = await _requireRead(readId);
      read.finishedAt = finishedAt;
      await _isar.bookReadModels.put(read);
      return read.bookId;
    });
    return (await getBook(bookId))!;
  }

  @override
  Future<LibraryBook> deleteRead(int readId) async {
    final bookId = await _isar.writeTxn(() async {
      final read = await _requireRead(readId);
      await _isar.bookReadModels.delete(readId);
      final remaining = await _isar.bookReadModels
          .where()
          .bookIdEqualTo(read.bookId)
          .count();
      final book = await _isar.bookModels.get(read.bookId);
      if (book != null && remaining == 0 && book.status == BookStatus.read) {
        book
          ..status = BookStatus.reading
          ..updatedAt = _now();
        await _isar.bookModels.put(book);
      }
      return read.bookId;
    });
    return (await getBook(bookId))!;
  }

  @override
  Future<LibraryBook> addLinkedMedia(
    int bookId,
    int tmdbId,
    MediaType type,
  ) async {
    final encoded = '$tmdbId:${type.name}';
    await _isar.writeTxn(() async {
      final model = await _requireBook(bookId);
      if (model.linkedMedia.contains(encoded)) return;
      model
        ..linkedMedia = [...model.linkedMedia, encoded]
        ..updatedAt = _now();
      await _isar.bookModels.put(model);
    });
    return (await getBook(bookId))!;
  }

  @override
  Future<LibraryBook> removeLinkedMedia(
    int bookId,
    int tmdbId,
    MediaType type,
  ) async {
    final encoded = '$tmdbId:${type.name}';
    await _isar.writeTxn(() async {
      final model = await _requireBook(bookId);
      if (!model.linkedMedia.contains(encoded)) return;
      model
        ..linkedMedia = [
          for (final link in model.linkedMedia)
            if (link != encoded) link,
        ]
        ..updatedAt = _now();
      await _isar.bookModels.put(model);
    });
    return (await getBook(bookId))!;
  }

  @override
  Future<LibraryBook> setSeries(
    int bookId, {
    String? seriesName,
    double? seriesPosition,
  }) async {
    final name = seriesName?.trim() ?? '';
    await _isar.writeTxn(() async {
      final model = await _requireBook(bookId);
      model
        ..seriesName = name.isEmpty ? null : name
        ..seriesPosition = name.isEmpty ? null : seriesPosition;
      await _isar.bookModels.put(model);
    });
    return (await getBook(bookId))!;
  }

  /// Applies [compute] to the book in one transaction and records a read when
  /// the change finishes a reading.
  Future<LibraryBook> _mutate(
    int bookId,
    (BookProgressChange, DateTime?) Function(BookModel model) compute,
  ) async {
    await _isar.writeTxn(() async {
      final model = await _requireBook(bookId);
      final (change, finishedAt) = compute(model);
      final now = _now();
      final changed =
          change.status != model.status ||
          change.currentPage != model.currentPage ||
          change.finishesReading;
      if (!changed) return;
      model
        ..status = change.status
        ..currentPage = change.currentPage
        ..updatedAt = now;
      await _isar.bookModels.put(model);
      if (change.finishesReading) {
        await _isar.bookReadModels.put(
          BookReadModel()
            ..bookId = bookId
            ..finishedAt = finishedAt ?? now,
        );
      }
    });
    return (await getBook(bookId))!;
  }

  Future<BookModel> _requireBook(int bookId) async {
    final model = await _isar.bookModels.get(bookId);
    if (model == null) throw StateError('No book with id $bookId.');
    return model;
  }

  /// The older of two models: `addedAt` first, then id, deterministically.
  static BookModel _olderModel(BookModel a, BookModel b) {
    final byDate = a.addedAt.compareTo(b.addedAt);
    if (byDate != 0) return byDate < 0 ? a : b;
    return a.id <= b.id ? a : b;
  }

  Future<BookReadModel> _requireRead(int readId) async {
    final read = await _isar.bookReadModels.get(readId);
    if (read == null) throw StateError('No book read with id $readId.');
    return read;
  }

  Future<List<BookReadModel>> _readsOf(int bookId) => _isar.bookReadModels
      .where()
      .bookIdEqualTo(bookId)
      .sortByFinishedAt()
      .findAll();

  LibraryBook _toEntity(BookModel model, List<BookReadModel> reads) {
    return LibraryBook(
      id: model.id,
      source: model.source,
      sourceId: model.sourceId,
      isbn13: model.isbn13,
      title: model.title,
      authors: List.unmodifiable(model.authors),
      authorIds: List.unmodifiable(model.authorIds),
      coverUrl: model.coverUrl,
      firstPublishYear: model.firstPublishYear,
      pageCount: model.pageCount,
      pageCountIsManual: model.pageCountIsManual,
      status: model.status,
      currentPage: model.currentPage,
      addedAt: model.addedAt,
      updatedAt: model.updatedAt,
      seriesName: model.seriesName,
      seriesPosition: model.seriesPosition,
      subjects: List.unmodifiable(model.subjects),
      linkedMedia: List.unmodifiable(model.linkedMedia),
      reads: List.unmodifiable(
        reads.map(
          (r) => BookRead(id: r.id, bookId: r.bookId, finishedAt: r.finishedAt),
        ),
      ),
    );
  }
}

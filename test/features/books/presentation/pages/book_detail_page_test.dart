import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/widgets/app_message.dart';
import 'package:mediavore/features/books/domain/entities/adaptation_link.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_sources.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/domain/repositories/adaptation_repository.dart';
import 'package:mediavore/features/books/domain/repositories/book_library_repository.dart';
import 'package:mediavore/features/books/domain/services/book_progress_rules.dart';
import 'package:mediavore/features/books/domain/services/isbn.dart';
import 'package:mediavore/features/books/presentation/pages/book_detail_page.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:mediavore/features/settings/presentation/providers/settings_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/mocks.dart';
import '../../../../helpers/pump_app.dart';

/// In-memory library applying the real [BookProgressRules]; the Isar
/// implementation is covered by `book_library_repository_impl_test.dart`.
class _FakeLibrary implements BookLibraryRepository {
  /// Sentinel for [_copy]: the caller did not want to change the field.
  static const Object _unset = Object();

  final _books = <int, LibraryBook>{};
  final _changes = StreamController<void>.broadcast();
  var _nextId = 1;
  final now = DateTime(2026, 12, 1, 20);

  LibraryBook? byKey(String source, String sourceId) => _books.values
      .where((b) => b.source == source && b.sourceId == sourceId)
      .firstOrNull;

  /// Oldest entry carrying the normalized ISBN-13 of [isbn], if any.
  LibraryBook? byIsbn(String? isbn) {
    final isbn13 = Isbn.toIsbn13(isbn);
    if (isbn13 == null) return null;
    LibraryBook? oldest;
    for (final b in _books.values) {
      if (b.isbn13 != isbn13) continue;
      if (oldest == null || _isOlder(b, oldest)) oldest = b;
    }
    return oldest;
  }

  static bool _isOlder(LibraryBook a, LibraryBook b) {
    final byDate = a.addedAt.compareTo(b.addedAt);
    if (byDate != 0) return byDate < 0;
    return a.id < b.id;
  }

  LibraryBook _put(LibraryBook book) {
    _books[book.id] = book;
    _changes.add(null);
    return book;
  }

  LibraryBook _copy(
    LibraryBook b, {
    BookStatus? status,
    int? currentPage,
    int? pageCount,
    List<BookRead>? reads,
    List<String>? linkedMedia,
    DateTime? updatedAt,
    Object? seriesName = _unset,
    Object? seriesPosition = _unset,
  }) => LibraryBook(
    id: b.id,
    source: b.source,
    sourceId: b.sourceId,
    isbn13: b.isbn13,
    title: b.title,
    authors: b.authors,
    pageCount: pageCount ?? b.pageCount,
    pageCountIsManual: pageCount != null || b.pageCountIsManual,
    status: status ?? b.status,
    currentPage: currentPage ?? b.currentPage,
    addedAt: b.addedAt,
    updatedAt: updatedAt ?? now,
    linkedMedia: linkedMedia ?? b.linkedMedia,
    reads: reads ?? b.reads,
    seriesName: identical(seriesName, _unset)
        ? b.seriesName
        : seriesName as String?,
    seriesPosition: identical(seriesPosition, _unset)
        ? b.seriesPosition
        : seriesPosition as double?,
  );

  LibraryBook _apply(LibraryBook b, BookProgressChange c, DateTime? at) => _put(
    _copy(
      b,
      status: c.status,
      currentPage: c.currentPage,
      reads: c.finishesReading
          ? [
              ...b.reads,
              BookRead(id: _nextId++, bookId: b.id, finishedAt: at ?? now),
            ]
          : null,
    ),
  );

  @override
  Future<LibraryBook> addBook(
    Book book, {
    String? source,
    String? sourceId,
    BookStatus status = BookStatus.toRead,
  }) async {
    final key = BookSources.keyOf(book)!;
    final existing =
        byKey(source ?? key.$1, sourceId ?? key.$2) ?? byIsbn(book.isbn);
    if (existing != null) return existing;
    final created = LibraryBook(
      id: _nextId++,
      source: source ?? key.$1,
      sourceId: sourceId ?? key.$2,
      isbn13: Isbn.toIsbn13(book.isbn),
      title: book.title,
      authors: book.authors,
      pageCount: book.pageCount,
      status: BookStatus.toRead,
      currentPage: 0,
      addedAt: now,
      updatedAt: now,
    );
    _put(created);
    return setStatus(created.id, status);
  }

  @override
  Future<void> removeBook(int bookId) async {
    _books.remove(bookId);
    _changes.add(null);
  }

  @override
  Future<LibraryBook?> getBook(int bookId) async => _books[bookId];

  @override
  Future<LibraryBook?> findBySource(String source, String sourceId) async =>
      byKey(source, sourceId);

  @override
  Future<LibraryBook?> findMatching({
    required String source,
    required String sourceId,
    String? isbn13,
  }) async => byKey(source, sourceId) ?? byIsbn(isbn13);

  @override
  Future<List<LibraryBook>> getBooks({BookStatus? status}) async => [
    for (final b in _books.values)
      if (status == null || b.status == status) b,
  ];

  @override
  Stream<List<LibraryBook>> watchBooks() => throw UnimplementedError();

  @override
  Stream<LibraryBook?> watchBook(
    String source,
    String sourceId, {
    String? isbn13,
  }) async* {
    LibraryBook? current() => byKey(source, sourceId) ?? byIsbn(isbn13);
    yield current();
    await for (final _ in _changes.stream) {
      yield current();
    }
  }

  @override
  Future<LibraryBook> restoreProgress(
    int bookId, {
    required BookStatus status,
    required int currentPage,
    required DateTime updatedAt,
  }) async => _put(
    _copy(
      _books[bookId]!,
      status: status,
      currentPage: currentPage,
      updatedAt: updatedAt,
    ),
  );

  @override
  Future<LibraryBook> setStatus(
    int bookId,
    BookStatus status, {
    DateTime? finishedAt,
  }) async {
    final b = _books[bookId]!;
    if (b.status == status) return b;
    return _apply(
      b,
      BookProgressRules.applyStatus(
        status: b.status,
        currentPage: b.currentPage,
        pageCount: b.pageCount,
        target: status,
      ),
      finishedAt,
    );
  }

  @override
  Future<LibraryBook> setCurrentPage(
    int bookId,
    int page, {
    DateTime? finishedAt,
  }) async {
    final b = _books[bookId]!;
    return _apply(
      b,
      BookProgressRules.applyPage(
        status: b.status,
        pageCount: b.pageCount,
        requestedPage: page,
      ),
      finishedAt,
    );
  }

  @override
  Future<LibraryBook> setPageCount(int bookId, int pageCount) async {
    final b = _books[bookId]!;
    return _put(
      _copy(
        b,
        pageCount: pageCount,
        currentPage: BookProgressRules.clampPage(b.currentPage, pageCount),
      ),
    );
  }

  @override
  Future<LibraryBook> setSeries(
    int bookId, {
    String? seriesName,
    double? seriesPosition,
  }) async {
    final b = _books[bookId]!;
    final name = seriesName?.trim() ?? '';
    return _put(
      _copy(
        b,
        // An empty name clears the series; updatedAt is untouched, as in the
        // real repository.
        updatedAt: b.updatedAt,
        seriesName: name.isEmpty ? null : name,
        seriesPosition: name.isEmpty ? null : seriesPosition,
      ),
    );
  }

  @override
  Future<LibraryBook> addRead(int bookId, {DateTime? finishedAt}) async {
    final b = _books[bookId]!;
    return _apply(
      b,
      BookProgressChange(
        status: BookStatus.read,
        currentPage: b.pageCount ?? b.currentPage,
        finishesReading: true,
      ),
      finishedAt,
    );
  }

  @override
  Future<LibraryBook> updateRead(int readId, DateTime finishedAt) async {
    final b = _books.values.firstWhere(
      (b) => b.reads.any((r) => r.id == readId),
    );
    return _put(
      _copy(
        b,
        reads: [
          for (final r in b.reads)
            r.id == readId
                ? BookRead(id: r.id, bookId: r.bookId, finishedAt: finishedAt)
                : r,
        ],
      ),
    );
  }

  @override
  Future<LibraryBook> deleteRead(int readId) async {
    final b = _books.values.firstWhere(
      (b) => b.reads.any((r) => r.id == readId),
    );
    final reads = [...b.reads]..removeWhere((r) => r.id == readId);
    final revert = reads.isEmpty && b.status == BookStatus.read;
    return _put(
      _copy(b, reads: reads, status: revert ? BookStatus.reading : null),
    );
  }

  @override
  Future<LibraryBook> addLinkedMedia(
    int bookId,
    int tmdbId,
    MediaType type,
  ) async {
    final b = _books[bookId]!;
    final encoded = '$tmdbId:${type.name}';
    if (b.linkedMedia.contains(encoded)) return b;
    return _put(_copy(b, linkedMedia: [...b.linkedMedia, encoded]));
  }

  @override
  Future<LibraryBook> removeLinkedMedia(
    int bookId,
    int tmdbId,
    MediaType type,
  ) async {
    final b = _books[bookId]!;
    final encoded = '$tmdbId:${type.name}';
    if (!b.linkedMedia.contains(encoded)) return b;
    return _put(
      _copy(
        b,
        linkedMedia: [
          for (final link in b.linkedMedia)
            if (link != encoded) link,
        ],
      ),
    );
  }
}

void main() {
  late _FakeLibrary library;

  const dune = Book(
    openLibraryKey: '/works/OL893415W',
    title: 'Dune',
    authors: ['Frank Herbert'],
    publishYear: 1965,
    pageCount: 600,
  );

  setUpAll(() {
    // `any()` in the adaptation stubs below needs a concrete [LibraryBook].
    registerFallbackValue(
      LibraryBook(
        id: 0,
        source: 'openlibrary',
        sourceId: 'OL0W',
        title: '',
        status: BookStatus.toRead,
        currentPage: 0,
        addedAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ),
    );
  });

  setUp(() => library = _FakeLibrary());

  Future<void> pumpPage(
    WidgetTester tester, {
    LibraryBook? initial,
    Book? remote,
    AdaptationRepository? adaptationRepository,
    MediaRepository? mediaRepository,
  }) async {
    final key = initial != null
        ? (initial.source, initial.sourceId)
        : BookSources.keyOf(remote!)!;
    await tester.pumpWidget(
      testApp(
        BookDetailPage(
          source: key.$1,
          sourceId: key.$2,
          initial: initial,
          remote: remote,
          repository: library,
          adaptationRepository: adaptationRepository,
          mediaRepository: mediaRepository,
        ),
        scaffold: false,
        builder: (context, child) => AppMessageHost(child: child!),
      ),
    );
    await tester.pumpAndSettle();
  }

  String pageText(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('bookPageText'))).data!;

  group('BookDetailPage', () {
    testWidgets('should add a remote book to « To read » and undo it', (
      tester,
    ) async {
      await pumpPage(tester, remote: dune);
      expect(find.text('Dune'), findsWidgets);
      expect(find.text('Frank Herbert'), findsOneWidget);
      expect(find.text('1965 · 600 pages'), findsOneWidget);

      await tester.tap(find.byKey(const Key('bookAddButton')));
      await tester.pumpAndSettle();

      expect(library.byKey(BookSources.openLibrary, 'OL893415W'), isNotNull);
      expect(find.text('Added to « To read »'), findsOneWidget);
      expect(pageText(tester), 'p. 0 of 600');

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(library.byKey(BookSources.openLibrary, 'OL893415W'), isNull);
      expect(find.byKey(const Key('bookAddButton')), findsOneWidget);
    });

    testWidgets(
      'should show the existing entry when the remote book matches by ISBN '
      'under another source',
      (tester) async {
        final existing = await library.addBook(
          const Book(title: 'Dune', isbn: '9780441172719'),
        );
        const remote = Book(
          openLibraryKey: '/works/OL893415W',
          title: 'Dune',
          authors: ['Frank Herbert'],
          isbn: '9780441172719',
          pageCount: 600,
        );

        await pumpPage(tester, remote: remote);

        // No "add" action: the entry was resolved through the ISBN.
        expect(find.byKey(const Key('bookAddButton')), findsNothing);
        expect(library.byKey(BookSources.openLibrary, 'OL893415W'), isNull);
        expect(library.byIsbn('9780441172719')!.id, existing.id);

        // Actions target the matched entry.
        await tester.tap(find.byKey(const Key('bookMenuButton')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit number of pages'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('bookPageCountField')),
          '412',
        );
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect((await library.getBook(existing.id))!.pageCount, 412);
        expect(await library.getBooks(), hasLength(1));
      },
    );

    testWidgets(
      'should not offer to undo when the add returns an existing entry',
      (tester) async {
        const remote = Book(
          openLibraryKey: '/works/OL893415W',
          title: 'Dune',
          isbn: '9780441172719',
        );
        await pumpPage(tester, remote: remote);
        // An entry with the same ISBN appears without the page being told
        // (e.g. added elsewhere before the library stream refreshed).
        final twin = LibraryBook(
          id: 99,
          source: BookSources.isbn,
          sourceId: '9780441172719',
          isbn13: '9780441172719',
          title: 'Dune',
          status: BookStatus.read,
          currentPage: 0,
          addedAt: DateTime(2025),
          updatedAt: DateTime(2025),
        );
        library._books[twin.id] = twin;

        await tester.tap(find.byKey(const Key('bookAddButton')));
        await tester.pumpAndSettle();

        expect(find.text('Already in your library'), findsOneWidget);
        expect(find.text('Undo'), findsNothing);
        expect(library.byKey(BookSources.openLibrary, 'OL893415W'), isNull);
        expect(await library.getBook(twin.id), twin);
      },
    );

    testWidgets('should add directly as reading from the arrow menu', (
      tester,
    ) async {
      await pumpPage(tester, remote: dune);

      await tester.tap(find.byKey(const Key('bookAddMoreButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reading').last);
      await tester.pumpAndSettle();

      expect(
        library.byKey(BookSources.openLibrary, 'OL893415W')!.status,
        BookStatus.reading,
      );
    });

    testWidgets('should step pages within bounds and move to reading', (
      tester,
    ) async {
      final book = await library.addBook(dune);
      await pumpPage(tester, initial: book);

      await tester.tap(find.bySemanticsLabel('Back 10 pages'));
      await tester.pumpAndSettle();
      expect(pageText(tester), 'p. 0 of 600');

      await tester.tap(find.bySemanticsLabel('Forward 50 pages'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Forward 10 pages'));
      await tester.pumpAndSettle();

      expect(pageText(tester), 'p. 60 of 600');
      expect(find.text('10%'), findsOneWidget);
      expect(
        library.byKey('openlibrary', 'OL893415W')!.status,
        BookStatus.reading,
      );
      expect(find.text('Page 60'), findsOneWidget);
    });

    testWidgets('should chain fast taps from the latest page', (tester) async {
      final book = await library.addBook(dune);
      await pumpPage(tester, initial: book);

      // No frame between the taps: the second must not reuse page 0.
      await tester.tap(find.bySemanticsLabel('Forward 10 pages'));
      await tester.tap(find.bySemanticsLabel('Forward 10 pages'));
      await tester.tap(find.bySemanticsLabel('Forward 50 pages'));
      await tester.pumpAndSettle();

      expect(library.byKey('openlibrary', 'OL893415W')!.currentPage, 70);
      expect(pageText(tester), 'p. 70 of 600');

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(library.byKey('openlibrary', 'OL893415W')!.currentPage, 20);
    });

    testWidgets('should finish the book at the last page and undo it', (
      tester,
    ) async {
      final book = await library.addBook(dune);
      await library.setCurrentPage(book.id, 580);
      await pumpPage(tester, initial: book);

      await tester.tap(find.bySemanticsLabel('Forward 50 pages'));
      await tester.pumpAndSettle();

      var current = library.byKey('openlibrary', 'OL893415W')!;
      expect(current.status, BookStatus.read);
      expect(current.readCount, 1);
      expect(pageText(tester), 'p. 600 of 600');
      expect(find.text('Book finished'), findsOneWidget);
      expect(find.byKey(const Key('bookReadsSummary')), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      current = library.byKey('openlibrary', 'OL893415W')!;
      expect(current.status, BookStatus.reading);
      expect(current.currentPage, 580);
      expect(current.reads, isEmpty);
    });

    testWidgets('should clamp an exact page above the page count', (
      tester,
    ) async {
      final book = await library.addBook(dune);
      await pumpPage(tester, initial: book);

      await tester.enterText(find.byKey(const Key('bookPageField')), '9999');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(pageText(tester), 'p. 600 of 600');
      expect(library.byKey('openlibrary', 'OL893415W')!.readCount, 1);
    });

    testWidgets('should keep reads when going back to « To read »', (
      tester,
    ) async {
      final book = await library.addBook(dune, status: BookStatus.read);
      await pumpPage(tester, initial: book);
      expect(find.textContaining('Read · finished on'), findsOneWidget);

      await tester.tap(find.text('To read'));
      await tester.pumpAndSettle();

      final current = library.byKey('openlibrary', 'OL893415W')!;
      expect(current.status, BookStatus.toRead);
      expect(current.currentPage, 0);
      expect(current.readCount, 1);
      expect(find.text('Moved to « To read »'), findsOneWidget);
    });

    testWidgets('should add up re-reads with « Read again »', (tester) async {
      final book = await library.addBook(dune, status: BookStatus.read);
      await pumpPage(tester, initial: book);

      await tester.tap(find.byKey(const Key('bookReadAgainButton')));
      await tester.pumpAndSettle();

      expect(library.byKey('openlibrary', 'OL893415W')!.readCount, 2);
      expect(find.textContaining('Read 2 times'), findsOneWidget);
    });

    testWidgets('should delete the last read after confirmation', (
      tester,
    ) async {
      final book = await library.addBook(dune, status: BookStatus.read);
      await pumpPage(tester, initial: book);

      await tester.tap(find.byKey(const Key('bookMenuButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete the last read'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      final current = library.byKey('openlibrary', 'OL893415W')!;
      expect(current.reads, isEmpty);
      expect(current.status, BookStatus.reading);
    });

    testWidgets('should edit the page count and clamp the page', (
      tester,
    ) async {
      final book = await library.addBook(dune);
      await library.setCurrentPage(book.id, 500);
      await pumpPage(tester, initial: book);

      await tester.tap(find.byKey(const Key('bookMenuButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit number of pages'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('bookPageCountField')),
        '412',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(pageText(tester), 'p. 412 of 412');
    });

    testWidgets('should remove the book after confirmation and close', (
      tester,
    ) async {
      final book = await library.addBook(dune);
      await tester.pumpWidget(
        testApp(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => BookDetailPage(
                    source: book.source,
                    sourceId: book.sourceId,
                    initial: book,
                    repository: library,
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
          builder: (context, child) => AppMessageHost(child: child!),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('bookMenuButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove from my books'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(library.byKey('openlibrary', 'OL893415W'), isNull);
      expect(find.byType(BookDetailPage), findsNothing);
      expect(find.text('« Dune » removed'), findsOneWidget);
    });

    group('adaptations', () {
      late MockAdaptationRepository adaptationRepository;

      setUp(() {
        adaptationRepository = MockAdaptationRepository();
        when(
          () => adaptationRepository.adaptationsOfBook(any()),
        ).thenAnswer((_) async => const []);
      });

      testWidgets('should show manual adaptations with an unlink action', (
        tester,
      ) async {
        final book = await library.addBook(dune);
        await library.addLinkedMedia(book.id, 841, MediaType.movie);
        await library.addLinkedMedia(book.id, 19566, MediaType.tv);
        when(() => adaptationRepository.adaptationsOfBook(any())).thenAnswer(
          (_) async => const [
            AdaptationLink(
              tmdbId: 841,
              type: MediaType.movie,
              title: 'Dune',
              year: 1984,
              manual: true,
            ),
            AdaptationLink(
              tmdbId: 19566,
              type: MediaType.tv,
              title: "Frank Herbert's Dune",
              manual: true,
            ),
          ],
        );

        await pumpPage(
          tester,
          initial: library.byKey(BookSources.openLibrary, 'OL893415W'),
          adaptationRepository: adaptationRepository,
        );

        expect(find.text('Adaptations'), findsOneWidget);
        expect(find.text('Add'), findsOneWidget);
        expect(find.text('Movie · Dune (1984)'), findsOneWidget);
        expect(find.text("Series · Frank Herbert's Dune"), findsOneWidget);
        expect(
          find.byKey(const ValueKey('adaptationRemove_841:movie')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('adaptationRemove_19566:tv')),
          findsOneWidget,
        );
      });

      testWidgets('should show the empty message when nothing is linked', (
        tester,
      ) async {
        await library.addBook(dune);
        await pumpPage(
          tester,
          initial: library.byKey(BookSources.openLibrary, 'OL893415W'),
          adaptationRepository: adaptationRepository,
        );

        expect(find.text('Adaptations'), findsOneWidget);
        expect(find.text('No film or series linked yet.'), findsOneWidget);
      });

      testWidgets('should unlink a manual adaptation and refresh the list', (
        tester,
      ) async {
        final book = await library.addBook(dune);
        await library.addLinkedMedia(book.id, 841, MediaType.movie);
        // The book after unlinking; built here without touching the fake
        // library so the page still starts with the manual link visible.
        final afterRemove = LibraryBook(
          id: book.id,
          source: book.source,
          sourceId: book.sourceId,
          title: book.title,
          authors: book.authors,
          pageCount: book.pageCount,
          status: book.status,
          currentPage: book.currentPage,
          addedAt: book.addedAt,
          updatedAt: book.updatedAt,
        );
        when(
          () => adaptationRepository.removeManualLink(
            book.id,
            841,
            MediaType.movie,
          ),
        ).thenAnswer((_) async => afterRemove);
        when(() => adaptationRepository.adaptationsOfBook(any())).thenAnswer((
          invocation,
        ) async {
          final current = invocation.positionalArguments.first as LibraryBook;
          return current.linkedMedia.isEmpty
              ? const <AdaptationLink>[]
              : const [
                  AdaptationLink(
                    tmdbId: 841,
                    type: MediaType.movie,
                    title: 'Dune',
                    year: 1984,
                    manual: true,
                  ),
                ];
        });

        await pumpPage(
          tester,
          initial: library.byKey(BookSources.openLibrary, 'OL893415W'),
          adaptationRepository: adaptationRepository,
        );

        expect(find.text('Movie · Dune (1984)'), findsOneWidget);

        final removeButton = find.byKey(
          const ValueKey('adaptationRemove_841:movie'),
        );
        await tester.ensureVisible(removeButton);
        await tester.tap(removeButton);
        await tester.pumpAndSettle();

        verify(
          () => adaptationRepository.removeManualLink(
            book.id,
            841,
            MediaType.movie,
          ),
        ).called(1);
        expect(find.text('Movie · Dune (1984)'), findsNothing);
        expect(find.text('No film or series linked yet.'), findsOneWidget);
      });

      testWidgets('should complete the title of an untitled manual link from '
          'the media cache', (tester) async {
        final mediaRepository = MockMediaRepository();
        final book = await library.addBook(dune);
        await library.addLinkedMedia(book.id, 841, MediaType.movie);
        when(() => adaptationRepository.adaptationsOfBook(any())).thenAnswer(
          (_) async => const [
            AdaptationLink(tmdbId: 841, type: MediaType.movie, manual: true),
          ],
        );
        when(
          () => mediaRepository.getCachedMediaItems([(841, MediaType.movie)]),
        ).thenAnswer(
          (_) async => const [
            MediaItem(
              id: 841,
              title: 'Dune',
              overview: '',
              releaseDate: '1984-12-14',
            ),
          ],
        );

        await pumpPage(
          tester,
          initial: library.byKey(BookSources.openLibrary, 'OL893415W'),
          adaptationRepository: adaptationRepository,
          mediaRepository: mediaRepository,
        );

        expect(find.text('Movie · Untitled'), findsNothing);
        expect(find.text('Movie · Dune (1984)'), findsOneWidget);
      });

      testWidgets('should add a film with the picker and refresh the '
          'adaptations', (tester) async {
        final mediaRepository = MockMediaRepository();
        final book = await library.addBook(dune);
        when(() => adaptationRepository.adaptationsOfBook(any())).thenAnswer((
          invocation,
        ) async {
          final current = invocation.positionalArguments.first as LibraryBook;
          return current.linkedMedia.isEmpty
              ? const <AdaptationLink>[]
              : const [
                  AdaptationLink(
                    tmdbId: 841,
                    type: MediaType.movie,
                    title: 'Dune',
                    year: 1984,
                    manual: true,
                  ),
                ];
        });
        when(
          () => mediaRepository.searchMedia('Dune', type: MediaType.movie),
        ).thenAnswer(
          (_) async => const [
            MediaItem(
              id: 841,
              title: 'Dune',
              overview: '',
              releaseDate: '1984-12-14',
            ),
          ],
        );
        when(
          () => mediaRepository.searchMedia('Dune', type: MediaType.tv),
        ).thenAnswer((_) async => const <MediaItem>[]);
        when(
          () =>
              adaptationRepository.addManualLink(book.id, 841, MediaType.movie),
        ).thenAnswer(
          (_) async => library.addLinkedMedia(book.id, 841, MediaType.movie),
        );

        await pumpPage(
          tester,
          initial: library.byKey(BookSources.openLibrary, 'OL893415W'),
          adaptationRepository: adaptationRepository,
          mediaRepository: mediaRepository,
        );

        expect(find.text('Adaptations'), findsOneWidget);
        expect(find.text('No film or series linked yet.'), findsOneWidget);

        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('adaptationSearchField')),
          'Dune',
        );
        await tester.tap(find.byKey(const Key('adaptationSearchButton')));
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('adaptationResult_841_movie')),
        );
        await tester.pumpAndSettle();

        verify(
          () =>
              adaptationRepository.addManualLink(book.id, 841, MediaType.movie),
        ).called(1);
        expect(find.text('Movie · Dune (1984)'), findsOneWidget);
      });

      testWidgets('should not ask for adaptations while the book is not in '
          'the library', (tester) async {
        await pumpPage(
          tester,
          remote: dune,
          adaptationRepository: adaptationRepository,
        );

        expect(find.text('Adaptations'), findsNothing);
        verifyNever(() => adaptationRepository.adaptationsOfBook(any()));
      });
    });

    group('in advanced mode', () {
      late SettingsProvider settings;

      setUp(() async {
        SharedPreferences.setMockInitialValues({
          SettingsProvider.advancedTrackingKey: true,
        });
        settings = SettingsProvider(
          await SharedPreferences.getInstance(),
          FakeTmdbCredentialStore(),
        );
      });

      Future<void> pumpAdvanced(WidgetTester tester, LibraryBook book) async {
        expect(settings.advancedTracking, isTrue);
        await tester.pumpWidget(
          ChangeNotifierProvider<SettingsProvider?>.value(
            value: settings,
            child: testApp(
              BookDetailPage(
                source: book.source,
                sourceId: book.sourceId,
                initial: book,
                repository: library,
              ),
              scaffold: false,
              builder: (context, child) => AppMessageHost(child: child!),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      testWidgets('should ask the finish date when marked read', (
        tester,
      ) async {
        final book = await library.addBook(dune);
        await pumpAdvanced(tester, book);

        await tester.tap(find.text('Read'));
        await tester.pumpAndSettle();
        expect(find.text('Finished on'), findsOneWidget);
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        final current = library.byKey('openlibrary', 'OL893415W')!;
        expect(current.status, BookStatus.read);
        expect(current.readCount, 1);
        expect(find.byKey(const Key('bookReadsSection')), findsOneWidget);
        expect(find.textContaining('1st read'), findsOneWidget);
      });

      testWidgets('should not finish when the date dialog is dismissed', (
        tester,
      ) async {
        final book = await library.addBook(dune);
        await library.setCurrentPage(book.id, 580);
        await pumpAdvanced(tester, book);

        await tester.tap(find.bySemanticsLabel('Forward 50 pages'));
        await tester.pumpAndSettle();
        expect(find.text('Finished on'), findsOneWidget);
        await tester.tapAt(const Offset(4, 4)); // barrier
        await tester.pumpAndSettle();

        final current = library.byKey('openlibrary', 'OL893415W')!;
        expect(current.currentPage, 580);
        expect(current.status, BookStatus.reading);
        expect(current.reads, isEmpty);
      });

      testWidgets('should go back to reading when its only read is deleted', (
        tester,
      ) async {
        final book = await library.addBook(dune, status: BookStatus.read);
        await pumpAdvanced(tester, book);

        await tester.tap(find.byTooltip('Delete this read'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();

        final current = library.byKey('openlibrary', 'OL893415W')!;
        expect(current.reads, isEmpty);
        expect(current.status, BookStatus.reading);
        expect(find.byKey(const Key('bookReadsSection')), findsNothing);
      });
    });

    group('edit series', () {
      testWidgets('should set the series and volume from the dialog', (
        tester,
      ) async {
        final book = await library.addBook(dune);
        await pumpPage(tester, initial: book);

        await tester.tap(find.byKey(const Key('bookMenuButton')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit series'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('bookSeriesNameField')),
          'Le Cycle de Dune',
        );
        await tester.enterText(
          find.byKey(const Key('bookSeriesPositionField')),
          '2.5',
        );
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        final current = library.byKey('openlibrary', 'OL893415W')!;
        expect(current.seriesName, 'Le Cycle de Dune');
        expect(current.seriesPosition, 2.5);
        expect(find.text('Series updated'), findsOneWidget);
        // The header shows the cycle chip with the formatted volume.
        expect(find.text('Le Cycle de Dune · vol. 2.5'), findsOneWidget);
      });

      testWidgets('should leave the volume unset when the field is empty', (
        tester,
      ) async {
        final book = await library.addBook(dune);
        await pumpPage(tester, initial: book);

        await tester.tap(find.byKey(const Key('bookMenuButton')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit series'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('bookSeriesNameField')),
          'Dune',
        );
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        final current = library.byKey('openlibrary', 'OL893415W')!;
        expect(current.seriesName, 'Dune');
        expect(current.seriesPosition, isNull);
        expect(find.text('Dune · vol. 1'), findsNothing);
      });

      testWidgets('should require a name before saving', (tester) async {
        final book = await library.addBook(dune);
        await pumpPage(tester, initial: book);

        await tester.tap(find.byKey(const Key('bookMenuButton')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit series'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(find.text('Enter a series name'), findsOneWidget);
        expect(library.byKey('openlibrary', 'OL893415W')!.seriesName, isNull);
      });

      testWidgets('should reject a volume not above zero', (tester) async {
        final book = await library.addBook(dune);
        await pumpPage(tester, initial: book);

        await tester.tap(find.byKey(const Key('bookMenuButton')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit series'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('bookSeriesNameField')),
          'Dune',
        );
        await tester.enterText(
          find.byKey(const Key('bookSeriesPositionField')),
          '0',
        );
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(find.text('Enter a volume above 0'), findsOneWidget);
        expect(library.byKey('openlibrary', 'OL893415W')!.seriesName, isNull);
      });

      testWidgets('should remove the book from its cycle', (tester) async {
        final book = await library.addBook(dune);
        await library.setSeries(
          book.id,
          seriesName: 'Le Cycle de Dune',
          seriesPosition: 2,
        );
        await pumpPage(tester, initial: book);

        await tester.tap(find.byKey(const Key('bookMenuButton')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit series'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Remove from series'));
        await tester.pumpAndSettle();

        final current = library.byKey('openlibrary', 'OL893415W')!;
        expect(current.seriesName, isNull);
        expect(current.seriesPosition, isNull);
        expect(find.text('Series updated'), findsOneWidget);
      });

      testWidgets('should cancel without changing anything', (tester) async {
        final book = await library.addBook(dune);
        await library.setSeries(book.id, seriesName: 'Dune');
        await pumpPage(tester, initial: book);

        await tester.tap(find.byKey(const Key('bookMenuButton')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit series'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        final current = library.byKey('openlibrary', 'OL893415W')!;
        expect(current.seriesName, 'Dune');
        expect(current.seriesPosition, isNull);
      });

      testWidgets('should autocomplete an existing cycle name', (tester) async {
        final book = await library.addBook(dune);
        await library.setSeries(book.id, seriesName: 'Le Cycle de Dune');
        await pumpPage(tester, initial: book);

        await tester.tap(find.byKey(const Key('bookMenuButton')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit series'));
        await tester.pumpAndSettle();
        // The dialog is pre-filled; retype to trigger the suggestions.
        await tester.enterText(
          find.byKey(const Key('bookSeriesNameField')),
          'cycle',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Le Cycle de Dune').last);
        await tester.enterText(
          find.byKey(const Key('bookSeriesNameField')),
          'Le Cycle de Dune',
        );
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(
          library.byKey('openlibrary', 'OL893415W')!.seriesName,
          'Le Cycle de Dune',
        );
      });
    });

    testWidgets('should show French labels', (tester) async {
      final book = await library.addBook(dune);
      await library.setCurrentPage(book.id, 312);
      await tester.pumpWidget(
        testApp(
          BookDetailPage(
            source: book.source,
            sourceId: book.sourceId,
            initial: book,
            repository: library,
          ),
          locale: const Locale('fr'),
          scaffold: false,
        ),
      );
      await tester.pumpAndSettle();

      expect(pageText(tester), 'p. 312 sur 600');
      expect(find.text('52 %'), findsOneWidget);
      expect(find.text('En cours'), findsOneWidget);
    });
  });
}

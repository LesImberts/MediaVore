import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mediavore/features/books/data/models/book_model.dart';
import 'package:mediavore/features/books/data/models/book_read_model.dart';
import 'package:mediavore/features/books/data/repositories/book_library_repository_impl.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_sources.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';

void main() {
  const dirPath = 'test/tmp_book_library_repository';
  late Isar isar;
  late BookLibraryRepositoryImpl repository;
  late DateTime now;

  const dune = Book(
    openLibraryKey: '/works/OL893415W',
    isbn: '9780441172719',
    title: 'Dune',
    authors: ['Frank Herbert'],
    authorKeys: ['/authors/OL79034A'],
    publishYear: 1965,
    pageCount: 600,
    subjects: ['Science fiction'],
  );

  /// Stores a raw [BookModel] (as an entry that predates the ISBN dedup) and
  /// returns its id.
  Future<int> putBook(
    Isar isar, {
    required String source,
    required String sourceId,
    String? isbn13,
    required DateTime addedAt,
  }) async {
    final model = BookModel()
      ..source = source
      ..sourceId = sourceId
      ..isbn13 = isbn13
      ..title = 'Dune'
      ..addedAt = addedAt
      ..updatedAt = addedAt;
    return isar.writeTxn(() => isar.bookModels.put(model));
  }

  setUpAll(() async {
    await Isar.initializeIsarCore(download: true);
  });

  setUp(() async {
    final dir = Directory(dirPath);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    dir.createSync(recursive: true);
    isar = await Isar.open([
      BookModelSchema,
      BookReadModelSchema,
    ], directory: dirPath);
    now = DateTime(2026, 12, 1, 20);
    repository = BookLibraryRepositoryImpl(isar, clock: () => now);
  });

  tearDown(() async {
    await isar.close(deleteFromDisk: true);
    final dir = Directory(dirPath);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  group('BookLibraryRepositoryImpl.addBook', () {
    test(
      'should store a remote book as to-read with normalized keys',
      () async {
        final book = await repository.addBook(dune);

        expect(book.source, BookSources.openLibrary);
        expect(book.sourceId, 'OL893415W');
        expect(book.authorIds, ['OL79034A']);
        expect(book.status, BookStatus.toRead);
        expect(book.currentPage, 0);
        expect(book.pageCount, 600);
        expect(book.pageCountIsManual, isFalse);
        expect(book.addedAt, now);
        expect(book.reads, isEmpty);
      },
    );

    test(
      'should return the existing entry when the same work is added',
      () async {
        final first = await repository.addBook(dune);
        await repository.setCurrentPage(first.id, 50);

        final second = await repository.addBook(
          dune.copyWith(title: 'Dune (édition FR)'),
          status: BookStatus.read,
        );

        expect(second.id, first.id);
        expect(second.title, 'Dune');
        expect(second.currentPage, 50);
        expect(await isar.bookModels.count(), 1);
      },
    );

    test('should record a read when added directly as read', () async {
      final book = await repository.addBook(dune, status: BookStatus.read);

      expect(book.status, BookStatus.read);
      expect(book.currentPage, 600);
      expect(book.reads.single.finishedAt, now);
    });

    test('should key a book without work key by its ISBN-13', () async {
      final book = await repository.addBook(
        const Book(title: 'Dune', isbn: '0441172717'),
      );
      expect(book.source, BookSources.isbn);
      expect(book.sourceId, '9780441172719');
      expect(book.isbn13, '9780441172719');
    });

    test('should drop an invalid ISBN instead of storing it', () async {
      final book = await repository.addBook(
        dune.copyWith(isbn: '9780441172710'),
      );
      expect(book.isbn13, isNull);
    });

    test('should require a sourceId for a non Open Library source', () async {
      expect(
        () => repository.addBook(dune, source: BookSources.manual),
        throwsArgumentError,
      );
    });

    const isbn13 = '9780441172719';
    const byIsbn = Book(title: 'Dune', isbn: isbn13);
    const byWork = Book(
      title: 'Dune',
      openLibraryKey: '/works/OL893415W',
      // ISBN-10 of the same edition.
      isbn: '0441172717',
    );
    const byVolume = Book(title: 'Dune', googleBooksId: 'vol-1', isbn: isbn13);

    for (final (name, first, manual, second) in [
      ('isbn then openlibrary', byIsbn, false, byWork),
      ('openlibrary then isbn', byWork, false, byIsbn),
      ('google then openlibrary', byVolume, false, byWork),
      ('openlibrary then google', byWork, false, byVolume),
      ('manual then openlibrary', byIsbn, true, byWork),
    ]) {
      test('should keep the existing entry and its reads: $name', () async {
        final existing = await repository.addBook(
          first,
          source: manual ? BookSources.manual : null,
          sourceId: manual ? 'local-1' : null,
          status: BookStatus.read,
        );

        final again = await repository.addBook(second);

        expect(again.id, existing.id);
        expect(again.source, existing.source);
        expect(again.sourceId, existing.sourceId);
        expect(again.status, BookStatus.read);
        expect(again.reads.single.id, existing.reads.single.id);
        expect(await repository.getBooks(), hasLength(1));
      });
    }

    test('should add a new entry when a book has no ISBN', () async {
      await repository.addBook(byIsbn);
      await repository.addBook(
        const Book(title: 'Dune', openLibraryKey: '/works/OL893415W'),
      );
      await repository.addBook(
        const Book(title: 'Dune', googleBooksId: 'vol-1'),
      );

      expect(await repository.getBooks(), hasLength(3));
    });

    test('should not duplicate a book whose ISBN is already in the library '
        'under another source', () async {
      final first = await repository.addBook(dune);
      final second = await repository.addBook(
        const Book(title: 'Dune', isbn: '9780441172719'),
        status: BookStatus.read,
      );

      expect(second.id, first.id);
      expect(second.source, BookSources.openLibrary);
      expect(second.status, BookStatus.toRead);
      expect(await isar.bookModels.count(), 1);
    });

    test(
      'should return the oldest entry when an ISBN already has duplicates',
      () async {
        final older = await putBook(
          isar,
          source: BookSources.openLibrary,
          sourceId: 'OL999W',
          isbn13: '9780441172719',
          addedAt: DateTime(2025),
        );
        await putBook(
          isar,
          source: BookSources.google,
          sourceId: 'vol-dup',
          isbn13: '9780441172719',
          addedAt: DateTime(2026),
        );

        final added = await repository.addBook(
          const Book(title: 'Dune', isbn: '0441172717'),
          source: BookSources.manual,
          sourceId: 'local-dup',
        );

        expect(added.id, older);
        expect(await isar.bookModels.count(), 2);
      },
    );

    test('should throw when no source identifier is available', () async {
      expect(
        () => repository.addBook(const Book(title: 'No key')),
        throwsArgumentError,
      );
    });

    test('should accept an explicit manual source', () async {
      final book = await repository.addBook(
        const Book(title: 'Zine'),
        source: BookSources.manual,
        sourceId: 'local-1',
      );
      expect(book.source, BookSources.manual);
      expect(book.pageCount, isNull);
    });
  });

  group('BookLibraryRepositoryImpl transitions', () {
    late LibraryBook book;

    setUp(() async {
      book = await repository.addBook(dune);
    });

    test('should move to reading when a page above 0 is set', () async {
      now = now.add(const Duration(hours: 1));
      final updated = await repository.setCurrentPage(book.id, 120);

      expect(updated.status, BookStatus.reading);
      expect(updated.currentPage, 120);
      expect(updated.updatedAt, now);
    });

    test('should finish and record a read at the last page', () async {
      final updated = await repository.setCurrentPage(book.id, 9999);

      expect(updated.status, BookStatus.read);
      expect(updated.currentPage, 600);
      expect(updated.reads, hasLength(1));
    });

    test('should keep past reads when going back to to-read', () async {
      await repository.setStatus(book.id, BookStatus.read);
      final updated = await repository.setStatus(book.id, BookStatus.toRead);

      expect(updated.status, BookStatus.toRead);
      expect(updated.currentPage, 0);
      expect(updated.reads, hasLength(1));
    });

    test(
      'should open a re-read and keep reads when read goes to reading',
      () async {
        await repository.setStatus(book.id, BookStatus.read);
        final reread = await repository.setStatus(book.id, BookStatus.reading);
        expect(reread.status, BookStatus.reading);
        expect(reread.currentPage, 0);
        expect(reread.reads, hasLength(1));

        final finished = await repository.setCurrentPage(book.id, 600);
        expect(finished.readCount, 2);
      },
    );

    test('should use the given finish date when marked read', () async {
      final date = DateTime(2025, 3, 4);
      final updated = await repository.setStatus(
        book.id,
        BookStatus.read,
        finishedAt: date,
      );
      expect(updated.lastFinishedAt, date);
    });

    test('should not touch updatedAt when nothing changes', () async {
      now = now.add(const Duration(days: 3));
      final updated = await repository.setCurrentPage(book.id, 0);
      expect(updated.updatedAt, book.updatedAt);
    });

    test('should add a read for each re-read', () async {
      await repository.addRead(book.id, finishedAt: DateTime(2020));
      final updated = await repository.addRead(book.id);

      expect(updated.status, BookStatus.read);
      expect(updated.readCount, 2);
      expect(updated.reads.first.finishedAt, DateTime(2020));
      expect(updated.lastFinishedAt, now);
    });

    test(
      'should clamp the current page when the page count is lowered',
      () async {
        await repository.setCurrentPage(book.id, 500);
        final updated = await repository.setPageCount(book.id, 412);

        expect(updated.pageCount, 412);
        expect(updated.pageCountIsManual, isTrue);
        expect(updated.currentPage, 412);
        expect(updated.status, BookStatus.reading);
      },
    );

    test('should reject a non-positive page count', () async {
      expect(() => repository.setPageCount(book.id, 0), throwsArgumentError);
    });

    test('should throw when the book does not exist', () async {
      expect(() => repository.setCurrentPage(999, 1), throwsStateError);
    });
  });

  group('BookLibraryRepositoryImpl reads', () {
    test('should update the finish date of a read', () async {
      final book = await repository.addBook(dune, status: BookStatus.read);
      final date = DateTime(2024, 6, 2);

      final updated = await repository.updateRead(book.reads.single.id, date);

      expect(updated.reads.single.finishedAt, date);
    });

    test('should go back to reading when the last read is deleted', () async {
      final book = await repository.addBook(dune, status: BookStatus.read);

      final updated = await repository.deleteRead(book.reads.single.id);

      expect(updated.reads, isEmpty);
      expect(updated.status, BookStatus.reading);
    });

    test('should stay read when other reads remain', () async {
      await repository.addBook(dune, status: BookStatus.read);
      final book = await repository.addRead(
        (await repository.findBySource(
          BookSources.openLibrary,
          'OL893415W',
        ))!.id,
      );

      final updated = await repository.deleteRead(book.reads.last.id);

      expect(updated.readCount, 1);
      expect(updated.status, BookStatus.read);
    });

    test('should delete the reads of a removed book', () async {
      final book = await repository.addBook(dune, status: BookStatus.read);
      await repository.removeBook(book.id);

      expect(await repository.getBook(book.id), isNull);
      expect(await isar.bookReadModels.count(), 0);
    });
  });

  group('BookLibraryRepositoryImpl queries', () {
    test('should filter by status, most recently updated first', () async {
      final a = await repository.addBook(dune);
      now = now.add(const Duration(minutes: 1));
      final b = await repository.addBook(
        const Book(openLibraryKey: '/works/OL1W', title: 'Other'),
      );
      now = now.add(const Duration(minutes: 1));
      await repository.setCurrentPage(a.id, 10);

      final toRead = await repository.getBooks(status: BookStatus.toRead);
      final all = await repository.getBooks();

      expect(toRead.map((e) => e.id), [b.id]);
      expect(all.map((e) => e.id), [a.id, b.id]);
    });

    test('should attach reads to books filtered by status', () async {
      await repository.addBook(dune, status: BookStatus.read);
      await repository.addBook(
        const Book(openLibraryKey: '/works/OL1W', title: 'Other'),
        status: BookStatus.read,
      );
      await repository.addBook(
        const Book(openLibraryKey: '/works/OL2W', title: 'Unread'),
      );

      final read = await repository.getBooks(status: BookStatus.read);

      expect(read, hasLength(2));
      expect(read.every((b) => b.readCount == 1), isTrue);
    });

    test('should restore progress exactly without touching reads', () async {
      final book = await repository.addBook(dune, status: BookStatus.read);
      final at = DateTime(2020);

      final restored = await repository.restoreProgress(
        book.id,
        status: BookStatus.reading,
        currentPage: 9999,
        updatedAt: at,
      );

      expect(restored.status, BookStatus.reading);
      expect(restored.currentPage, 600);
      expect(restored.updatedAt, at);
      expect(restored.readCount, 1);
    });

    test(
      'should ask Open Library for a 404 when a stored cover is missing',
      () async {
        final model = BookModel()
          ..source = BookSources.openLibrary
          ..sourceId = 'OL7W'
          ..title = 'Legacy'
          ..coverUrl = 'https://covers.openlibrary.org/b/id/7-L.jpg'
          ..addedAt = DateTime(2025)
          ..updatedAt = DateTime(2025);
        final id = await isar.writeTxn(() => isar.bookModels.put(model));

        final book = await repository.getBook(id);

        expect(
          book!.coverUrl,
          'https://covers.openlibrary.org/b/id/7-L.jpg?default=false',
        );
        // The stored value itself is left untouched (normalization happens on
        // read, without a migration).
        expect(model.coverUrl, 'https://covers.openlibrary.org/b/id/7-L.jpg');
      },
    );

    test('should pass through covers that are not Open Library ones', () async {
      final google = BookModel()
        ..source = BookSources.google
        ..sourceId = 'vol-1'
        ..title = 'Google'
        ..coverUrl = 'https://books.google.com/thumb.jpg'
        ..addedAt = DateTime(2025)
        ..updatedAt = DateTime(2025);
      final id = await isar.writeTxn(() => isar.bookModels.put(google));

      final book = await repository.getBook(id);

      expect(book!.coverUrl, 'https://books.google.com/thumb.jpg');
    });

    // Isar change notifications arrive from a native thread: wait for the
    // expected emission instead of counting event-loop turns.
    test('should watch one book by key, null while absent', () async {
      final stream = repository
          .watchBook(BookSources.openLibrary, 'OL893415W')
          .asBroadcastStream();
      expect(await stream.first, isNull);

      final added = stream.firstWhere((b) => b != null);
      final book = await repository.addBook(dune);
      expect((await added.timeout(const Duration(seconds: 5)))!.title, 'Dune');

      final removed = stream.firstWhere((b) => b == null);
      await repository.removeBook(book.id);
      expect(await removed.timeout(const Duration(seconds: 5)), isNull);
    });

    test('should emit on book and read changes', () async {
      final stream = repository.watchBooks().asBroadcastStream();
      expect(await stream.first, isEmpty);

      final withRead = stream.firstWhere(
        (books) => books.length == 1 && books.single.readCount == 1,
      );
      final book = await repository.addBook(dune);
      await repository.addRead(book.id);

      await withRead.timeout(const Duration(seconds: 5));
    });

    test('should watch a book by ISBN across sources, oldest first', () async {
      final older = await putBook(
        isar,
        source: BookSources.openLibrary,
        sourceId: 'OL999W',
        isbn13: '9780441172719',
        addedAt: DateTime(2025),
      );
      final newer = await putBook(
        isar,
        source: BookSources.google,
        sourceId: 'vol-dup',
        isbn13: '9780441172719',
        addedAt: DateTime(2026),
      );

      final byIsbn = repository
          .watchBook(BookSources.isbn, 'no-such-key', isbn13: '9780441172719')
          .asBroadcastStream();
      expect((await byIsbn.first)!.id, older);

      // The keyed entry wins over an older ISBN twin.
      final byKey = repository
          .watchBook(BookSources.google, 'vol-dup', isbn13: '9780441172719')
          .asBroadcastStream();
      expect((await byKey.first)!.id, newer);
    });
  });

  group('BookLibraryRepositoryImpl.findMatching', () {
    test('should prefer the key when it exists', () async {
      final book = await repository.addBook(dune);

      final matched = await repository.findMatching(
        source: BookSources.openLibrary,
        sourceId: 'OL893415W',
        isbn13: '9780441172719',
      );

      expect(matched!.id, book.id);
      expect(matched.source, BookSources.openLibrary);
    });

    test('should match by ISBN across sources, oldest winning', () async {
      final older = await putBook(
        isar,
        source: BookSources.openLibrary,
        sourceId: 'OL999W',
        isbn13: '9780441172719',
        addedAt: DateTime(2025),
      );
      final newer = await putBook(
        isar,
        source: BookSources.google,
        sourceId: 'vol-dup',
        isbn13: '9780441172719',
        addedAt: DateTime(2026),
      );

      // The ISBN-10 normalizes to the same ISBN-13.
      final matched = await repository.findMatching(
        source: BookSources.isbn,
        sourceId: 'no-such-key',
        isbn13: '0441172717',
      );
      expect(matched!.id, older);

      final byKey = await repository.findMatching(
        source: BookSources.google,
        sourceId: 'vol-dup',
        isbn13: '9780441172719',
      );
      expect(byKey!.id, newer);
    });

    test(
      'should return null when neither the key nor the ISBN matches',
      () async {
        await repository.addBook(dune);

        expect(
          await repository.findMatching(
            source: BookSources.isbn,
            sourceId: 'no-such-key',
          ),
          isNull,
        );
        expect(
          await repository.findMatching(
            source: BookSources.isbn,
            sourceId: 'no-such-key',
            isbn13: '123',
          ),
          isNull,
        );
      },
    );
  });

  group('BookLibraryRepositoryImpl.setSeries', () {
    late LibraryBook book;

    setUp(() async {
      book = await repository.addBook(dune);
    });

    test('should store the trimmed series name and position', () async {
      final updated = await repository.setSeries(
        book.id,
        seriesName: '  Le Cycle de Dune  ',
        seriesPosition: 2.5,
      );

      expect(updated.seriesName, 'Le Cycle de Dune');
      expect(updated.seriesPosition, 2.5);
    });

    test('should not touch updatedAt', () async {
      now = now.add(const Duration(hours: 1));

      final updated = await repository.setSeries(
        book.id,
        seriesName: 'Le Cycle de Dune',
        seriesPosition: 1,
      );

      // The clock has moved forward, but the series change must keep the
      // original last-progress timestamp.
      expect(updated.updatedAt, isNot(now));
      expect(updated.updatedAt, book.updatedAt);
    });

    test('should clear the series and position with an empty name', () async {
      await repository.setSeries(
        book.id,
        seriesName: 'Le Cycle de Dune',
        seriesPosition: 1,
      );
      final cleared = await repository.setSeries(book.id, seriesName: '   ');

      expect(cleared.seriesName, isNull);
      expect(cleared.seriesPosition, isNull);
    });

    test('should throw when the book does not exist', () async {
      expect(
        () => repository.setSeries(999, seriesName: 'Le Cycle de Dune'),
        throwsStateError,
      );
    });
  });
}

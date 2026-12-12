import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mediavore/core/cache/cached_media.dart';
import 'package:mediavore/core/cache/media_cache.dart';
import 'package:mediavore/core/utils/export_import_serializer.dart';
import 'package:mediavore/features/achievements/data/models/achievement_model.dart';
import 'package:mediavore/features/books/data/datasources/book_local_data_source.dart';
import 'package:mediavore/features/books/data/models/book_model.dart';
import 'package:mediavore/features/books/data/models/book_read_model.dart';
import 'package:mediavore/features/books/data/models/book_read_record.dart';
import 'package:mediavore/features/books/data/repositories/book_library_repository_impl.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/media_details/data/datasources/media_list_local_data_source.dart';
import 'package:mediavore/features/media_details/data/models/liked_item.dart';
import 'package:mediavore/features/media_details/data/models/manual_media_model.dart';
import 'package:mediavore/features/media_details/data/models/media_list_item.dart';
import 'package:mediavore/features/media_details/data/models/notified_item_model.dart';
import 'package:mediavore/features/media_details/data/models/quick_add_item_model.dart';
import 'package:mediavore/features/media_details/data/models/quick_add_opt_out_model.dart';
import 'package:mediavore/features/media_details/data/models/seen_item_model.dart';
import 'package:mediavore/features/media_details/data/models/swipe_decision_model.dart';
import 'package:mediavore/features/media_details/data/models/user_list.dart';
import 'package:mediavore/features/search/data/datasources/media_remote_data_source.dart';
import 'package:mediavore/features/search/data/services/import_export_service.dart';
import 'package:mediavore/features/search/data/services/media_details_service.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:mocktail/mocktail.dart';

class _MockRemote extends Mock implements MediaRemoteDataSource {}

BookModel _book({
  String sourceId = 'OL893415W',
  String title = 'Dune',
  BookStatus status = BookStatus.reading,
  int currentPage = 120,
  int? pageCount = 600,
}) {
  final at = DateTime.utc(2026, 11, 20, 8);
  return BookModel()
    ..source = 'openlibrary'
    ..sourceId = sourceId
    ..isbn13 = '9780441172719'
    ..title = title
    ..authors = ['Frank Herbert']
    ..authorIds = ['OL79034A']
    ..coverUrl = 'https://covers.openlibrary.org/b/id/1-L.jpg'
    ..firstPublishYear = 1965
    ..pageCount = pageCount
    ..pageCountIsManual = true
    ..status = status
    ..currentPage = currentPage
    ..addedAt = at
    ..updatedAt = at.add(const Duration(days: 2))
    ..seriesName = 'Dune'
    ..seriesPosition = 1
    ..subjects = ['Science fiction', 'Desert']
    ..linkedMedia = ['438631:movie'];
}

List<int> _zip(Map<String, String> files) {
  final archive = Archive();
  for (final e in files.entries) {
    final bytes = utf8.encode(e.value);
    archive.addFile(ArchiveFile(e.key, bytes.length, bytes));
  }
  return ZipEncoder().encode(archive);
}

const _bookHeader =
    'source,sourceId,isbn13,title,authors,authorIds,coverUrl,firstPublishYear,'
    'pageCount,pageCountIsManual,status,currentPage,addedAt,updatedAt,'
    'seriesName,seriesPosition,subjects,linkedMedia';

void main() {
  group('ExportEnvelope books', () {
    test('should round-trip books and reads', () {
      final read = BookReadRecord(
        source: 'openlibrary',
        sourceId: 'OL893415W',
        finishedAt: DateTime.utc(2025, 3, 4, 21),
      );
      final bytes = ExportEnvelope(
        version: 1,
        exportedAt: DateTime.utc(2026, 12, 2),
        books: [_book()],
        bookReads: [read],
      ).toZipBytes();

      final parsed = ExportEnvelope.fromZipBytes(bytes);

      expect(parsed.warnings, isEmpty);
      final b = parsed.books.single;
      final expected = _book();
      expect(b.source, expected.source);
      expect(b.sourceId, expected.sourceId);
      expect(b.isbn13, expected.isbn13);
      expect(b.title, expected.title);
      expect(b.authors, expected.authors);
      expect(b.authorIds, expected.authorIds);
      expect(b.coverUrl, expected.coverUrl);
      expect(b.firstPublishYear, 1965);
      expect(b.pageCount, 600);
      expect(b.pageCountIsManual, isTrue);
      expect(b.status, BookStatus.reading);
      expect(b.currentPage, 120);
      expect(b.addedAt.isAtSameMomentAs(expected.addedAt), isTrue);
      expect(b.updatedAt.isAtSameMomentAs(expected.updatedAt), isTrue);
      expect(b.seriesName, 'Dune');
      expect(b.seriesPosition, 1);
      expect(b.subjects, expected.subjects);
      expect(b.linkedMedia, expected.linkedMedia);
      final r = parsed.bookReads.single;
      expect(r.sourceId, 'OL893415W');
      expect(r.finishedAt.isAtSameMomentAs(read.finishedAt), isTrue);
    });

    test('should round-trip a Google Books entry with its volume id', () {
      final googleBook = _book(sourceId: 'zyTCAlFPjgYC')
        ..source = 'google'
        ..coverUrl = 'https://books.google.com/thumb.jpg';
      final bytes = ExportEnvelope(
        version: 1,
        exportedAt: DateTime.utc(2026, 12, 2),
        books: [googleBook],
      ).toZipBytes();

      final parsed = ExportEnvelope.fromZipBytes(bytes);

      expect(parsed.warnings, isEmpty);
      final b = parsed.books.single;
      expect(b.source, 'google');
      expect(b.sourceId, 'zyTCAlFPjgYC');
      expect(b.isbn13, '9780441172719');
      expect(b.title, 'Dune');
    });

    test('should keep version 1 and write no book file without books', () {
      final bytes = ExportEnvelope(
        version: 1,
        exportedAt: DateTime.utc(2026, 12, 2),
        seen: [
          SeenItemModel(
            tmdbId: 550,
            type: 'movie',
            title: 'Fight Club',
            seenDate: DateTime.utc(2024),
          ),
        ],
      ).toZipBytes();
      final names = ZipDecoder().decodeBytes(bytes).map((f) => f.name);

      expect(names, isNot(contains('books.csv')));
      expect(names, isNot(contains('book_reads.csv')));
      final parsed = ExportEnvelope.fromZipBytes(bytes);
      expect(parsed.version, 1);
      expect(parsed.books, isEmpty);
      expect(parsed.warnings, isEmpty);
    });

    test('should escape formula triggers in book text cells', () {
      final book = _book(title: '=HYPERLINK("x")')
        ..authors = ['+evil', 'Ok']
        ..seriesName = '@cycle';
      final bytes = ExportEnvelope(
        version: 1,
        exportedAt: DateTime.utc(2026, 12, 2),
        books: [book],
      ).toZipBytes();
      final csvText = utf8.decode(
        ZipDecoder().decodeBytes(bytes).findFile('books.csv')!.content,
      );

      expect(csvText, contains("'=HYPERLINK"));
      expect(csvText, contains("'+evil|Ok"));
      expect(csvText, contains("'@cycle"));
      final parsed = ExportEnvelope.fromZipBytes(bytes).books.single;
      expect(parsed.title, '=HYPERLINK("x")');
      expect(parsed.authors, ['+evil', 'Ok']);
      expect(parsed.seriesName, '@cycle');
    });

    test('should skip invalid book rows with warnings', () {
      final bytes = _zip({
        'books.csv': [
          _bookHeader,
          'openlibrary,OL1W,,Bad status,,,,,300,false,abandoned,0,,,,,,',
          'openlibrary,OL2W,,Negative page,,,,,300,false,reading,-5,,,,,,',
          'openlibrary,OL3W,,Bad date,,,,,300,false,reading,5,yesterday,,,,,',
          'openlibrary,,,No id,,,,,300,false,reading,5,,,,,,',
          'openlibrary,OL4W,,Valid,,,,,300,false,read,900,,,,,,',
        ].join('\n'),
        'book_reads.csv': [
          'source,sourceId,finishedAt',
          'openlibrary,OL4W,not-a-date',
          'openlibrary,OL4W,2025-01-01T00:00:00.000Z',
        ].join('\n'),
      });

      final parsed = ExportEnvelope.fromZipBytes(bytes);

      expect(parsed.books.map((b) => b.sourceId), ['OL4W']);
      expect(parsed.books.single.currentPage, 300);
      expect(parsed.bookReads, hasLength(1));
      expect(parsed.warnings, hasLength(5));
      expect(
        parsed.warnings,
        contains('books.csv row 2: invalid status "abandoned"'),
      );
      expect(
        parsed.warnings,
        contains('books.csv row 3: invalid currentPage "-5"'),
      );
      expect(
        parsed.warnings,
        contains('books.csv row 4: invalid addedAt "yesterday"'),
      );
      expect(
        parsed.warnings,
        contains('books.csv row 5: missing source or sourceId'),
      );
      expect(
        parsed.warnings,
        contains('book_reads.csv row 2: invalid finishedAt "not-a-date"'),
      );
    });

    test('should ignore entries of unknown names, as v1.3.0 does for books', () {
      // v1.3.0 skips every entry whose name it does not know: this is what
      // lets it read an archive containing books.csv. The same rule is
      // checked here with a file this build does not know.
      final bytes = _zip({
        'meta.csv': 'version,exportedAt,source\n1,2026-12-01T00:00:00.000Z,',
        'seen.csv':
            'tmdbId,type,title,posterPath,seenDate,seasonNumber,episodeNumber,runtime,genres\n'
            '550,movie,Fight Club,,2024-01-01T00:00:00.000Z,,,,',
        'future_media.csv': 'id,whatever\n1,2',
      });

      final parsed = ExportEnvelope.fromZipBytes(bytes);

      expect(parsed.seen, hasLength(1));
      expect(parsed.warnings, isEmpty);
    });
  });

  group('ImportExportService books', () {
    const dirPath = 'test/tmp_export_import_books';
    late Isar isar;
    late ImportExportService service;
    late BookLibraryRepositoryImpl library;

    setUpAll(() async {
      await Isar.initializeIsarCore(download: true);
    });

    setUp(() async {
      final dir = Directory(dirPath);
      if (dir.existsSync()) dir.deleteSync(recursive: true);
      dir.createSync(recursive: true);
      isar = await Isar.open([
        UserListSchema,
        MediaListItemSchema,
        SeenItemModelSchema,
        LikedItemSchema,
        NotifiedItemModelSchema,
        QuickAddItemModelSchema,
        QuickAddOptOutModelSchema,
        SwipeDecisionModelSchema,
        AchievementModelSchema,
        ManualMediaModelSchema,
        CachedMediaSchema,
        CachedActorProfileSchema,
        CachedSeasonSchema,
        BookModelSchema,
        BookReadModelSchema,
      ], directory: dirPath);
      service = ImportExportService(
        localDataSource: MediaListLocalDataSource(isar),
        details: MediaDetailsService(
          remoteDataSource: _MockRemote(),
          cache: MediaCache(isar),
        ),
        bookDataSource: BookLocalDataSource(isar),
      );
      library = BookLibraryRepositoryImpl(isar);
    });

    tearDown(() async {
      await isar.close(deleteFromDisk: true);
      final dir = Directory(dirPath);
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    const dune = Book(
      openLibraryKey: '/works/OL893415W',
      title: 'Dune',
      pageCount: 600,
    );
    const hyperion = Book(
      openLibraryKey: '/works/OL1W',
      title: 'Hyperion',
      pageCount: 480,
    );

    Future<Map<String, (BookStatus, int, int)>> snapshot() async => {
      for (final b in await library.getBooks())
        b.sourceId: (b.status, b.currentPage, b.readCount),
    };

    test(
      'should restore books, statuses, pages and reads on replace',
      () async {
        final d = await library.addBook(dune);
        await library.addRead(d.id, finishedAt: DateTime.utc(2020));
        await library.setStatus(d.id, BookStatus.reading);
        await library.setCurrentPage(d.id, 210);
        await library.addBook(hyperion);
        final before = await snapshot();

        final bytes = await service.exportAllData();
        await isar.writeTxn(() async {
          await isar.bookModels.clear();
          await isar.bookReadModels.clear();
        });
        await library.addBook(
          const Book(openLibraryKey: 'OL9W', title: 'Gone'),
        );
        await service.importAllData(bytes, mode: ImportMode.replace);

        expect(await snapshot(), before);
        expect(before['OL893415W'], (BookStatus.reading, 210, 1));
      },
    );

    test(
      'should keep the furthest progress and dedupe reads on merge',
      () async {
        final d = await library.addBook(dune);
        await library.setCurrentPage(d.id, 300);
        await library.addRead(d.id, finishedAt: DateTime.utc(2020));
        final bytes = await service.exportAllData();

        // Local copy moves back, and gets one more read.
        await library.setStatus(d.id, BookStatus.reading);
        await library.setCurrentPage(d.id, 40);
        await library.addRead(d.id, finishedAt: DateTime.utc(2022));
        await library.setStatus(d.id, BookStatus.reading);
        await library.setCurrentPage(d.id, 40);

        await service.importAllData(bytes, mode: ImportMode.merge);

        final book = (await library.getBooks()).single;
        expect(book.currentPage, 600);
        expect(book.status, BookStatus.read);
        expect(book.reads.map((r) => r.finishedAt.toUtc()), [
          DateTime.utc(2020),
          DateTime.utc(2022),
        ]);
      },
    );

    test('should clamp merged progress to the local page count', () async {
      final d = await library.addBook(dune);
      await library.setCurrentPage(d.id, 500);
      final bytes = await service.exportAllData();
      await library.setStatus(d.id, BookStatus.toRead);
      await library.setPageCount(d.id, 412);

      await service.importAllData(bytes, mode: ImportMode.merge);

      final book = (await library.getBooks()).single;
      expect(book.pageCount, 412);
      expect(book.currentPage, 412);
      expect(book.status, BookStatus.read);
    });

    test('should not duplicate a known book on append', () async {
      final d = await library.addBook(dune);
      await library.addRead(d.id, finishedAt: DateTime.utc(2020));
      final bytes = await service.exportAllData();

      await service.importAllData(bytes);

      final book = (await library.getBooks()).single;
      expect(book.readCount, 2);
      expect(await isar.bookModels.count(), 1);
    });

    test('should skip reads of books absent locally and from the file', () async {
      final bytes = _zip({
        'book_reads.csv':
            'source,sourceId,finishedAt\nopenlibrary,OL404W,2025-01-01T00:00:00.000Z',
      });

      await service.importAllData(bytes, mode: ImportMode.merge);

      expect(await isar.bookReadModels.count(), 0);
    });

    test(
      'should keep local books when the archive has none on replace',
      () async {
        await library.addBook(dune);
        final bytes = _zip({
          'seen.csv':
              'tmdbId,type,title,posterPath,seenDate,seasonNumber,episodeNumber,runtime,genres\n'
              '-1,movie,Local,,2024-01-01T00:00:00.000Z,,,90,Drama',
        });

        await service.importAllData(bytes, mode: ImportMode.replace);

        expect(await isar.bookModels.count(), 1);
      },
    );
  });
}

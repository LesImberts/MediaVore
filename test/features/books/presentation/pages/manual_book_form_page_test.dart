import 'dart:async';
import 'dart:io' as io;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/constants/storage_keys.dart';
import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/core/security/google_books_key_store.dart';
import 'package:mediavore/core/widgets/app_message.dart';
import 'package:mediavore/core/widgets/code_scanner_sheet.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/presentation/pages/manual_book_form_page.dart';
import 'package:mediavore/features/books/presentation/widgets/book_cover.dart';
import 'package:mediavore/features/settings/presentation/pages/google_books_key_page.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/fake_image_cache.dart';
import '../../../../helpers/mocks.dart';
import '../../../../helpers/pump_app.dart';

const _isbn13 = '9782070368228';

const _stranger = Book(
  title: "L'Étranger",
  authors: ['Albert Camus'],
  isbn: _isbn13,
  pageCount: 168,
);

const _coverUrl = 'https://covers.openlibrary.org/b/isbn/9782070368228-L.jpg';

const _strangerWithCover = Book(
  title: "L'Étranger",
  authors: ['Albert Camus'],
  isbn: _isbn13,
  pageCount: 168,
  coverUrl: _coverUrl,
);

const _linkBookWithCover = Book(
  title: 'Dune',
  authors: ['Frank Herbert'],
  coverUrl: 'https://example.org/dune.jpg',
);

LibraryBook _libraryBook({required String source, required String sourceId}) {
  return LibraryBook(
    id: 1,
    source: source,
    sourceId: sourceId,
    title: _stranger.title,
    authors: _stranger.authors,
    pageCount: _stranger.pageCount,
    status: BookStatus.toRead,
    currentPage: 0,
    addedAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );
}

void main() {
  late MockBookLibraryRepository library;
  late MockBookRepository bookRepo;
  late MockBookLinkResolver linkResolver;
  late io.Directory imageScratch;

  setUpAll(() async {
    registerFallbackValue(_stranger);
    registerFallbackValue(BookStatus.toRead);
    // Covers the preview: images are served from the scratch dir, without
    // network or sqflite. Reading the default would build the real
    // `DefaultCacheManager`, unavailable in widget tests.
    imageScratch = await io.Directory.systemTemp.createTemp(
      'mediavore_cover_test_',
    );
    CachedNetworkImageProvider.defaultCacheManager = fakeImageCacheManager(
      FakeImageService(),
      imageScratch,
    );
  });

  tearDownAll(() async {
    await imageScratch.delete(recursive: true);
  });

  setUp(() {
    library = MockBookLibraryRepository();
    bookRepo = MockBookRepository();
    linkResolver = MockBookLinkResolver();
  });

  tearDown(appMessageController.dismiss);

  /// Pushes the form over a base page with injected repositories, so that
  /// popping it can be observed.
  Future<void> pumpForm(
    WidgetTester tester, {
    CodeScannerBuilder? scannerBuilder,
    String? initialTitle,
    GoogleBooksKeyStore? googleBooksKeyStore,
    SharedPreferences? prefs,
  }) async {
    await tester.pumpWidget(
      testApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push<LibraryBook>(
              MaterialPageRoute<LibraryBook>(
                builder: (_) => ManualBookFormPage(
                  repository: library,
                  bookRepository: bookRepo,
                  linkResolver: linkResolver,
                  initialTitle: initialTitle,
                  scannerBuilder: scannerBuilder,
                  googleBooksKeyStore: googleBooksKeyStore,
                  prefs: prefs,
                ),
              ),
            ),
            child: const Text('Open form'),
          ),
        ),
        builder: (context, child) => AppMessageHost(child: child!),
      ),
    );
    await tester.tap(find.text('Open form'));
    await tester.pumpAndSettle();
  }

  void mockFindMatchingNull() {
    when(
      () => library.findMatching(
        source: any(named: 'source'),
        sourceId: any(named: 'sourceId'),
        isbn13: any(named: 'isbn13'),
      ),
    ).thenAnswer((_) async => null);
  }

  void mockAdd() {
    when(
      () => library.addBook(
        any(),
        source: any(named: 'source'),
        sourceId: any(named: 'sourceId'),
        status: any(named: 'status'),
      ),
    ).thenAnswer((invocation) async {
      return _libraryBook(
        source: invocation.namedArguments[#source] as String,
        sourceId: invocation.namedArguments[#sourceId] as String,
      );
    });
  }

  /// Stubs the manual save, which passes no status.
  void mockAddManual() {
    when(
      () => library.addBook(
        any(),
        source: any(named: 'source'),
        sourceId: any(named: 'sourceId'),
      ),
    ).thenAnswer((invocation) async {
      return _libraryBook(
        source: invocation.namedArguments[#source] as String,
        sourceId: invocation.namedArguments[#sourceId] as String,
      );
    });
  }

  Future<void> enterIsbn(WidgetTester tester, String isbn) async {
    await tester.enterText(find.byKey(ManualBookFormPage.isbnFieldKey), isbn);
  }

  Future<void> enterCover(WidgetTester tester, String value) async {
    await tester.enterText(find.byKey(ManualBookFormPage.coverFieldKey), value);
  }

  /// Fills the required title and taps save, scrolling the button into view.
  Future<void> saveWithTitle(WidgetTester tester, String title) async {
    await tester.enterText(find.byKey(ManualBookFormPage.titleFieldKey), title);
    await tester.ensureVisible(find.byKey(ManualBookFormPage.saveButtonKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ManualBookFormPage.saveButtonKey));
    await tester.pumpAndSettle();
  }

  /// The single [Book] the manual save handed to the repository.
  Book savedBook() {
    final calls = verify(
      () => library.addBook(
        captureAny(),
        source: any(named: 'source'),
        sourceId: any(named: 'sourceId'),
      ),
    ).captured;
    expect(calls, hasLength(1));
    return calls.single as Book;
  }

  group('save', () {
    const message = 'Already in your library';

    Future<void> save(WidgetTester tester) async {
      await pumpForm(tester, initialTitle: _stranger.title);
      await enterIsbn(tester, _isbn13);
      await tester.ensureVisible(find.byKey(ManualBookFormPage.saveButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ManualBookFormPage.saveButtonKey));
      await tester.pumpAndSettle();
    }

    testWidgets('should say so when the ISBN is already in the library', (
      tester,
    ) async {
      when(
        () => library.addBook(
          any(),
          source: any(named: 'source'),
          sourceId: any(named: 'sourceId'),
          status: any(named: 'status'),
        ),
      ).thenAnswer(
        (_) async => _libraryBook(source: 'openlibrary', sourceId: 'OL1W'),
      );

      await save(tester);

      expect(find.byType(ManualBookFormPage), findsNothing);
      expect(find.text(message), findsOneWidget);
    });

    testWidgets('should close silently when the book is new', (tester) async {
      mockAdd();

      await save(tester);

      expect(find.byType(ManualBookFormPage), findsNothing);
      expect(find.text(message), findsNothing);
    });
  });

  group('ISBN lookup', () {
    testWidgets(
      'should show the invalid ISBN error and not fetch when the ISBN is invalid',
      (tester) async {
        await pumpForm(tester);
        await enterIsbn(tester, '12345');
        await tester.tap(find.byKey(ManualBookFormPage.isbnLookupKey));
        await tester.pumpAndSettle();

        expect(find.text('Invalid ISBN'), findsOneWidget);
        verifyNever(() => bookRepo.fetchBookByIsbn(any()));
        expect(find.byType(ManualBookFormPage), findsOneWidget);
      },
    );

    testWidgets(
      'should hint and not fetch when the lookup is tapped on an empty ISBN',
      (tester) async {
        await pumpForm(tester);
        await tester.tap(find.byKey(ManualBookFormPage.isbnLookupKey));
        await tester.pumpAndSettle();

        expect(find.text('Enter an ISBN to look up'), findsOneWidget);
        verifyNever(() => bookRepo.fetchBookByIsbn(any()));
        expect(find.byType(ManualBookFormPage), findsOneWidget);
      },
    );

    testWidgets('should convert an ISBN-10 to ISBN-13 before fetching', (
      tester,
    ) async {
      when(() => bookRepo.fetchBookByIsbn(any())).thenAnswer((_) async => null);
      await pumpForm(tester);
      await enterIsbn(tester, '207036822X');
      await tester.tap(find.byKey(ManualBookFormPage.isbnLookupKey));
      await tester.pumpAndSettle();

      verify(() => bookRepo.fetchBookByIsbn(_isbn13)).called(1);
      expect(
        find.text('No book found for this ISBN, fill the form by hand'),
        findsOneWidget,
      );
    });

    testWidgets(
      'should show a progress indicator and run a single lookup at a time',
      (tester) async {
        final pending = Completer<Book?>();
        when(
          () => bookRepo.fetchBookByIsbn(any()),
        ).thenAnswer((_) => pending.future);
        await pumpForm(tester);
        await enterIsbn(tester, _isbn13);
        await tester.tap(find.byKey(ManualBookFormPage.isbnLookupKey));
        await tester.pump();

        // A second tap cannot start another lookup while the first runs.
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.byKey(ManualBookFormPage.isbnLookupKey), findsNothing);
        expect(find.byKey(ManualBookFormPage.isbnScanKey), findsNothing);
        verify(() => bookRepo.fetchBookByIsbn(_isbn13)).called(1);

        pending.complete(null);
        await tester.pumpAndSettle();
        expect(
          find.text('No book found for this ISBN, fill the form by hand'),
          findsOneWidget,
        );
        // No second lookup ran: the buttons are back and the lookup stayed
        // unique.
        expect(find.byKey(ManualBookFormPage.isbnLookupKey), findsOneWidget);
        expect(find.byKey(ManualBookFormPage.isbnScanKey), findsOneWidget);
      },
    );

    testWidgets(
      'should say no book was found and keep the form when nothing matches',
      (tester) async {
        when(
          () => bookRepo.fetchBookByIsbn(any()),
        ).thenAnswer((_) async => null);
        await pumpForm(tester);
        await enterIsbn(tester, _isbn13);
        await tester.tap(find.byKey(ManualBookFormPage.isbnLookupKey));
        await tester.pumpAndSettle();

        expect(
          find.text('No book found for this ISBN, fill the form by hand'),
          findsOneWidget,
        );
        expect(find.byType(ManualBookFormPage), findsOneWidget);
        verifyNever(
          () => library.addBook(
            any(),
            source: any(named: 'source'),
            sourceId: any(named: 'sourceId'),
            status: any(named: 'status'),
          ),
        );
      },
    );

    testWidgets(
      'should show an error message and keep the form usable when the lookup fails',
      (tester) async {
        when(
          () => bookRepo.fetchBookByIsbn(any()),
        ).thenThrow(const NetworkException('offline'));
        await pumpForm(tester);
        await enterIsbn(tester, _isbn13);
        await tester.tap(find.byKey(ManualBookFormPage.isbnLookupKey));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Could not look up this ISBN. Check your connection and try again.',
          ),
          findsOneWidget,
        );
        expect(find.byType(ManualBookFormPage), findsOneWidget);
        // The lookup button is back, so the user can retry.
        expect(find.byKey(ManualBookFormPage.isbnLookupKey), findsOneWidget);
      },
    );
  });

  group('found book', () {
    testWidgets(
      'should add the found book to the library and close when adding it',
      (tester) async {
        when(
          () => bookRepo.fetchBookByIsbn(any()),
        ).thenAnswer((_) async => _stranger);
        mockFindMatchingNull();
        mockAdd();
        await pumpForm(tester);
        await enterIsbn(tester, _isbn13);
        await tester.tap(find.byKey(ManualBookFormPage.isbnLookupKey));
        await tester.pumpAndSettle();

        // The dialog explains that the book is in the catalogue, showing the
        // title and the authors.
        expect(find.text("L'Étranger"), findsOneWidget);
        expect(find.text('Albert Camus'), findsOneWidget);
        expect(
          find.text(
            'This book is in the catalogue: add it directly or use it to fill '
            'the form.',
          ),
          findsOneWidget,
        );

        await tester.tap(find.text('Add this book'));
        await tester.pumpAndSettle();

        // Added like any Open Library result (source isbn, key is the ISBN).
        verify(
          () => library.addBook(
            any(),
            source: 'isbn',
            sourceId: _isbn13,
            status: BookStatus.toRead,
          ),
        ).called(1);
        expect(find.byType(ManualBookFormPage), findsNothing);
      },
    );

    testWidgets(
      'should report and close with the existing book when it is already in the library',
      (tester) async {
        when(
          () => bookRepo.fetchBookByIsbn(any()),
        ).thenAnswer((_) async => _stranger);
        when(
          () => library.findMatching(
            source: any(named: 'source'),
            sourceId: any(named: 'sourceId'),
            isbn13: any(named: 'isbn13'),
          ),
        ).thenAnswer(
          (_) async => _libraryBook(source: 'isbn', sourceId: _isbn13),
        );
        await pumpForm(tester);
        await enterIsbn(tester, _isbn13);
        await tester.tap(find.byKey(ManualBookFormPage.isbnLookupKey));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add this book'));
        await tester.pumpAndSettle();

        verify(
          () => library.findMatching(
            source: 'isbn',
            sourceId: _isbn13,
            isbn13: _isbn13,
          ),
        ).called(1);
        verifyNever(
          () => library.addBook(
            any(),
            source: any(named: 'source'),
            sourceId: any(named: 'sourceId'),
            status: any(named: 'status'),
          ),
        );
        expect(find.text('Already in your library'), findsOneWidget);
        expect(find.byType(ManualBookFormPage), findsNothing);
      },
    );

    testWidgets(
      'should fill the empty fields without saving when filling the form',
      (tester) async {
        when(
          () => bookRepo.fetchBookByIsbn(any()),
        ).thenAnswer((_) async => _stranger);
        await pumpForm(tester);
        await enterIsbn(tester, _isbn13);
        await tester.tap(find.byKey(ManualBookFormPage.isbnLookupKey));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Fill the form'));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<TextFormField>(
                find.byKey(ManualBookFormPage.titleFieldKey),
              )
              .controller!
              .text,
          "L'Étranger",
        );
        expect(
          tester
              .widget<TextFormField>(
                find.byKey(ManualBookFormPage.authorsFieldKey),
              )
              .controller!
              .text,
          'Albert Camus',
        );
        expect(
          tester
              .widget<TextFormField>(
                find.byKey(ManualBookFormPage.pagesFieldKey),
              )
              .controller!
              .text,
          '168',
        );
        verifyNever(
          () => library.addBook(
            any(),
            source: any(named: 'source'),
            sourceId: any(named: 'sourceId'),
            status: any(named: 'status'),
          ),
        );
        expect(find.byType(ManualBookFormPage), findsOneWidget);
      },
    );

    testWidgets(
      'should fill the cover field when the found book has one and save it',
      (tester) async {
        when(
          () => bookRepo.fetchBookByIsbn(any()),
        ).thenAnswer((_) async => _strangerWithCover);
        mockAddManual();
        await pumpForm(tester);
        await enterIsbn(tester, _isbn13);
        await tester.tap(find.byKey(ManualBookFormPage.isbnLookupKey));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Fill the form'));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<TextFormField>(
                find.byKey(ManualBookFormPage.coverFieldKey),
              )
              .controller!
              .text,
          _coverUrl,
        );

        await tester.ensureVisible(
          find.byKey(ManualBookFormPage.saveButtonKey),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ManualBookFormPage.saveButtonKey));
        await tester.pumpAndSettle();

        expect(savedBook().coverUrl, _coverUrl);
        expect(find.byType(ManualBookFormPage), findsNothing);
      },
    );
  });

  group('barcode scan', () {
    testWidgets(
      'should fill and look up an ISBN barcode while ignoring other EAN codes',
      (tester) async {
        when(
          () => bookRepo.fetchBookByIsbn(any()),
        ).thenAnswer((_) async => _stranger);
        await pumpForm(
          tester,
          scannerBuilder: (context, onCode) => Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton(
                onPressed: () => onCode('3017620422003'),
                child: const Text('scan other'),
              ),
              TextButton(
                onPressed: () => onCode(_isbn13),
                child: const Text('scan isbn'),
              ),
            ],
          ),
        );

        await tester.tap(find.byKey(ManualBookFormPage.isbnScanKey));
        await tester.pumpAndSettle();

        // A non-ISBN EAN code keeps the sheet open and does not trigger a lookup.
        await tester.tap(find.text('scan other'));
        await tester.pumpAndSettle();
        expect(find.text('scan isbn'), findsOneWidget);
        verifyNever(() => bookRepo.fetchBookByIsbn('3017620422003'));

        await tester.tap(find.text('scan isbn'));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<TextFormField>(
                find.byKey(ManualBookFormPage.isbnFieldKey),
              )
              .controller!
              .text,
          _isbn13,
        );
        verify(() => bookRepo.fetchBookByIsbn(_isbn13)).called(1);
        expect(find.text("L'Étranger"), findsOneWidget);
      },
    );
  });

  group('link prefill', () {
    testWidgets('should show the link field above the title', (tester) async {
      await pumpForm(tester);

      final linkBox = tester.getTopLeft(
        find.byKey(ManualBookFormPage.linkFieldKey),
      );
      final titleBox = tester.getTopLeft(
        find.byKey(ManualBookFormPage.titleFieldKey),
      );
      expect(linkBox.dy, lessThan(titleBox.dy));
      expect(
        find.text('Link (Babelio, publisher, Wikipedia…)'),
        findsOneWidget,
      );
    });

    testWidgets(
      'should hint and not resolve when the fill button is tapped on an empty '
      'link',
      (tester) async {
        await pumpForm(tester);
        await tester.tap(find.byKey(ManualBookFormPage.linkFillKey));
        await tester.pumpAndSettle();

        expect(find.text('Paste a link'), findsOneWidget);
        verifyNever(() => linkResolver.resolve(any()));
      },
    );

    testWidgets('should fill the empty fields and confirm', (tester) async {
      when(
        () => linkResolver.resolve(any()),
      ).thenAnswer((_) async => _stranger);
      when(() => bookRepo.fetchBookByIsbn(any())).thenAnswer((_) async => null);
      await pumpForm(tester);
      await tester.enterText(
        find.byKey(ManualBookFormPage.linkFieldKey),
        'https://www.babelio.com/livres/Camus-Letranger/3874',
      );
      await tester.tap(find.byKey(ManualBookFormPage.linkFillKey));
      await tester.pumpAndSettle();

      verify(
        () => linkResolver.resolve(
          'https://www.babelio.com/livres/Camus-Letranger/3874',
        ),
      ).called(1);
      expect(
        tester
            .widget<TextFormField>(find.byKey(ManualBookFormPage.titleFieldKey))
            .controller!
            .text,
        "L'Étranger",
      );
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(ManualBookFormPage.authorsFieldKey),
            )
            .controller!
            .text,
        'Albert Camus',
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(ManualBookFormPage.pagesFieldKey))
            .controller!
            .text,
        '168',
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(ManualBookFormPage.isbnFieldKey))
            .controller!
            .text,
        _isbn13,
      );
      expect(find.text('Form filled from the link'), findsOneWidget);
      // The chained ISBN lookup is quiet: nothing found stays silent.
      verify(() => bookRepo.fetchBookByIsbn(_isbn13)).called(1);
      expect(
        find.text('No book found for this ISBN, fill the form by hand'),
        findsNothing,
      );
    });

    testWidgets('should fill from the link on submit of the field', (
      tester,
    ) async {
      when(
        () => linkResolver.resolve(any()),
      ).thenAnswer((_) async => const Book(title: 'Just a title'));
      await pumpForm(tester);
      await tester.enterText(
        find.byKey(ManualBookFormPage.linkFieldKey),
        'https://example.org/book',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<TextFormField>(find.byKey(ManualBookFormPage.titleFieldKey))
            .controller!
            .text,
        'Just a title',
      );
      verify(() => linkResolver.resolve('https://example.org/book')).called(1);
    });

    testWidgets('should overwrite the initial title placeholder', (
      tester,
    ) async {
      when(
        () => linkResolver.resolve(any()),
      ).thenAnswer((_) async => _stranger);
      when(() => bookRepo.fetchBookByIsbn(any())).thenAnswer((_) async => null);
      await pumpForm(tester, initialTitle: 'Unknown title');
      await tester.enterText(
        find.byKey(ManualBookFormPage.linkFieldKey),
        'https://example.org/book',
      );
      await tester.tap(find.byKey(ManualBookFormPage.linkFillKey));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<TextFormField>(find.byKey(ManualBookFormPage.titleFieldKey))
            .controller!
            .text,
        "L'Étranger",
      );
    });

    testWidgets('should not overwrite fields the user already filled', (
      tester,
    ) async {
      when(
        () => linkResolver.resolve(any()),
      ).thenAnswer((_) async => _stranger);
      when(() => bookRepo.fetchBookByIsbn(any())).thenAnswer((_) async => null);
      await pumpForm(tester);
      await tester.enterText(
        find.byKey(ManualBookFormPage.titleFieldKey),
        'My title',
      );
      await tester.enterText(
        find.byKey(ManualBookFormPage.linkFieldKey),
        'https://example.org/book',
      );
      await tester.tap(find.byKey(ManualBookFormPage.linkFillKey));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<TextFormField>(find.byKey(ManualBookFormPage.titleFieldKey))
            .controller!
            .text,
        'My title',
      );
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(ManualBookFormPage.authorsFieldKey),
            )
            .controller!
            .text,
        'Albert Camus',
      );
    });

    testWidgets('should fill the cover field from the link when empty', (
      tester,
    ) async {
      when(
        () => linkResolver.resolve(any()),
      ).thenAnswer((_) async => _linkBookWithCover);
      await pumpForm(tester);
      await tester.enterText(
        find.byKey(ManualBookFormPage.linkFieldKey),
        'https://example.org/book',
      );
      await tester.tap(find.byKey(ManualBookFormPage.linkFillKey));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<TextFormField>(find.byKey(ManualBookFormPage.coverFieldKey))
            .controller!
            .text,
        'https://example.org/dune.jpg',
      );
    });

    testWidgets('should not overwrite a cover the user already typed', (
      tester,
    ) async {
      when(
        () => linkResolver.resolve(any()),
      ).thenAnswer((_) async => _linkBookWithCover);
      await pumpForm(tester);
      await enterCover(tester, 'https://mine.example/cover.jpg');
      await tester.enterText(
        find.byKey(ManualBookFormPage.linkFieldKey),
        'https://example.org/book',
      );
      await tester.tap(find.byKey(ManualBookFormPage.linkFillKey));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<TextFormField>(find.byKey(ManualBookFormPage.coverFieldKey))
            .controller!
            .text,
        'https://mine.example/cover.jpg',
      );
    });

    testWidgets('should show a progress indicator while resolving', (
      tester,
    ) async {
      final pending = Completer<Book>();
      when(() => linkResolver.resolve(any())).thenAnswer((_) => pending.future);
      when(() => bookRepo.fetchBookByIsbn(any())).thenAnswer((_) async => null);
      await pumpForm(tester);
      await tester.enterText(
        find.byKey(ManualBookFormPage.linkFieldKey),
        'https://example.org/book',
      );
      await tester.tap(find.byKey(ManualBookFormPage.linkFillKey));
      await tester.pump();

      // While the link resolves the fill button becomes a spinner, and a
      // second tap cannot start another resolution.
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byKey(ManualBookFormPage.linkFillKey), findsNothing);
      verify(() => linkResolver.resolve(any())).called(1);

      pending.complete(_stranger);
      await tester.pumpAndSettle();
      expect(find.byKey(ManualBookFormPage.linkFillKey), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byKey(ManualBookFormPage.titleFieldKey))
            .controller!
            .text,
        "L'Étranger",
      );
    });

    testWidgets('should flag an invalid link and keep the form', (
      tester,
    ) async {
      when(() => linkResolver.resolve(any())).thenThrow(
        const BookLinkException(
          BookLinkFailure.invalidUrl,
          'Invalid book link',
        ),
      );
      await pumpForm(tester);
      await tester.enterText(
        find.byKey(ManualBookFormPage.linkFieldKey),
        'nope',
      );
      await tester.tap(find.byKey(ManualBookFormPage.linkFillKey));
      await tester.pumpAndSettle();

      expect(find.text('This is not a valid link'), findsOneWidget);
      // Typing clears the error, like the ISBN field.
      await tester.enterText(
        find.byKey(ManualBookFormPage.linkFieldKey),
        'https://example.org/other',
      );
      await tester.pump();
      expect(find.text('This is not a valid link'), findsNothing);
    });

    testWidgets(
      'should report a page without book information as a message and keep '
      'the form untouched',
      (tester) async {
        when(() => linkResolver.resolve(any())).thenThrow(
          const BookLinkException(BookLinkFailure.noMetadata, 'No metadata'),
        );
        await pumpForm(tester);
        await tester.enterText(
          find.byKey(ManualBookFormPage.linkFieldKey),
          'https://example.org/bare',
        );
        await tester.tap(find.byKey(ManualBookFormPage.linkFillKey));
        await tester.pumpAndSettle();

        // noMetadata is an app message, not a field error: nothing was filled.
        expect(
          find.text('No book information in this page, fill the form by hand'),
          findsOneWidget,
        );
        final linkDecorator = tester.widget<InputDecorator>(
          find.descendant(
            of: find.byKey(ManualBookFormPage.linkFieldKey),
            matching: find.byType(InputDecorator),
          ),
        );
        expect(linkDecorator.decoration.errorText, isNull);
        expect(
          tester
              .widget<TextFormField>(
                find.byKey(ManualBookFormPage.titleFieldKey),
              )
              .controller!
              .text,
          isEmpty,
        );
        expect(find.byType(ManualBookFormPage), findsOneWidget);
      },
    );

    testWidgets('should report a missing page as a message', (tester) async {
      when(() => linkResolver.resolve(any())).thenThrow(
        const BookLinkException(BookLinkFailure.notFound, 'Not found'),
      );
      await pumpForm(tester);
      await tester.enterText(
        find.byKey(ManualBookFormPage.linkFieldKey),
        'https://example.org/gone',
      );
      await tester.tap(find.byKey(ManualBookFormPage.linkFillKey));
      await tester.pumpAndSettle();

      expect(find.text('No book found at this link'), findsOneWidget);
      expect(find.text('This is not a valid link'), findsNothing);
      verify(() => linkResolver.resolve(any())).called(1);
    });

    testWidgets('should report a network failure as a message', (tester) async {
      when(
        () => linkResolver.resolve(any()),
      ).thenThrow(const BookLinkException(BookLinkFailure.network, 'Offline'));
      await pumpForm(tester);
      await tester.enterText(
        find.byKey(ManualBookFormPage.linkFieldKey),
        'https://example.org/book',
      );
      await tester.tap(find.byKey(ManualBookFormPage.linkFillKey));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Could not fetch this link. Check your connection and try again.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('should offer the book found by the chained ISBN lookup', (
      tester,
    ) async {
      when(
        () => linkResolver.resolve(any()),
      ).thenAnswer((_) async => _stranger);
      when(
        () => bookRepo.fetchBookByIsbn(any()),
      ).thenAnswer((_) async => _stranger);
      await pumpForm(tester);
      await tester.enterText(
        find.byKey(ManualBookFormPage.linkFieldKey),
        'https://openlibrary.org/isbn/9782070368228',
      );
      await tester.tap(find.byKey(ManualBookFormPage.linkFillKey));
      await tester.pumpAndSettle();

      verify(() => bookRepo.fetchBookByIsbn(_isbn13)).called(1);
      expect(find.text('Form filled from the link'), findsOneWidget);
      // The quiet lookup found the book and opened the add-or-fill dialog.
      expect(
        find.text(
          'This book is in the catalogue: add it directly or use it to fill '
          'the form.',
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'should stay silent when the chained ISBN lookup fails after a fill',
      (tester) async {
        when(
          () => linkResolver.resolve(any()),
        ).thenAnswer((_) async => _stranger);
        when(
          () => bookRepo.fetchBookByIsbn(any()),
        ).thenThrow(const NetworkException('offline'));
        await pumpForm(tester);
        await tester.enterText(
          find.byKey(ManualBookFormPage.linkFieldKey),
          'https://example.org/book',
        );
        await tester.tap(find.byKey(ManualBookFormPage.linkFillKey));
        await tester.pumpAndSettle();

        verify(() => bookRepo.fetchBookByIsbn(_isbn13)).called(1);
        expect(find.text('Form filled from the link'), findsOneWidget);
        // The chained lookup is quiet: a lookup error shows no error message.
        expect(
          find.text(
            'Could not look up this ISBN. Check your connection and try again.',
          ),
          findsNothing,
        );
        expect(find.byType(ManualBookFormPage), findsOneWidget);
      },
    );
  });

  group('Google Books fallback', () {
    late FakeGoogleBooksKeyStore keyStore;

    setUp(() {
      keyStore = FakeGoogleBooksKeyStore();
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('should report a quota error and keep the form editable', (
      tester,
    ) async {
      when(
        () => bookRepo.fetchBookByIsbn(any()),
      ).thenThrow(const QuotaExceededException('Google Books', 'quota'));
      await pumpForm(tester);
      await enterIsbn(tester, _isbn13);
      await tester.tap(find.byKey(ManualBookFormPage.isbnLookupKey));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'The Google Books lookup quota is used up. Try again in a '
          'few minutes.',
        ),
        findsOneWidget,
      );
      expect(find.byType(ManualBookFormPage), findsOneWidget);
      expect(find.byKey(ManualBookFormPage.isbnLookupKey), findsOneWidget);
    });

    testWidgets('should report an invalid key and keep the form editable', (
      tester,
    ) async {
      when(
        () => bookRepo.fetchBookByIsbn(any()),
      ).thenThrow(const InvalidApiKeyException('bad key'));
      await pumpForm(tester);
      await enterIsbn(tester, _isbn13);
      await tester.tap(find.byKey(ManualBookFormPage.isbnLookupKey));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Your Google Books API key was rejected. Check it in your settings '
          'and try again.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(ManualBookFormPage.isbnLookupKey), findsOneWidget);
    });

    testWidgets('should offer to add a key after a miss when none is set', (
      tester,
    ) async {
      when(() => bookRepo.fetchBookByIsbn(any())).thenAnswer((_) async => null);
      final prefs = await SharedPreferences.getInstance();
      await pumpForm(tester, googleBooksKeyStore: keyStore, prefs: prefs);
      await enterIsbn(tester, _isbn13);
      await tester.tap(find.byKey(ManualBookFormPage.isbnLookupKey));
      await tester.pumpAndSettle();

      expect(find.text('Add a Google Books API key?'), findsOneWidget);
      expect(find.text("Don't ask me again"), findsOneWidget);
    });

    testWidgets('should persist the dismissal and never ask again', (
      tester,
    ) async {
      when(() => bookRepo.fetchBookByIsbn(any())).thenAnswer((_) async => null);
      final prefs = await SharedPreferences.getInstance();
      await pumpForm(tester, googleBooksKeyStore: keyStore, prefs: prefs);
      await enterIsbn(tester, _isbn13);
      await tester.tap(find.byKey(ManualBookFormPage.isbnLookupKey));
      await tester.pumpAndSettle();

      await tester.tap(find.text("Don't ask me again"));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();

      expect(prefs.getBool(StorageKeys.googleBooksKeyPromptDismissed), isTrue);

      // A later miss shows the plain message, without the dialog.
      await tester.tap(find.byKey(ManualBookFormPage.isbnLookupKey));
      await tester.pumpAndSettle();
      expect(find.text('Add a Google Books API key?'), findsNothing);
      expect(
        find.text('No book found for this ISBN, fill the form by hand'),
        findsOneWidget,
      );
    });

    testWidgets('should retry the lookup after saving a key in the dialog', (
      tester,
    ) async {
      when(() => bookRepo.fetchBookByIsbn(any())).thenAnswer((_) async => null);
      final prefs = await SharedPreferences.getInstance();
      await pumpForm(tester, googleBooksKeyStore: keyStore, prefs: prefs);
      await enterIsbn(tester, _isbn13);
      await tester.tap(find.byKey(ManualBookFormPage.isbnLookupKey));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add a key'));
      await tester.pumpAndSettle();
      expect(find.byType(GoogleBooksKeyPage), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('google_books_key_field')),
        'new-key',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('google_books_key_save')));
      await tester.pumpAndSettle();

      expect(find.byType(GoogleBooksKeyPage), findsNothing);
      expect(find.byType(ManualBookFormPage), findsOneWidget);
      // The lookup ran once for the miss and once after saving the key.
      verify(() => bookRepo.fetchBookByIsbn(_isbn13)).called(2);
      expect(keyStore.value, 'new-key');
    });

    testWidgets('should not ask again when a key is already set', (
      tester,
    ) async {
      await keyStore.save('existing-key');
      when(() => bookRepo.fetchBookByIsbn(any())).thenAnswer((_) async => null);
      await pumpForm(tester, googleBooksKeyStore: keyStore);
      await enterIsbn(tester, _isbn13);
      await tester.tap(find.byKey(ManualBookFormPage.isbnLookupKey));
      await tester.pumpAndSettle();

      expect(find.text('Add a Google Books API key?'), findsNothing);
      expect(
        find.text('No book found for this ISBN, fill the form by hand'),
        findsOneWidget,
      );
    });
  });

  group('cover field', () {
    testWidgets('should flag a cover that is not a URL and not save', (
      tester,
    ) async {
      await pumpForm(tester);
      await enterCover(tester, 'foo');
      await saveWithTitle(tester, 'A title');

      expect(
        find.text('Enter an image link starting with http(s)://'),
        findsOneWidget,
      );
      verifyNever(
        () => library.addBook(
          any(),
          source: any(named: 'source'),
          sourceId: any(named: 'sourceId'),
        ),
      );
      expect(find.byType(ManualBookFormPage), findsOneWidget);
    });

    testWidgets('should flag a cover with a non-http scheme and not save', (
      tester,
    ) async {
      await pumpForm(tester);
      await enterCover(tester, 'ftp://x/y.jpg');
      await saveWithTitle(tester, 'A title');

      expect(
        find.text('Enter an image link starting with http(s)://'),
        findsOneWidget,
      );
      verifyNever(
        () => library.addBook(
          any(),
          source: any(named: 'source'),
          sourceId: any(named: 'sourceId'),
        ),
      );
      expect(find.byType(ManualBookFormPage), findsOneWidget);
    });

    testWidgets('should save with a null cover when the field is empty', (
      tester,
    ) async {
      mockAddManual();
      await pumpForm(tester);
      await saveWithTitle(tester, 'A title');

      expect(savedBook().coverUrl, isNull);
      expect(find.byType(ManualBookFormPage), findsNothing);
    });

    testWidgets(
      'should save when the cover field, the last one, is submitted',
      (tester) async {
        mockAddManual();
        await pumpForm(tester);
        await tester.enterText(
          find.byKey(ManualBookFormPage.titleFieldKey),
          'A title',
        );
        await enterCover(tester, 'https://example.org/c.jpg');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();

        expect(savedBook().coverUrl, 'https://example.org/c.jpg');
        expect(find.byType(ManualBookFormPage), findsNothing);
      },
    );
  });

  group('cover preview', () {
    testWidgets(
      'should give the preview the current title and a valid cover URL',
      (tester) async {
        await pumpForm(tester);
        await tester.enterText(
          find.byKey(ManualBookFormPage.titleFieldKey),
          'Dune',
        );
        await enterCover(tester, '  https://example.org/dune.jpg  ');
        await tester.pump();

        final preview = tester.widget<BookCover>(
          find.byKey(ManualBookFormPage.coverPreviewKey),
        );
        expect(preview.title, 'Dune');
        expect(preview.coverUrl, 'https://example.org/dune.jpg');
      },
    );
  });

  group('normalizeCoverUrl', () {
    test('should return the trimmed absolute http(s) URL with a host', () {
      expect(
        ManualBookFormPage.normalizeCoverUrl(' https://example.org/c.jpg '),
        'https://example.org/c.jpg',
      );
      expect(
        ManualBookFormPage.normalizeCoverUrl('http://localhost:8080/c.jpg'),
        'http://localhost:8080/c.jpg',
      );
    });

    test('should return null for an empty or blank input', () {
      expect(ManualBookFormPage.normalizeCoverUrl(''), isNull);
      expect(ManualBookFormPage.normalizeCoverUrl('   '), isNull);
    });

    test('should return null for a relative or non-http URL', () {
      expect(ManualBookFormPage.normalizeCoverUrl('foo'), isNull);
      expect(ManualBookFormPage.normalizeCoverUrl('/c.jpg'), isNull);
      expect(ManualBookFormPage.normalizeCoverUrl('ftp://x/y.jpg'), isNull);
    });

    test('should return null for a URL without a host', () {
      expect(ManualBookFormPage.normalizeCoverUrl('https://'), isNull);
      expect(ManualBookFormPage.normalizeCoverUrl('http://'), isNull);
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/utils/list_share_codec.dart';
import 'package:mediavore/core/widgets/app_message.dart';
import 'package:mediavore/features/books/domain/entities/book_sources.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/presentation/providers/book_library_provider.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mediavore/features/together/presentation/pages/together_page.dart';
import 'package:mediavore/features/together/presentation/pages/together_results_page.dart';
import 'package:mediavore/features/together/presentation/providers/together_session_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import '../../../../helpers/mocks.dart';

void main() {
  late MockMediaRepository repo;
  late SearchProvider searchProvider;
  late TogetherSessionProvider sessionProvider;
  late MockBookLibraryRepository bookRepo;
  late BookLibraryProvider bookProvider;

  setUp(() async {
    repo = MockMediaRepository();
    when(() => repo.getAllListNames()).thenAnswer((_) async => ['watchlist']);
    when(
      () => repo.getWatchlistEntries(),
    ).thenAnswer((_) async => ['101:movie', '201:tv']);
    when(
      () => repo.getListEntries('watchlist'),
    ).thenAnswer((_) async => ['101:movie', '201:tv']);
    when(
      () => repo.getListPreviews(any(), limit: any(named: 'limit')),
    ).thenAnswer((_) async => []);
    when(() => repo.getCacheSize()).thenAnswer((_) async => 0);
    when(() => repo.getSeenDbSize()).thenAnswer((_) async => 0);
    when(() => repo.getSeenItems()).thenAnswer((_) async => []);
    when(() => repo.getLikedEntries()).thenAnswer((_) async => []);
    when(() => repo.getNotifiedItems()).thenAnswer((_) async => []);
    when(() => repo.getQuickAddItems()).thenAnswer((_) async => []);
    when(
      () => repo.watchNotifiedItems(),
    ).thenAnswer((_) => const Stream.empty());

    searchProvider = SearchProvider(repo);
    await searchProvider.loadLists();

    sessionProvider = TogetherSessionProvider();

    bookRepo = MockBookLibraryRepository();
    when(
      () => bookRepo.watchBooks(),
    ).thenAnswer((_) => Stream.value(const <LibraryBook>[]));
    when(
      () => bookRepo.watchBook(any(), any(), isbn13: any(named: 'isbn13')),
    ).thenAnswer((_) => const Stream.empty());
    bookProvider = BookLibraryProvider(bookRepo);
  });

  Widget buildSubject({
    Widget Function(BuildContext, ValueChanged<String>)? scannerBuilder,
    Locale locale = const Locale('fr'),
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: searchProvider),
        ChangeNotifierProvider.value(value: sessionProvider),
        ChangeNotifierProvider.value(value: bookProvider),
      ],
      child: MaterialApp(
        theme: AppPalette.ink.toThemeData(),
        locale: locale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('fr'), Locale('en')],
        home: AppMessageHost(
          child: TogetherPage(scannerBuilder: scannerBuilder),
        ),
      ),
    );
  }

  group('TogetherPage', () {
    testWidgets(
      'renders setup elements and disables see common button when empty',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(buildSubject());
        await tester.pumpAndSettle();

        // Type selector
        expect(
          find.byKey(const Key('together_type_segmented_button')),
          findsOneWidget,
        );

        // List dropdown
        expect(find.byKey(const Key('together_list_dropdown')), findsOneWidget);

        // QR Image
        expect(find.byKey(const Key('together_qr_image')), findsOneWidget);

        // Warning notice
        expect(
          find.textContaining('Le QR contient votre liste'),
          findsOneWidget,
        );

        // Host participant in list
        expect(
          find.byKey(const Key('together_participant_host')),
          findsOneWidget,
        );

        // Prompt to scan
        expect(
          find.textContaining('Scannez au moins un ami pour continuer'),
          findsOneWidget,
        );

        // "Voir les titres en commun" button exists but is disabled
        final seeCommonButton = tester.widget<ElevatedButton>(
          find.byKey(const Key('together_see_common_button')),
        );
        expect(seeCommonButton.onPressed, isNull);
      },
    );

    testWidgets(
      'scans friend QR, adds participant, and enables see common button',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final friendQrUrl = ListShareCodec.createShareUrl(
          listName: 'Alice',
          entries: const [
            SharedMediaEntry(101, MediaType.movie),
            SharedMediaEntry(301, MediaType.movie),
          ],
          customScheme: true,
        );

        await tester.pumpWidget(
          buildSubject(
            scannerBuilder: (context, onCode) {
              return Center(
                child: ElevatedButton(
                  key: const Key('mock_scan_trigger'),
                  onPressed: () => onCode(friendQrUrl),
                  child: const Text('Simulate Scan'),
                ),
              );
            },
          ),
        );
        await tester.pumpAndSettle();

        // Tap scan button
        await tester.tap(find.byKey(const Key('together_scan_button')));
        await tester.pumpAndSettle();

        // Trigger simulated scan
        expect(find.byKey(const Key('mock_scan_trigger')), findsOneWidget);
        await tester.tap(find.byKey(const Key('mock_scan_trigger')));
        await tester.pumpAndSettle();

        // Participant Alice should be in the list
        expect(find.text('Alice'), findsOneWidget);
        expect(sessionProvider.participants, hasLength(1));
        expect(sessionProvider.participants.first.name, 'Alice');

        // "Voir les titres en commun" button should now be enabled
        final seeCommonButton = tester.widget<ElevatedButton>(
          find.byKey(const Key('together_see_common_button')),
        );
        expect(seeCommonButton.onPressed, isNotNull);

        // Tapping it pushes TogetherResultsPage
        await tester.tap(find.byKey(const Key('together_see_common_button')));
        await tester.pumpAndSettle();

        expect(find.byType(TogetherResultsPage), findsOneWidget);
      },
    );

    testWidgets('allows removing a scanned participant', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      sessionProvider.addParticipant(
        const TogetherParticipant(
          name: 'Bob',
          entries: [SharedMediaEntry(101, MediaType.movie)],
        ),
      );

      await tester.pumpWidget(buildSubject());
      await tester.pumpAndSettle();

      expect(find.text('Bob'), findsOneWidget);

      // Remove Bob
      final removeButton = find.descendant(
        of: find.byKey(const Key('together_participant_Bob')),
        matching: find.byIcon(Icons.remove_circle_outline),
      );
      expect(removeButton, findsOneWidget);
      await tester.tap(removeButton);
      await tester.pumpAndSettle();

      expect(sessionProvider.participants, isEmpty);
      expect(find.text('Bob'), findsNothing);
    });

    testWidgets('resets session when clicking reset action and confirming', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      sessionProvider.addParticipant(
        const TogetherParticipant(
          name: 'Charlie',
          entries: [SharedMediaEntry(101, MediaType.movie)],
        ),
      );

      await tester.pumpWidget(buildSubject());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('together_reset_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('together_reset_button')));
      await tester.pumpAndSettle();

      // Confirm dialog
      expect(find.textContaining('Réinitialiser'), findsWidgets);
      await tester.tap(find.text('Confirmer'));
      await tester.pumpAndSettle();

      expect(sessionProvider.participants, isEmpty);
      expect(sessionProvider.hasSession, isFalse);
    });

    testWidgets(
      '« Un livre » session: fixed « À lire » list and book QR payload',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final toRead = LibraryBook(
          id: 1,
          source: BookSources.openLibrary,
          sourceId: 'OL893415W',
          title: "L'Étranger",
          authors: const ['Albert Camus'],
          firstPublishYear: 1942,
          status: BookStatus.toRead,
          currentPage: 0,
          addedAt: DateTime(2026),
          updatedAt: DateTime(2026),
        );
        final reading = LibraryBook(
          id: 2,
          source: BookSources.openLibrary,
          sourceId: 'OL45804W',
          title: 'Halfway through',
          status: BookStatus.reading,
          currentPage: 10,
          addedAt: DateTime(2026),
          updatedAt: DateTime(2026),
        );
        when(
          () => bookRepo.watchBooks(),
        ).thenAnswer((_) => Stream.value([toRead, reading]));
        bookProvider = BookLibraryProvider(bookRepo);

        await tester.pumpWidget(buildSubject());
        await tester.pumpAndSettle();

        // Default: the list dropdown, no fixed list.
        expect(find.byKey(const Key('together_list_dropdown')), findsOneWidget);
        expect(
          find.byKey(const Key('together_fixed_list_label')),
          findsNothing,
        );

        // « Un livre »
        await tester.tap(find.text('Un livre'));
        await tester.pumpAndSettle();

        expect(sessionProvider.sessionType, TogetherSessionType.book);
        // No list picker anymore: the « À lire » list is fixed.
        expect(find.byKey(const Key('together_list_dropdown')), findsNothing);
        expect(
          find.byKey(const Key('together_fixed_list_label')),
          findsOneWidget,
        );
        expect(find.text('À lire'), findsOneWidget);

        // Only the « À lire » book counts for the host subtitle.
        expect(find.text('1 titre'), findsOneWidget);
      },
    );

    testWidgets(
      '« Un livre » QR never encodes the host list, even a large one',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final toRead = LibraryBook(
          id: 1,
          source: BookSources.openLibrary,
          sourceId: 'OL893415W',
          title: "L'Étranger",
          authors: const ['Albert Camus'],
          firstPublishYear: 1942,
          status: BookStatus.toRead,
          currentPage: 0,
          addedAt: DateTime(2026),
          updatedAt: DateTime(2026),
        );
        when(
          () => bookRepo.watchBooks(),
        ).thenAnswer((_) => Stream.value([toRead]));
        bookProvider = BookLibraryProvider(bookRepo);

        // A watchlist big enough to be chunked (160 > 150): a buggy « Un
        // livre » QR that also encoded the list would show two parts.
        when(
          () => repo.getWatchlistEntries(),
        ).thenAnswer((_) async => [for (var i = 1; i <= 160; i++) '$i:movie']);
        await searchProvider.loadWatchlist();

        await tester.pumpWidget(buildSubject());
        await tester.pumpAndSettle();

        // « Un livre »: the QR holds only the work ids, a single URL.
        await tester.tap(find.text('Un livre'));
        await tester.pumpAndSettle();
        expect(sessionProvider.sessionType, TogetherSessionType.book);
        expect(find.byIcon(Icons.chevron_right), findsNothing);
        expect(find.text('Partie 1 sur 2'), findsNothing);

        // Back to the default session, the same host watchlist is chunked
        // into two QR parts on the same page.
        sessionProvider.setSessionType(TogetherSessionType.any);
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.chevron_right), findsOneWidget);
        expect(find.text('Partie 1 sur 2'), findsOneWidget);
      },
    );

    testWidgets(
      'host list with manual media counts only shareable titles and warns '
      'that manual media are not shared',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        when(
          () => repo.getWatchlistEntries(),
        ).thenAnswer((_) async => ['101:movie', '201:tv', '-1:movie']);
        await searchProvider.loadWatchlist();

        await tester.pumpWidget(buildSubject());
        await tester.pumpAndSettle();

        // The host counter counts only the 2 shareable titles.
        expect(find.text('2 titres'), findsOneWidget);
        // The manual media warning is shown under the host tile.
        expect(
          find.byKey(const Key('together_manual_not_shared')),
          findsOneWidget,
        );
        expect(
          find.text("1 média ajouté à la main n'est pas partagé"),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'host list without manual media never shows the not-shared warning',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(buildSubject());
        await tester.pumpAndSettle();

        // Both entries are shareable: no warning and a counter of 2 titles.
        expect(
          find.byKey(const Key('together_manual_not_shared')),
          findsNothing,
        );
        expect(find.text('2 titres'), findsOneWidget);
      },
    );

    testWidgets(
      '« Un livre » friend tile counts shared work ids, not empty entries',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        sessionProvider.setSessionType(TogetherSessionType.book);
        // A book QR carries only work ids: entries stay empty.
        sessionProvider.addParticipant(
          const TogetherParticipant(
            name: 'Alice',
            bookWorkIds: ['OL1W', 'OL2W', 'OL3W'],
          ),
        );

        await tester.pumpWidget(buildSubject());
        await tester.pumpAndSettle();

        // The friend's tile counts the shared books, not the empty entries
        // (the host's tile may legitimately show 0: no book in the library).
        final aliceTile = find.byKey(const Key('together_participant_Alice'));
        expect(
          find.descendant(of: aliceTile, matching: find.text('3 titres')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: aliceTile, matching: find.text('0 titre')),
          findsNothing,
        );
      },
    );

    testWidgets(
      '« Un livre » multi-part friend tile counts work ids and shows part '
      'progress',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        sessionProvider.setSessionType(TogetherSessionType.book);
        sessionProvider.addParticipantChunk(
          name: 'Alice',
          part: 1,
          totalParts: 2,
          entries: const [],
          bookWorkIds: const ['OL1W', 'OL2W'],
        );

        await tester.pumpWidget(buildSubject());
        await tester.pumpAndSettle();

        expect(find.text('2 titres • Partie 1 sur 2'), findsOneWidget);
      },
    );

    testWidgets('film friend tile keeps counting entries', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      sessionProvider.addParticipant(
        const TogetherParticipant(
          name: 'Alice',
          entries: [SharedMediaEntry(101, MediaType.movie)],
        ),
      );

      await tester.pumpWidget(buildSubject());
      await tester.pumpAndSettle();

      expect(find.text('1 titre'), findsOneWidget);
    });

    testWidgets('host avatar shows the locale initials: « MOI » in French', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(buildSubject());
      await tester.pumpAndSettle();

      final hostTile = find.byKey(const Key('together_participant_host'));
      expect(
        find.descendant(of: hostTile, matching: find.text('MOI')),
        findsOneWidget,
      );
    });

    testWidgets('host avatar shows the locale initials: « ME » in English', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(buildSubject(locale: const Locale('en')));
      await tester.pumpAndSettle();

      final hostTile = find.byKey(const Key('together_participant_host'));
      expect(
        find.descendant(of: hostTile, matching: find.text('ME')),
        findsOneWidget,
      );
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/widgets/app_message.dart';
import 'package:mediavore/features/library/presentation/widgets/list_dialogs.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import '../../../../helpers/mocks.dart';

void main() {
  late MockMediaRepository repo;

  setUp(() {
    repo = MockMediaRepository();
    when(
      () => repo.getAllListNames(),
    ).thenAnswer((_) async => ['watchlist', 'Weekend']);
    when(() => repo.getWatchlistEntries()).thenAnswer((_) async => []);
    when(() => repo.getListEntries(any())).thenAnswer((_) async => []);
    when(
      () => repo.getListPreviews(any(), limit: any(named: 'limit')),
    ).thenAnswer((_) async => []);
    when(() => repo.getCacheSize()).thenAnswer((_) async => 0);
    when(() => repo.getSeenDbSize()).thenAnswer((_) async => 0);
    when(() => repo.getSeenItems()).thenAnswer((_) async => []);
    when(() => repo.getLikedEntries()).thenAnswer((_) async => []);
    when(() => repo.getNotifiedItems()).thenAnswer((_) async => []);
    when(
      () => repo.watchNotifiedItems(),
    ).thenAnswer((_) => const Stream.empty());
    when(() => repo.getCachedMediaItems(any())).thenAnswer(
      (invocation) async => List<MediaItem?>.filled(
        (invocation.positionalArguments[0] as List<(int, MediaType)>).length,
        null,
      ),
    );
    when(() => repo.createList(any())).thenAnswer((_) async {});
    when(() => repo.addAllToList(any(), any())).thenAnswer((_) async {});
  });

  /// The list the journey imports, matching the seeded 'Weekend'.
  const weekend = SharedList(name: 'Weekend', entries: ['10:movie', '11:tv']);

  /// Pumps an app whose only button runs [confirmListImport] and records the
  /// returned name.
  Widget buildTestWidget({
    required SharedList shared,
    void Function(String?)? onResult,
    List<String> listNames = const ['watchlist', 'Weekend'],
  }) {
    when(() => repo.getAllListNames()).thenAnswer((_) async => listNames);
    final provider = SearchProvider(repo);
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SearchProvider>.value(value: provider),
      ],
      child: MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => AppMessageHost(child: child!),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  final result = await confirmListImport(context, shared);
                  onResult?.call(result);
                },
                child: const Text('Import'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Types [text] in the single text field of the front dialog.
  Future<void> typeInDialog(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
  }

  /// Taps the action of the front dialog whose label is [label].
  Future<void> tapDialogAction(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  group('nextFreeListName', () {
    test('should return <name> (2) when it is free', () {
      expect(nextFreeListName('Weekend', ['watchlist']), 'Weekend (2)');
    });

    test('should skip an already taken (2)', () {
      expect(
        nextFreeListName('Weekend', ['watchlist', 'Weekend (2)']),
        'Weekend (3)',
      );
    });

    test('should compare taken names case-insensitively', () {
      expect(
        nextFreeListName('Weekend', ['watchlist', 'WEEKEND (2)']),
        'Weekend (3)',
      );
    });
  });

  group('confirmListImport', () {
    testWidgets(
      'should report the conflict and offer the three choices when the '
      'name matches an existing list',
      (tester) async {
        var result = 'unset';
        await tester.pumpWidget(
          buildTestWidget(
            shared: weekend,
            onResult: (name) => result = name ?? result,
          ),
        );
        await tester.tap(find.text('Import'));
        await tester.pumpAndSettle();
        expect(find.text('Confirm Import'), findsOneWidget);
        expect(find.widgetWithText(TextField, 'Weekend'), findsOneWidget);

        await tapDialogAction(tester, 'Confirm');
        expect(
          find.text('A list with this name already exists'),
          findsOneWidget,
        );
        expect(find.text('Cancel'), findsOneWidget);
        expect(find.text('Merge into “Weekend”'), findsOneWidget);
        expect(find.text('Create a new list'), findsOneWidget);
        verifyNever(() => repo.addAllToList(any(), any()));
        expect(result, 'unset');

        // Cancel closes the dialogs and imports nothing.
        await tapDialogAction(tester, 'Cancel');
        expect(find.text('A list with this name already exists'), findsNothing);
        expect(result, 'unset');
      },
    );

    testWidgets('should merge into the existing list when choosing Merge', (
      tester,
    ) async {
      String? result;
      await tester.pumpWidget(
        buildTestWidget(shared: weekend, onResult: (name) => result = name),
      );
      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
      await tapDialogAction(tester, 'Confirm');
      await tapDialogAction(tester, 'Merge into “Weekend”');

      verify(() => repo.addAllToList(any(), 'Weekend')).called(1);
      expect(result, 'Weekend');
      expect(find.text('List “Weekend” added'), findsOneWidget);
    });

    testWidgets(
      'should import under the first free name when choosing Create a new '
      'list',
      (tester) async {
        String? result;
        await tester.pumpWidget(
          buildTestWidget(shared: weekend, onResult: (name) => result = name),
        );
        await tester.tap(find.text('Import'));
        await tester.pumpAndSettle();
        await tapDialogAction(tester, 'Confirm');
        await tapDialogAction(tester, 'Create a new list');
        // The prompt comes back prefilled with the first free name.
        expect(find.widgetWithText(TextField, 'Weekend (2)'), findsOneWidget);
        await tapDialogAction(tester, 'Confirm');

        verify(() => repo.addAllToList(any(), 'Weekend (2)')).called(1);
        expect(result, 'Weekend (2)');
        expect(find.text('List “Weekend (2)” added'), findsOneWidget);
      },
    );

    testWidgets(
      'should import under the next free name when (2) is taken too',
      (tester) async {
        String? result;
        await tester.pumpWidget(
          buildTestWidget(
            shared: weekend,
            onResult: (name) => result = name,
            listNames: const ['watchlist', 'Weekend', 'Weekend (2)'],
          ),
        );
        await tester.tap(find.text('Import'));
        await tester.pumpAndSettle();
        await tapDialogAction(tester, 'Confirm');
        await tapDialogAction(tester, 'Create a new list');
        // The prompt is prefilled with the first free name, (3) here.
        expect(find.widgetWithText(TextField, 'Weekend (3)'), findsOneWidget);
        await tapDialogAction(tester, 'Confirm');

        verify(() => repo.addAllToList(any(), 'Weekend (3)')).called(1);
        expect(result, 'Weekend (3)');
      },
    );

    testWidgets(
      'should report the conflict again when the edited name is taken too',
      (tester) async {
        await tester.pumpWidget(
          buildTestWidget(
            shared: weekend,
            listNames: const ['watchlist', 'Weekend', 'Weekend (2)'],
          ),
        );
        await tester.tap(find.text('Import'));
        await tester.pumpAndSettle();
        await tapDialogAction(tester, 'Confirm');
        await tapDialogAction(tester, 'Create a new list');
        // Edit the prefilled name into another taken one.
        await typeInDialog(tester, 'Weekend');
        await tapDialogAction(tester, 'Confirm');

        expect(
          find.text('A list with this name already exists'),
          findsOneWidget,
        );
        verifyNever(() => repo.addAllToList(any(), any()));
      },
    );

    testWidgets(
      'should import under the shared name when the answer is empty',
      (tester) async {
        String? result;
        await tester.pumpWidget(
          buildTestWidget(
            shared: weekend,
            onResult: (name) => result = name,
            listNames: const ['watchlist'],
          ),
        );
        await tester.tap(find.text('Import'));
        await tester.pumpAndSettle();
        await typeInDialog(tester, '   ');
        await tapDialogAction(tester, 'Confirm');

        verify(() => repo.addAllToList(any(), 'Weekend')).called(1);
        expect(result, 'Weekend');
      },
    );

    testWidgets(
      'should use the localized default name when both names are empty',
      (tester) async {
        String? result;
        const shared = SharedList(name: '', entries: ['10:movie']);
        await tester.pumpWidget(
          buildTestWidget(shared: shared, onResult: (name) => result = name),
        );
        await tester.tap(find.text('Import'));
        await tester.pumpAndSettle();
        await tapDialogAction(tester, 'Confirm');

        verify(
          () => repo.addAllToList(any(), 'Shared List Received'),
        ).called(1);
        expect(result, 'Shared List Received');
      },
    );
  });

  group('showCreateListDialog', () {
    testWidgets('should explain that lists only hold films and series', (
      tester,
    ) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SearchProvider>.value(
              value: SearchProvider(repo),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () => showCreateListDialog(context),
                    child: const Text('New List'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('New List'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'A list holds movies and series. Books go to To read, Reading and '
          'Read.',
        ),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsOneWidget);
    });
  });
}

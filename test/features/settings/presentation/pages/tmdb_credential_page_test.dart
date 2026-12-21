import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mediavore/features/settings/presentation/pages/tmdb_credential_page.dart';
import 'package:mediavore/features/settings/presentation/providers/settings_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import '../../../../helpers/mocks.dart';

void main() {
  late MockMediaRepository mockRepository;
  late MockSharedPreferences mockPrefs;
  late SearchProvider searchProvider;
  late SettingsProvider settingsProvider;
  final l10n = fallbackLocalizations;

  setUp(() {
    mockRepository = MockMediaRepository();
    mockPrefs = MockSharedPreferences();
    when(() => mockPrefs.getInt(any())).thenReturn(null);
    when(() => mockPrefs.getDouble(any())).thenReturn(null);
    when(() => mockPrefs.getBool(any())).thenReturn(null);
    when(
      () => mockRepository.getAllListNames(),
    ).thenAnswer((_) async => ['watchlist']);
    when(
      () => mockRepository.getListEntries(any()),
    ).thenAnswer((_) async => []);
    when(
      () => mockRepository.getListPreviews(any(), limit: any(named: 'limit')),
    ).thenAnswer((_) async => []);
    when(
      () => mockRepository.getWatchlistEntries(),
    ).thenAnswer((_) async => []);
    when(() => mockRepository.getCacheSize()).thenAnswer((_) async => 0);
    when(() => mockRepository.getSeenDbSize()).thenAnswer((_) async => 0);
    when(() => mockRepository.getSeenItems()).thenAnswer((_) async => []);
    when(() => mockRepository.getLikedEntries()).thenAnswer((_) async => []);
    when(() => mockRepository.getNotifiedItems()).thenAnswer((_) async => []);

    searchProvider = SearchProvider(mockRepository);
    settingsProvider = SettingsProvider(mockPrefs, FakeTmdbCredentialStore());
  });

  /// Pumps a host page that pushes [page] and records what it pops.
  Future<List<bool?>> pumpPage(WidgetTester tester, Widget page) async {
    final results = <bool?>[];
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SearchProvider>.value(value: searchProvider),
          ChangeNotifierProvider<SettingsProvider>.value(
            value: settingsProvider,
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async => results.add(
                  await Navigator.of(
                    context,
                  ).push<bool>(MaterialPageRoute(builder: (_) => page)),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return results;
  }

  /// Scrolls [finder] into view, building lazily-listed children as needed.
  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      150,
      scrollable: find
          .descendant(
            of: find.byType(TmdbCredentialPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester, String key) async {
    await reveal(tester, find.byKey(const Key('tmdb_credential_field')));
    await tester.enterText(find.byKey(const Key('tmdb_credential_field')), key);
    await tester.pump();
    await reveal(tester, find.byKey(const Key('tmdb_credential_verify')));
    await tester.tap(find.byKey(const Key('tmdb_credential_verify')));
    await tester.pumpAndSettle();
  }

  group('TmdbCredentialPage', () {
    testWidgets('should save a key TMDB accepts and pop true', (tester) async {
      when(
        () => mockRepository.validateTmdbCredential(any()),
      ).thenAnswer((_) async {});
      final results = await pumpPage(
        tester,
        const TmdbCredentialPage(onboarding: true),
      );

      await submit(tester, '  good_key  ');

      verify(() => mockRepository.validateTmdbCredential('good_key')).called(1);
      expect(settingsProvider.tmdbApiKey, 'good_key');
      expect(results, [true]);
      expect(find.text(l10n.tmdbCredentialSaved), findsOneWidget);
    });

    testWidgets('should reject a key TMDB refuses, without saving it', (
      tester,
    ) async {
      when(
        () => mockRepository.validateTmdbCredential(any()),
      ).thenThrow(const ServerException('unauthorized', 401));
      final results = await pumpPage(
        tester,
        const TmdbCredentialPage(onboarding: true),
      );

      await submit(tester, 'bad_key');

      expect(find.text(l10n.tmdbCredentialInvalid), findsOneWidget);
      expect(
        find.byKey(const Key('tmdb_credential_save_anyway')),
        findsNothing,
      );
      expect(settingsProvider.tmdbApiKey, isEmpty);
      expect(results, isEmpty);
    });

    testWidgets('should offer to save unverified when TMDB is unreachable', (
      tester,
    ) async {
      when(
        () => mockRepository.validateTmdbCredential(any()),
      ).thenThrow(const NetworkException('offline'));
      final results = await pumpPage(
        tester,
        const TmdbCredentialPage(onboarding: true),
      );

      await submit(tester, 'some_key');

      expect(
        find.text(
          l10n.tmdbCredentialCheckFailed(
            searchErrorMessage(SearchErrorType.offline, l10n),
          ),
        ),
        findsOneWidget,
      );
      expect(settingsProvider.tmdbApiKey, isEmpty);

      await reveal(
        tester,
        find.byKey(const Key('tmdb_credential_save_anyway')),
      );
      await tester.tap(find.byKey(const Key('tmdb_credential_save_anyway')));
      await tester.pumpAndSettle();

      expect(settingsProvider.tmdbApiKey, 'some_key');
      expect(results, [true]);
    });

    testWidgets('should clear the error once the key is edited', (
      tester,
    ) async {
      when(
        () => mockRepository.validateTmdbCredential(any()),
      ).thenThrow(const ServerException('unauthorized', 401));
      await pumpPage(tester, const TmdbCredentialPage(onboarding: true));

      await submit(tester, 'bad_key');
      expect(find.text(l10n.tmdbCredentialInvalid), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('tmdb_credential_field')),
        'bad_key2',
      );
      await tester.pump();
      expect(find.text(l10n.tmdbCredentialInvalid), findsNothing);
    });

    testWidgets('should disable verification while the field is empty', (
      tester,
    ) async {
      await pumpPage(tester, const TmdbCredentialPage(onboarding: true));

      await reveal(tester, find.byKey(const Key('tmdb_credential_verify')));
      final button = tester.widget<ButtonStyleButton>(
        find.byKey(const Key('tmdb_credential_verify')),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('should show the help steps expanded when no key is stored', (
      tester,
    ) async {
      await pumpPage(tester, const TmdbCredentialPage(onboarding: true));

      expect(find.text(l10n.tmdbOnboardingWhy), findsOneWidget);
      expect(find.text(l10n.tmdbHelpStep1), findsOneWidget);
      expect(find.text(l10n.tmdbHelpStep2), findsOneWidget);
      expect(find.text(l10n.tmdbHelpStep3), findsOneWidget);
      expect(find.text(l10n.tmdbHelpStep4), findsOneWidget);
    });

    testWidgets('should open the TMDB API page', (tester) async {
      final opened = <Uri>[];
      await pumpPage(
        tester,
        TmdbCredentialPage(
          onboarding: true,
          openUrl: (uri) async {
            opened.add(uri);
            return true;
          },
        ),
      );

      await reveal(tester, find.byKey(const Key('tmdb_open_api_page')));
      await tester.tap(find.byKey(const Key('tmdb_open_api_page')));
      await tester.pump();

      expect(opened, [tmdbApiSettingsUri]);
    });

    testWidgets('should open the TMDB signup page from the help steps', (
      tester,
    ) async {
      final opened = <Uri>[];
      await pumpPage(
        tester,
        TmdbCredentialPage(
          onboarding: true,
          openUrl: (uri) async {
            opened.add(uri);
            return true;
          },
        ),
      );

      await reveal(tester, find.byKey(const Key('tmdb_open_signup')));
      await tester.tap(find.byKey(const Key('tmdb_open_signup')));
      await tester.pump();

      expect(opened, [tmdbSignupUri]);
    });

    testWidgets(
      'should copy the signup link and show a SnackBar when it cannot open',
      (tester) async {
        // In tests the platform channel never answers, which would leave the
        // await on [Clipboard.setData] hanging; answer it to let the fallback
        // run, and record what was copied.
        final copied = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              final args = call.arguments as Map<Object?, Object?>;
              copied.add(args['text'] as String);
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );

        await pumpPage(
          tester,
          TmdbCredentialPage(onboarding: true, openUrl: (_) async => false),
        );

        await reveal(tester, find.byKey(const Key('tmdb_open_signup')));
        await tester.tap(find.byKey(const Key('tmdb_open_signup')));
        await tester.pumpAndSettle();

        expect(copied, [tmdbSignupUri.toString()]);
        expect(
          find.text(l10n.tmdbCredentialLinkCopied(tmdbSignupUri.toString())),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'should keep the field and verify reachable while the help is expanded',
      (tester) async {
        await pumpPage(tester, const TmdbCredentialPage(onboarding: true));

        await reveal(tester, find.byKey(const Key('tmdb_credential_verify')));
        expect(find.byKey(const Key('tmdb_credential_field')), findsOneWidget);
        expect(find.byKey(const Key('tmdb_credential_verify')), findsOneWidget);
      },
    );

    testWidgets(
      'should start the help collapsed with a stored key and expand on tap',
      (tester) async {
        await settingsProvider.setTmdbApiKey('stored_key');
        await pumpPage(tester, const TmdbCredentialPage());

        // Collapsed: the steps are hidden, the field and verify stay visible.
        expect(find.text(l10n.tmdbHelpStep1), findsNothing);
        expect(find.byKey(const Key('tmdb_credential_field')), findsOneWidget);
        await reveal(tester, find.byKey(const Key('tmdb_credential_verify')));
        expect(find.byKey(const Key('tmdb_credential_verify')), findsOneWidget);

        await tester.tap(find.byKey(const Key('tmdb_help_steps')));
        await tester.pumpAndSettle();

        expect(find.text(l10n.tmdbHelpStep1), findsOneWidget);
        expect(find.text(l10n.tmdbHelpStep4), findsOneWidget);
      },
    );

    testWidgets('should pop false when skipped during onboarding', (
      tester,
    ) async {
      final results = await pumpPage(
        tester,
        const TmdbCredentialPage(onboarding: true),
      );

      await reveal(tester, find.byKey(const Key('tmdb_credential_skip')));
      await tester.tap(find.byKey(const Key('tmdb_credential_skip')));
      await tester.pumpAndSettle();

      expect(results, [false]);
      verifyNever(() => mockRepository.validateTmdbCredential(any()));
    });

    testWidgets('should remove a stored key from Settings', (tester) async {
      await settingsProvider.setTmdbApiKey('old_key');
      final results = await pumpPage(tester, const TmdbCredentialPage());

      expect(find.byKey(const Key('tmdb_credential_skip')), findsNothing);
      await reveal(tester, find.byKey(const Key('tmdb_credential_remove')));
      await tester.tap(find.byKey(const Key('tmdb_credential_remove')));
      await tester.pumpAndSettle();

      expect(settingsProvider.tmdbApiKey, isEmpty);
      expect(results, [true]);
    });
  });
}

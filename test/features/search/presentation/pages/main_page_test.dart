import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/di/injection.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/navigation/app_tab.dart';
import 'package:mediavore/core/navigation/app_tab_bar.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/utils/list_share_codec.dart';
import 'package:mediavore/core/widgets/app_message.dart';
import 'package:mediavore/core/widgets/app_segmented.dart';
import 'package:mediavore/core/widgets/media_kind.dart';
import 'package:mediavore/features/achievements/domain/entities/achievement.dart';
import 'package:mediavore/features/achievements/presentation/pages/achievements_page.dart';
import 'package:mediavore/features/achievements/presentation/providers/achievement_provider.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/presentation/providers/book_library_provider.dart';
import 'package:mediavore/features/discovery/presentation/pages/discovery_page.dart';
import 'package:mediavore/features/discovery/presentation/providers/swipe_session_provider.dart';
import 'package:mediavore/features/home/presentation/pages/home_page.dart';
import 'package:mediavore/features/library/presentation/pages/library_page.dart';
import 'package:mediavore/features/library/presentation/widgets/lists_overview.dart';
import 'package:mediavore/features/media_details/presentation/pages/seen_history_page.dart';
import 'package:mediavore/features/onboarding/presentation/pages/onboarding_page.dart';
import 'package:mediavore/features/profile/presentation/pages/profile_page.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:mediavore/features/search/presentation/pages/main_page.dart';
import 'package:mediavore/features/search/presentation/pages/saved_media_page.dart';
import 'package:mediavore/features/search/presentation/pages/search_page.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mediavore/features/settings/presentation/providers/settings_provider.dart';
import 'package:mediavore/features/together/presentation/pages/together_page.dart';
import 'package:mediavore/features/together/presentation/providers/together_session_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import '../../../../helpers/mocks.dart';

void main() {
  late MockMediaRepository mockRepository;
  late MockSharedPreferences mockSharedPreferences;
  late MockAchievementProvider mockAchievementProvider;
  late SearchProvider searchProvider;
  late SettingsProvider settingsProvider;
  late SwipeSessionProvider swipeSession;
  late TogetherSessionProvider togetherSession;
  late MockBookLibraryRepository bookRepo;
  late BookLibraryProvider bookProvider;
  late StreamController<List<Achievement>> achievements;
  setUpAll(() {
    registerFallbackValue(MediaType.movie);
    registerFallbackValue(<MediaItem>[]);
    registerFallbackValue(<(int, MediaType)>[]);
    registerFallbackValue(FakeMediaItem());
  });

  setUp(() {
    mockRepository = MockMediaRepository();
    mockSharedPreferences = MockSharedPreferences();
    mockAchievementProvider = MockAchievementProvider();

    when(() => mockSharedPreferences.getInt(any())).thenReturn(null);
    when(() => mockSharedPreferences.getDouble(any())).thenReturn(null);
    when(() => mockSharedPreferences.getBool(any())).thenReturn(null);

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
    when(
      () => mockRepository.discoverMedia(
        page: any(named: 'page'),
        type: any(named: 'type'),
      ),
    ).thenAnswer((_) async => []);

    // Achievement Provider mocks
    when(() => mockAchievementProvider.achievements).thenReturn([]);
    achievements = StreamController<List<Achievement>>.broadcast();
    when(
      () => mockAchievementProvider.onAchievementUnlocked,
    ).thenAnswer((_) => achievements.stream);
    when(() => mockRepository.getQuickAddItems()).thenAnswer((_) async => []);
    when(
      () => mockRepository.watchNotifiedItems(),
    ).thenAnswer((_) => const Stream.empty());
    when(
      () => mockRepository.getSeenStatus(any(), any()),
    ).thenAnswer((_) async => []);
    when(() => mockRepository.createList(any())).thenAnswer((_) async {});
    when(() => mockRepository.addToList(any(), any())).thenAnswer((_) async {});
    when(
      () => mockRepository.addAllToList(any(), any()),
    ).thenAnswer((_) async {});
    when(() => mockRepository.getCachedMediaItems(any())).thenAnswer(
      (invocation) async => List<MediaItem?>.filled(
        (invocation.positionalArguments[0] as List<(int, MediaType)>).length,
        null,
      ),
    );
    when(
      () => mockRepository.startAutomaticCacheWarmup(),
    ).thenAnswer((_) async => false);

    searchProvider = SearchProvider(mockRepository);
    swipeSession = SwipeSessionProvider();
    togetherSession = TogetherSessionProvider();
    settingsProvider = SettingsProvider(
      mockSharedPreferences,
      FakeTmdbCredentialStore('fake_api_key'),
    );

    bookRepo = MockBookLibraryRepository();
    when(
      () => bookRepo.watchBooks(),
    ).thenAnswer((_) => Stream.value(const <LibraryBook>[]));
    when(
      () => bookRepo.watchBook(any(), any(), isbn13: any(named: 'isbn13')),
    ).thenAnswer((_) => const Stream.empty());
    bookProvider = BookLibraryProvider(bookRepo);

    if (locator.isRegistered<MediaRepository>()) {
      locator.unregister<MediaRepository>();
    }
    locator.registerLazySingleton<MediaRepository>(() => mockRepository);

    if (locator.isRegistered<AchievementProvider>()) {
      locator.unregister<AchievementProvider>();
    }
    locator.registerLazySingleton<AchievementProvider>(
      () => mockAchievementProvider,
    );
  });

  tearDown(() {
    achievements.close();
    locator.reset();
  });

  Widget createWidgetUnderTest({Locale? locale, List<AppTab>? tabs}) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SearchProvider>.value(value: searchProvider),
        ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
        ChangeNotifierProvider<AchievementProvider>.value(
          value: mockAchievementProvider,
        ),
        ChangeNotifierProvider<SwipeSessionProvider>.value(value: swipeSession),
        ChangeNotifierProvider<TogetherSessionProvider>.value(
          value: togetherSession,
        ),
        ChangeNotifierProvider<BookLibraryProvider>.value(value: bookProvider),
      ],
      child: MaterialApp(
        theme: const DefaultLightPalette().toThemeData(),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MainPage(tabs: tabs),
      ),
    );
  }

  Finder tabItem(AppTab tab) => find.descendant(
    of: find.byType(AppTabBar),
    matching: find.byKey(ValueKey(tab)),
  );

  Future<void> goTo(WidgetTester tester, AppTab tab) async {
    await tester.tap(tabItem(tab));
    await tester.pumpAndSettle();
  }

  List<String> tabLabels(WidgetTester tester) => tester
      .widgetList<Text>(
        find.descendant(
          of: find.byType(AppTabBar),
          matching: find.byType(Text),
        ),
      )
      .map((text) => text.data!)
      .toList();

  group('tabs', () {
    testWidgets(
      'should show the five tabs of the design in order, in English',
      (tester) async {
        await tester.pumpWidget(createWidgetUnderTest());
        await tester.pumpAndSettle();

        expect(tabLabels(tester), [
          'Home',
          'Discover',
          'Library',
          'Together',
          'Me',
        ]);
      },
    );

    testWidgets('should show the five tabs of the design in order, in French', (
      tester,
    ) async {
      await tester.pumpWidget(
        createWidgetUnderTest(locale: const Locale('fr')),
      );
      await tester.pumpAndSettle();

      expect(tabLabels(tester), [
        'Accueil',
        'Découvrir',
        'Bibliothèque',
        'Ensemble',
        'Moi',
      ]);
    });

    testWidgets('should open on Home', (tester) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      expect(searchProvider.selectedTab, AppTab.home);
      expect(find.byType(HomePage).hitTestable(), findsOneWidget);
    });

    testWidgets('should switch to the tapped tab', (tester) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      final pages = <AppTab, Type>{
        AppTab.discover: SearchPage,
        AppTab.library: LibraryPage,
        AppTab.together: TogetherPage,
        AppTab.me: ProfilePage,
        AppTab.home: HomePage,
      };
      for (final entry in pages.entries) {
        await goTo(tester, entry.key);
        expect(searchProvider.selectedTab, entry.key);
        expect(
          find.byType(entry.value).hitTestable(),
          findsOneWidget,
          reason: entry.key.name,
        );
        expect(tester.takeException(), isNull, reason: entry.key.name);
      }
    });

    testWidgets('should mark the active tab with a pill, in duo on Together', (
      tester,
    ) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();
      final colors = AppPalette.paper.toExtension();

      Color? pillOf(AppTab tab) =>
          (tester
                      .widget<Container>(
                        find.descendant(
                          of: tabItem(tab),
                          matching: find.byType(Container),
                        ),
                      )
                      .decoration!
                  as BoxDecoration)
              .color;
      Color? labelColorOf(AppTab tab) => tester
          .widget<Text>(
            find.descendant(of: tabItem(tab), matching: find.byType(Text)),
          )
          .style
          ?.color;

      expect(pillOf(AppTab.home), colors.surface2);
      expect(labelColorOf(AppTab.home), colors.text);
      expect(pillOf(AppTab.together), isNull);
      expect(labelColorOf(AppTab.together), colors.text2);

      await goTo(tester, AppTab.together);
      expect(pillOf(AppTab.together), colors.duoBg);
      expect(labelColorOf(AppTab.together), colors.duo);
      expect(pillOf(AppTab.home), isNull);
    });

    testWidgets('should expose each tab to screen readers', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(tabItem(AppTab.home)),
        matchesSemantics(
          label: 'Home',
          hint: 'Tab 1 of 5',
          isButton: true,
          isSelected: true,
          hasSelectedState: true,
          hasTapAction: true,
          isFocusable: true,
          hasFocusAction: true,
        ),
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('should have no floating action button on any tab', (
      tester,
    ) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      for (final tab in AppTab.values) {
        await goTo(tester, tab);
        expect(find.byType(FloatingActionButton), findsNothing);
      }
    });

    testWidgets('should work without the Together tab', (tester) async {
      final tabs = AppTab.values.where((t) => t != AppTab.together).toList();
      await tester.pumpWidget(createWidgetUnderTest(tabs: tabs));
      await tester.pumpAndSettle();

      expect(tabLabels(tester), ['Home', 'Discover', 'Library', 'Me']);
      await goTo(tester, AppTab.me);
      expect(find.byType(ProfilePage).hitTestable(), findsOneWidget);

      // Asking for a tab that is not shown falls back to the first one.
      searchProvider.setSelectedTab(AppTab.together);
      await tester.pumpAndSettle();
      expect(find.byType(HomePage).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    // Five tabs on the narrowest supported phone (iPhone SE 1st gen, 320 dp).
    for (final locale in const [Locale('en'), Locale('fr')]) {
      testWidgets(
        'should fit the five tabs on a 320 dp wide phone in ${locale.languageCode}',
        (tester) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(createWidgetUnderTest(locale: locale));
          await tester.pumpAndSettle();

          expect(tabLabels(tester), hasLength(5));
          for (final tab in AppTab.values) {
            await goTo(tester, tab);
            expect(tester.takeException(), isNull, reason: tab.name);
          }
        },
      );
    }
  });

  group('state kept across tabs', () {
    testWidgets('should keep the state of a tab when leaving and coming back', (
      tester,
    ) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      await goTo(tester, AppTab.library);
      final listsState = tester.state(find.byType(ListsOverview));
      await tester.tap(find.text('History').last);
      await tester.pumpAndSettle();
      expect(find.byType(SeenHistoryPage).hitTestable(), findsOneWidget);

      await goTo(tester, AppTab.me);
      await goTo(tester, AppTab.library);

      // Same section, same page instances: nothing was rebuilt from scratch.
      expect(searchProvider.librarySection, LibrarySection.history);
      expect(find.byType(SeenHistoryPage).hitTestable(), findsOneWidget);
      expect(
        tester.state(find.byType(ListsOverview, skipOffstage: false)),
        same(listsState),
      );
    });

    testWidgets('should keep a swipe session through a tab round trip', (
      tester,
    ) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();
      await goTo(tester, AppTab.discover);

      swipeSession.setFilter(MediaKind.series);
      swipeSession.record(
        SwipeDecision(
          mediaKey: '1:tv',
          kind: SwipeDecisionKind.added,
          at: DateTime(2026, 11, 14),
        ),
      );
      swipeSession.record(
        SwipeDecision(
          mediaKey: '2:tv',
          kind: SwipeDecisionKind.passed,
          at: DateTime(2026, 11, 14),
        ),
      );

      await goTo(tester, AppTab.home);
      await goTo(tester, AppTab.discover);

      final session = tester
          .element(find.byType(SearchPage))
          .read<SwipeSessionProvider>();
      expect(session, same(swipeSession));
      expect(session.filter, MediaKind.series);
      expect(session.addedCount, 1);
      expect(session.passedCount, 1);
      expect(session.canUndo, isTrue);
      expect(session.undo()?.mediaKey, '2:tv');
      expect(session.decisions.single.mediaKey, '1:tv');
    });

    testWidgets('should keep a Together session through a tab round trip', (
      tester,
    ) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();
      await goTo(tester, AppTab.together);

      togetherSession.addParticipant(
        const TogetherParticipant(
          name: 'Lea',
          entries: [
            SharedMediaEntry(1, MediaType.movie),
            SharedMediaEntry(2, MediaType.tv),
          ],
        ),
      );
      togetherSession.castVote('Lea', '1:movie');

      await goTo(tester, AppTab.library);
      await goTo(tester, AppTab.together);

      final session = tester
          .element(find.byType(TogetherPage))
          .read<TogetherSessionProvider>();
      expect(session, same(togetherSession));
      expect(session.participants.single.name, 'Lea');
      expect(session.participants.single.entries, [
        const SharedMediaEntry(1, MediaType.movie),
        const SharedMediaEntry(2, MediaType.tv),
      ]);
      expect(session.votes, {
        'Lea': {'1:movie'},
      });
    });

    testWidgets('should hide the tab bar while a Together vote is running', (
      tester,
    ) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();
      await goTo(tester, AppTab.together);

      togetherSession.addParticipant(const TogetherParticipant(name: 'Lea'));
      togetherSession.startVote();
      await tester.pumpAndSettle();
      expect(find.byType(AppTabBar), findsNothing);
      expect(find.byType(TogetherPage).hitTestable(), findsOneWidget);

      togetherSession.endVote();
      await tester.pumpAndSettle();
      expect(find.byType(AppTabBar), findsOneWidget);
      // Leaving the vote keeps the participants.
      expect(togetherSession.participants, hasLength(1));
    });
  });

  group('lazy tabs', () {
    testWidgets('should build only the Home page at startup', (tester) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      expect(find.byType(HomePage), findsOneWidget);
      // Unvisited tabs are not even instantiated (#610).
      for (final type in [SearchPage, LibraryPage, TogetherPage, ProfilePage]) {
        expect(find.byType(type, skipOffstage: false), findsNothing);
      }
    });

    testWidgets(
      'should build a tab on its first visit and keep Home state alive',
      (tester) async {
        await tester.pumpWidget(createWidgetUnderTest());
        await tester.pumpAndSettle();

        final homeState = tester.state(
          find.byType(HomePage, skipOffstage: false),
        );
        expect(find.byType(SearchPage, skipOffstage: false), findsNothing);

        await goTo(tester, AppTab.discover);
        expect(find.byType(SearchPage, skipOffstage: false), findsOneWidget);
        expect(
          tester.state(find.byType(HomePage, skipOffstage: false)),
          same(homeState),
        );

        await goTo(tester, AppTab.me);
        expect(find.byType(ProfilePage, skipOffstage: false), findsOneWidget);

        await goTo(tester, AppTab.home);
        expect(
          tester.state(find.byType(HomePage, skipOffstage: false)),
          same(homeState),
        );
      },
    );
  });

  group('automatic cache warm-up', () {
    testWidgets('should start the warm-up only after MainPage.warmupDelay', (
      tester,
    ) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      verifyNever(() => mockRepository.startAutomaticCacheWarmup());

      await tester.pump(MainPage.warmupDelay);
      await tester.pump();

      verify(() => mockRepository.startAutomaticCacheWarmup()).called(1);
    });

    testWidgets(
      'should schedule the warm-up while onboarding is still active',
      (tester) async {
        // No stored credential: onboarding is not completed.
        final onboardSettings = SettingsProvider(
          mockSharedPreferences,
          FakeTmdbCredentialStore(),
        );

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<SearchProvider>.value(
                value: searchProvider,
              ),
              ChangeNotifierProvider<SettingsProvider>.value(
                value: onboardSettings,
              ),
              ChangeNotifierProvider<AchievementProvider>.value(
                value: mockAchievementProvider,
              ),
              ChangeNotifierProvider<SwipeSessionProvider>.value(
                value: swipeSession,
              ),
              ChangeNotifierProvider<TogetherSessionProvider>.value(
                value: togetherSession,
              ),
              ChangeNotifierProvider<BookLibraryProvider>.value(
                value: bookProvider,
              ),
            ],
            child: MaterialApp(
              theme: const DefaultLightPalette().toThemeData(),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const MainPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(OnboardingPage), findsOneWidget);
        verifyNever(() => mockRepository.startAutomaticCacheWarmup());

        await tester.pump(MainPage.warmupDelay);
        await tester.pump();

        verify(() => mockRepository.startAutomaticCacheWarmup()).called(1);
      },
    );
  });

  group('Library tab', () {
    testWidgets('should show Lists and History behind a segment', (
      tester,
    ) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();
      await goTo(tester, AppTab.library);

      expect(find.byType(AppSegmented<LibrarySection>), findsOneWidget);
      expect(find.byType(ListsOverview).hitTestable(), findsOneWidget);
      expect(find.byType(SeenHistoryPage).hitTestable(), findsNothing);

      await tester.tap(find.text('History').last);
      await tester.pumpAndSettle();
      expect(find.byType(SeenHistoryPage).hitTestable(), findsOneWidget);
      expect(find.byType(ListsOverview).hitTestable(), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('should send the empty-state search action to Discover', (
      tester,
    ) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();
      await goTo(tester, AppTab.library);
      await tester.tap(find.byKey(const ValueKey('library_list_watchlist')));
      await tester.pumpAndSettle();
      expect(find.byType(SavedMediaPage), findsOneWidget);

      await tester.tap(find.text('Fill by swiping').hitTestable());
      await tester.pumpAndSettle();

      expect(find.byType(SavedMediaPage), findsNothing);
      expect(searchProvider.selectedTab, AppTab.discover);
      expect(find.byType(SearchPage).hitTestable(), findsOneWidget);
    });
  });

  group('Together tab', () {
    testWidgets('should show session setup screen', (tester) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();
      await goTo(tester, AppTab.together);

      expect(find.byType(TogetherPage), findsOneWidget);
      expect(find.text('Session Setup'), findsOneWidget);
    });
  });

  group('shared list deep link', () {
    const events = EventChannel('com.llfbandit.app_links/events');
    const messages = MethodChannel('com.llfbandit.app_links/messages');

    testWidgets('should open the import dialog, then the Library lists', (
      tester,
    ) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      MockStreamHandlerEventSink? sink;
      messenger.setMockMethodCallHandler(messages, (call) async => null);
      messenger.setMockStreamHandler(
        events,
        MockStreamHandler.inline(
          onListen: (args, eventSink) {
            sink = eventSink;
          },
        ),
      );
      addTearDown(() {
        messenger.setMockMethodCallHandler(messages, null);
        messenger.setMockStreamHandler(events, null);
      });

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();
      await goTo(tester, AppTab.library);
      await tester.tap(find.text('History').last);
      await goTo(tester, AppTab.me);

      sink!.success('mediavore://share?name=Weekend&items=1:movie');
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('incoming_list_import_button')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('incoming_list_import_button')));
      await tester.pumpAndSettle();

      expect(find.text('Confirm Import'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Weekend'), findsOneWidget);

      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();

      verify(() => mockRepository.createList('Weekend')).called(1);
      expect(find.text('Confirm Import'), findsNothing);
      expect(searchProvider.selectedTab, AppTab.library);
      expect(searchProvider.librarySection, LibrarySection.lists);
      expect(find.byType(ListsOverview).hitTestable(), findsOneWidget);
    });

    testWidgets('should open the import dialog exactly once for the initial '
        'link', (tester) async {
      // Faithful to app_links on a cold start: the launch link answers
      // getInitialLink AND the event channel replays it on the first listen
      // (the native pendingLinks). MainPage reads only the stream, so the
      // launch link must reach the handler exactly once.
      const link = 'https://mediavore.app/share?name=Cinema&items=1:movie,2:tv';
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        messages,
        (call) async => call.method == 'getInitialLink' ? link : null,
      );
      messenger.setMockStreamHandler(
        events,
        MockStreamHandler.inline(
          onListen: (args, eventSink) {
            eventSink.success(link);
          },
        ),
      );
      addTearDown(() {
        messenger.setMockMethodCallHandler(messages, null);
        messenger.setMockStreamHandler(events, null);
      });

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('incoming_list_import_button')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('incoming_list_import_button')));
      await tester.pumpAndSettle();

      expect(find.text('Confirm Import'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Cinema'), findsOneWidget);
    });

    testWidgets('should show a SnackBar instead of a sheet for a share link '
        'with nothing to import', (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      MockStreamHandlerEventSink? sink;
      messenger.setMockMethodCallHandler(messages, (call) async => null);
      messenger.setMockStreamHandler(
        events,
        MockStreamHandler.inline(
          onListen: (args, eventSink) {
            sink = eventSink;
          },
        ),
      );
      addTearDown(() {
        messenger.setMockMethodCallHandler(messages, null);
        messenger.setMockStreamHandler(events, null);
      });

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      sink!.success('mediavore://share?items=%%%');
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('incoming_list_import_button')),
        findsNothing,
      );
      expect(
        find.text('This share link contains no movie or series to import.'),
        findsOneWidget,
      );
    });
  });

  group('achievement banner', () {
    const achievement = Achievement(
      id: 'first_movie',
      title: 'First steps',
      description: 'Watch a movie',
      iconPath: '',
    );

    for (final tab in [AppTab.home, AppTab.library, AppTab.me]) {
      testWidgets('should show an unlocked achievement on ${tab.name}', (
        tester,
      ) async {
        await tester.pumpWidget(createWidgetUnderTest());
        await tester.pumpAndSettle();
        await goTo(tester, tab);

        achievements.add([achievement]);
        await tester.pump();
        // Let the banner slide in.
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        expect(find.text('Achievement Unlocked!'), findsOneWidget);
        expect(find.text('First steps'), findsOneWidget);
        // Below the status bar and the app bar, never over the tab bar.
        final banner = tester.getRect(find.text('First steps'));
        expect(banner.top, greaterThan(kToolbarHeight));
        expect(
          banner.bottom,
          lessThan(tester.getRect(find.byType(AppTabBar)).top),
        );
        expect(tester.takeException(), isNull);

        // Auto-dismissed after 4 s, sliding out.
        await tester.pump(const Duration(seconds: 5));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('First steps'), findsNothing);
      });
    }

    testWidgets('should open the achievement once when the banner is tapped '
        'twice', (tester) async {
      when(() => mockAchievementProvider.families).thenReturn([]);
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      achievements.add([achievement]);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      await tester.tap(find.text('First steps'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('First steps'), warnIfMissed: false);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(AchievementsPage), findsOneWidget);
      expect(find.text('Achievement Unlocked!'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('should not fail when the page is disposed while the banner '
        'is shown and its auto-dismiss fires later', (tester) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();
      achievements.add([achievement]);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('First steps'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      // The auto-dismiss timer fires after the page is gone.
      await tester.pump(const Duration(seconds: 5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('should cancel the auto-dismiss when the page is disposed '
        'while the banner is shown', (tester) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();
      achievements.add([achievement]);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('First steps'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      // No pump past the 4 s: flutter_test fails the test if a timer is
      // still pending once it ends.
      expect(tester.takeException(), isNull);
    });

    Achievement makeAchievement(String id, String title) => Achievement(
      id: id,
      title: title,
      description: 'Desc $id',
      iconPath: '',
    );

    testWidgets(
      'should show individual banners when <= 3 achievements unlock',
      (tester) async {
        await tester.pumpWidget(createWidgetUnderTest());
        await tester.pumpAndSettle();

        achievements.add([makeAchievement('a1', 'First')]);
        achievements.add([makeAchievement('a2', 'Second')]);
        achievements.add([makeAchievement('a3', 'Third')]);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        expect(find.text('First'), findsOneWidget);
        expect(find.text('You unlocked 3 achievements!'), findsNothing);

        // Dismiss first -> second appears -> dismiss -> third appears.
        await tester.pump(const Duration(seconds: 5));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Second'), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Third'), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Third'), findsNothing);
      },
    );

    testWidgets(
      'should show one grouped banner when > 3 achievements unlock and open '
      'AchievementsPage on tap',
      (tester) async {
        when(() => mockAchievementProvider.families).thenReturn([]);
        await tester.pumpWidget(createWidgetUnderTest());
        await tester.pumpAndSettle();

        achievements.add([
          makeAchievement('a1', 'One'),
          makeAchievement('a2', 'Two'),
          makeAchievement('a3', 'Three'),
          makeAchievement('a4', 'Four'),
        ]);
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        expect(
          find.byKey(const ValueKey('achievement_banner_grouped')),
          findsOneWidget,
        );
        expect(find.text('You unlocked 4 achievements!'), findsOneWidget);
        expect(find.text('Tap to see them.'), findsOneWidget);

        await tester.tap(find.text('You unlocked 4 achievements!'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));

        expect(find.byType(AchievementsPage), findsOneWidget);
        expect(find.text('You unlocked 4 achievements!'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('should show grouped banner in French when locale is fr', (
      tester,
    ) async {
      await tester.pumpWidget(
        createWidgetUnderTest(locale: const Locale('fr')),
      );
      await tester.pumpAndSettle();

      achievements.add([
        makeAchievement('a1', 'One'),
        makeAchievement('a2', 'Two'),
        makeAchievement('a3', 'Three'),
        makeAchievement('a4', 'Four'),
      ]);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Vous avez débloqué 4 succès !'), findsOneWidget);
      expect(find.text('Appuyez pour les voir.'), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets(
      'should merge pending queued banners into a grouped banner when a '
      'large batch arrives',
      (tester) async {
        await tester.pumpWidget(createWidgetUnderTest());
        await tester.pumpAndSettle();

        // First banner is shown immediately; second stays pending in the queue.
        achievements.add([makeAchievement('a1', 'First')]);
        achievements.add([makeAchievement('a2', 'Pending')]);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('First'), findsOneWidget);

        // Large batch arrives while 'Pending' is still in the queue.
        achievements.add([
          makeAchievement('a3', 'Three'),
          makeAchievement('a4', 'Four'),
          makeAchievement('a5', 'Five'),
          makeAchievement('a6', 'Six'),
        ]);
        await tester.pump();

        // Let 'First' auto-dismiss; the next banner must be a single grouped
        // banner of 5 (Pending + 4 new), not 'Pending' individually.
        await tester.pump(const Duration(seconds: 5));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(seconds: 1));

        expect(find.text('Pending'), findsNothing);
        expect(find.text('You unlocked 5 achievements!'), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
      },
    );
  });

  group('TMDB credential', () {
    testWidgets('first launch without a key shows the onboarding', (
      WidgetTester tester,
    ) async {
      when(
        () => mockSharedPreferences.setBool(any(), any()),
      ).thenAnswer((_) async => true);
      settingsProvider = SettingsProvider(
        mockSharedPreferences,
        FakeTmdbCredentialStore(),
      );
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      expect(find.byType(OnboardingPage), findsOneWidget);

      await tester.tap(find.byKey(const Key('onboarding_skip')));
      await tester.pumpAndSettle();

      expect(find.byType(OnboardingPage), findsNothing);
      expect(
        find.text(fallbackLocalizations.tmdbCredentialLater),
        findsOneWidget,
      );
      verify(
        () => mockSharedPreferences.setBool(
          SettingsProvider.onboardingCompletedKey,
          true,
        ),
      ).called(1);
    });

    test('should point to the Me tab, not to tabs that no longer exist', () {
      final en = lookupAppLocalizations(const Locale('en'));
      final fr = lookupAppLocalizations(const Locale('fr'));

      expect(en.tmdbCredentialLater, contains('${en.navMe} › '));
      expect(en.tmdbCredentialLater, contains(en.settingsTmdbCredential));
      expect(fr.tmdbCredentialLater, contains('Moi › Identifiant d\'API TMDB'));
      for (final gone in ['My Lists', 'Seen', 'Alerts', 'Mes listes', 'Vus']) {
        expect(en.tmdbCredentialLater, isNot(contains(gone)));
        expect(fr.tmdbCredentialLater, isNot(contains(gone)));
      }
    });
  });

  group('Me tab', () {
    testWidgets('should group Stats, Achievements and Settings', (
      tester,
    ) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      await goTo(tester, AppTab.me);

      expect(find.byType(ProfilePage), findsOneWidget);
      expect(find.byKey(const Key('profile_stats')), findsOneWidget);
      expect(find.byKey(const Key('profile_achievements')), findsOneWidget);
      expect(find.byKey(const Key('profile_settings')), findsOneWidget);
    });

    testWidgets('should not show a settings gear on any other tab', (
      tester,
    ) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      for (final tab in AppTab.values.where((t) => t != AppTab.me)) {
        await goTo(tester, tab);
        expect(find.byIcon(Icons.settings), findsNothing, reason: tab.name);
      }
    });
  });

  group('Discover tab scroll to top', () {
    List<MediaItem> manyItems() => [
      for (var i = 1; i <= 45; i++)
        MediaItem(
          id: i,
          title: 'Movie $i',
          overview: '',
          releaseDate: '2021-05-01',
          voteAverage: 8.0,
        ),
    ];

    testWidgets('should scroll Discover back to top when tapping the active '
        'Discover tab', (tester) async {
      when(
        () => mockRepository.getTrendingMedia(page: any(named: 'page')),
      ).thenAnswer(
        (invocation) async =>
            invocation.namedArguments[#page] == 1 ? manyItems() : [],
      );

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      await goTo(tester, AppTab.discover);

      final controller = tester
          .widget<CustomScrollView>(
            find.descendant(
              of: find.byType(DiscoveryPage),
              matching: find.byType(CustomScrollView),
            ),
          )
          .controller!;
      controller.jumpTo(1500);
      await tester.pump();
      expect(controller.offset, 1500);

      // Re-tap the active Discover tab.
      await tester.tap(tabItem(AppTab.discover));
      await tester.pumpAndSettle();

      expect(controller.offset, 0);
    });

    testWidgets('should position the scroll-to-top button above AppTabBar and '
        'AppMessageHost without overlapping', (tester) async {
      when(
        () => mockRepository.getTrendingMedia(page: any(named: 'page')),
      ).thenAnswer(
        (invocation) async =>
            invocation.namedArguments[#page] == 1 ? manyItems() : [],
      );

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SearchProvider>.value(value: searchProvider),
            ChangeNotifierProvider<SettingsProvider>.value(
              value: settingsProvider,
            ),
            ChangeNotifierProvider<AchievementProvider>.value(
              value: mockAchievementProvider,
            ),
            ChangeNotifierProvider<BookLibraryProvider>.value(
              value: bookProvider,
            ),
            ChangeNotifierProvider<SwipeSessionProvider>.value(
              value: swipeSession,
            ),
            ChangeNotifierProvider<TogetherSessionProvider>.value(
              value: togetherSession,
            ),
          ],
          child: MaterialApp(
            theme: const DefaultLightPalette().toThemeData(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => AppMessageHost(child: child!),
            home: const MainPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await goTo(tester, AppTab.discover);

      final controller = tester
          .widget<CustomScrollView>(
            find.descendant(
              of: find.byType(DiscoveryPage),
              matching: find.byType(CustomScrollView),
            ),
          )
          .controller!;
      controller.jumpTo(2200);
      await tester.pump();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 120));
      await tester.pumpAndSettle();

      showAppMessage(
        'Added to Watchlist',
        actionLabel: 'Undo',
        onAction: () {},
      );
      await tester.pumpAndSettle();

      final buttonRect = tester.getRect(
        find.byKey(const Key('discovery_scroll_to_top')),
      );
      final tabBarRect = tester.getRect(find.byType(AppTabBar));
      final messageRect = tester.getRect(find.text('Added to Watchlist'));

      expect(buttonRect.bottom, lessThanOrEqualTo(tabBarRect.top));
      expect(buttonRect.bottom, lessThanOrEqualTo(messageRect.top));

      // Dismiss the message so its auto-dismiss timer does not remain pending.
      appMessageController.dismiss();
      await tester.pump();
    });

    testWidgets(
      'should scroll Discover to top on iOS status bar tap when active',
      (tester) async {
        when(
          () => mockRepository.getTrendingMedia(page: any(named: 'page')),
        ).thenAnswer(
          (invocation) async =>
              invocation.namedArguments[#page] == 1 ? manyItems() : [],
        );

        tester.view.padding = const FakeViewPadding(top: 44);
        addTearDown(tester.view.resetPadding);

        await tester.pumpWidget(createWidgetUnderTest());
        await tester.pumpAndSettle();

        await goTo(tester, AppTab.discover);

        final controller = tester
            .widget<CustomScrollView>(
              find.descendant(
                of: find.byType(DiscoveryPage),
                matching: find.byType(CustomScrollView),
              ),
            )
            .controller!;
        controller.jumpTo(1500);
        await tester.pump();
        expect(controller.offset, 1500);

        tester.simulateStatusBarTap();
        await tester.pumpAndSettle();

        expect(controller.offset, 0);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  });
}

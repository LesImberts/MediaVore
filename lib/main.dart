import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart';
import 'package:isar_community/isar.dart';
import 'package:mediavore/core/database/app_database.dart';
import 'package:mediavore/core/di/injection.config.dart';
import 'package:mediavore/core/di/injection.dart';
import 'package:mediavore/core/di/startup_prefetch.dart';
import 'package:mediavore/core/l10n/app_language.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/l10n/locale_service.dart';
import 'package:mediavore/core/security/tmdb_credential_store.dart';
import 'package:mediavore/core/services/app_update_service.dart';
import 'package:mediavore/core/services/background_task_service.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/theme/font_licenses.dart';
import 'package:mediavore/core/utils/app_distribution.dart';
import 'package:mediavore/core/utils/manual_poster_store.dart';
import 'package:mediavore/core/utils/startup_trace.dart';
import 'package:mediavore/core/widgets/app_message.dart';
import 'package:mediavore/features/achievements/presentation/providers/achievement_provider.dart';
import 'package:mediavore/features/books/domain/repositories/book_library_repository.dart';
import 'package:mediavore/features/books/domain/repositories/book_repository.dart';
import 'package:mediavore/features/books/presentation/providers/book_library_provider.dart';
import 'package:mediavore/features/books/presentation/providers/book_search_provider.dart';
import 'package:mediavore/features/discovery/presentation/providers/swipe_session_provider.dart';
import 'package:mediavore/features/home/presentation/providers/home_session_provider.dart';
import 'package:mediavore/features/media_details/data/datasources/media_list_local_data_source.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mediavore/features/settings/presentation/providers/app_update_provider.dart';
import 'package:mediavore/features/settings/presentation/providers/settings_provider.dart';
import 'package:mediavore/features/together/presentation/providers/together_session_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'features/search/presentation/pages/main_page.dart';

const _localizationsDelegates = <LocalizationsDelegate<dynamic>>[
  AppLocalizations.delegate,
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];

final _supportedLocales = [
  for (final language in supportedAppLanguages) language.locale,
];

/// Device locales -> first supported language, else English.
Locale _resolveLocale(List<Locale>? deviceLocales, Iterable<Locale> _) =>
    resolveAppLanguage(deviceLocales ?? const []).locale;

Future<void> main() async {
  StartupTrace.start();
  debugPrint('--- App Starting ---');
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicenses();
  runApp(const BootstrapperApp());
}

/// Startup work run by [BootstrapperApp]. Safe to call again after a failure.
///
/// [tmdbHttpClientAdapter] replaces the transport of the TMDB [Dio] (its
/// interceptors are kept): app-level tests answer TMDB with a fake server.
/// Production leaves it null.
Future<void> bootstrapServices({HttpClientAdapter? tmdbHttpClientAdapter}) {
  return StartupTrace.instance.span(
    'bootstrap',
    () => _bootstrapServices(tmdbHttpClientAdapter),
  );
}

Future<void> _bootstrapServices(
  HttpClientAdapter? tmdbHttpClientAdapter,
) async {
  // A previous attempt may have failed midway: release what it opened and
  // clear partial registrations so `init` can register everything again.
  if (locator.isRegistered<Isar>()) {
    final isar = locator<Isar>();
    if (isar.isOpen) await isar.close();
  }
  await locator.reset();

  // Open prefs, the documents dir, Isar and the secure stores in parallel;
  // DI then awaits the same futures in its own order, so none of them stacks
  // on the critical path.
  final prefetch = StartupPrefetch.start(
    loadPrefs: loadSharedPreferences,
    loadDocumentsDir: loadDocumentsDirectoryPath,
    loadIsar: openAppIsar,
    loadTmdb: loadTmdbCredentialStore,
    loadBooks: loadGoogleBooksKeyStore,
  );
  StartupPrefetch.active = prefetch;
  try {
    await StartupTrace.instance.span('di_init', () => init(locator));

    // The documents dir was already fetched by the prefetch (Isar depends on
    // it): reuse it instead of querying the platform again.
    final documentsPath = await prefetch.documentsDir.then<String?>(
      (path) => path,
      onError: (_) => null,
    );
    await StartupTrace.instance.span(
      'manual_poster_store',
      () => ManualPosterStore.init(documentsPath: documentsPath),
    );
    if (tmdbHttpClientAdapter != null) {
      locator<Dio>().httpClientAdapter = tmdbHttpClientAdapter;
    }
  } finally {
    StartupPrefetch.active = null;
    if (!locator.isRegistered<Isar>()) {
      // `init` failed before DI could take ownership of the prefetched Isar:
      // nobody holds it, so close it and let a retry open it again.
      final isar = await prefetch.isar.then<Isar?>(
        (open) => open,
        onError: (_) => null,
      );
      if (isar != null && isar.isOpen) await isar.close();
      // Let the secure-store chain settle too, so a retry never touches the
      // Keystore/Keychain while this attempt still does.
      await prefetch.books.then<void>((_) {}, onError: (_) {});
    }
  }
}

/// Registers the workmanager background tasks, off the bootstrap critical
/// path: [MediaVoreApp] fires this after the first frame renders and never
/// awaits it, so a slow or failing platform registration cannot delay first
/// paint. Mobile-only and best-effort: failures are caught and logged, and
/// never reach the UI.
Future<void> registerBackgroundTasks() async {
  final isMobile =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  if (!isMobile) return;
  await StartupTrace.instance.span('workmanager', () async {
    try {
      await BackgroundTaskService.initialize();
      await BackgroundTaskService.registerDailySync();
    } catch (e, stackTrace) {
      debugPrint('Failed to init workmanager: $e');
      debugPrint(stackTrace.toString());
    }
  });
}

class BootstrapperApp extends StatefulWidget {
  const BootstrapperApp({
    super.key,
    this.initializer = bootstrapServices,
    this.app = const MediaVoreApp(),
  });

  final Future<void> Function() initializer;
  final Widget app;

  @override
  State<BootstrapperApp> createState() => _BootstrapperAppState();
}

class _BootstrapperAppState extends State<BootstrapperApp> {
  bool _isInit = false;
  bool _isLoading = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    // Allow the first frame to paint the spinner BEFORE starting any heavy init
    WidgetsBinding.instance.addPostFrameCallback((_) {
      StartupTrace.instance.mark('loading_frame');
      _initializeApp();
    });
  }

  Future<void> _initializeApp() async {
    if (_isLoading) return;
    _isLoading = true;
    if (_error != null) setState(() => _error = null);
    try {
      await widget.initializer();

      if (mounted) setState(() => _isInit = true);
    } catch (e, stackTrace) {
      debugPrint('Fatal error during initialization: $e');
      debugPrint(stackTrace.toString());
      if (mounted) setState(() => _error = e);
    } finally {
      _isLoading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isInit) return widget.app;

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppPalette.defaultDark.toThemeData(),
      localizationsDelegates: _localizationsDelegates,
      supportedLocales: _supportedLocales,
      localeListResolutionCallback: _resolveLocale,
      home: _error == null
          ? const _LoadingScreen()
          : _StartupErrorScreen(error: _error!, onRetry: _initializeApp),
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(color: Colors.white),
            const SizedBox(height: 16),
            Text(
              context.l10n.appLoading,
              style: const TextStyle(color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

class _StartupErrorScreen extends StatelessWidget {
  const _StartupErrorScreen({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.error_outline,
                  size: 56,
                  color: theme.colorScheme.error,
                ),
                const SizedBox(height: 16),
                Text(
                  context.l10n.appStartupFailedTitle,
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  context.l10n.appStartupFailedMessage,
                  style: theme.textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: Text(context.l10n.commonRetry),
                ),
                const SizedBox(height: 16),
                ExpansionTile(
                  title: Text(
                    context.l10n.appStartupTechnicalDetails,
                    style: theme.textTheme.bodySmall,
                  ),
                  children: [
                    SelectableText(
                      error.toString(),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Default [MediaVoreApp.registerBackgroundTasks]: the top-level
/// [registerBackgroundTasks]. Named because the parameter shadows the function
/// in `MediaVoreApp`'s initializer.
const defaultRegisterBackgroundTasks = registerBackgroundTasks;

class MediaVoreApp extends StatefulWidget {
  const MediaVoreApp({
    super.key,
    this.registerBackgroundTasks = defaultRegisterBackgroundTasks,
  });

  /// Best-effort registration of the workmanager tasks, fired (and never
  /// awaited) after the first frame. Injectable so tests can stub or fail it.
  final Future<void> Function() registerBackgroundTasks;

  @override
  State<MediaVoreApp> createState() => _MediaVoreAppState();
}

class _MediaVoreAppState extends State<MediaVoreApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      StartupTrace.instance.mark('app_first_frame');
      // Off the bootstrap critical path: background registration runs after
      // first paint, best-effort, so startup never waits on it.
      // Future.sync also turns a synchronous throw into an error, so an
      // injected callback cannot throw out of the frame either.
      unawaited(
        Future<void>.sync(widget.registerBackgroundTasks).catchError((
          Object error,
          StackTrace stackTrace,
        ) {
          debugPrint('Failed to register background tasks: $error');
          debugPrint(stackTrace.toString());
        }),
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    // Keeps TMDB requests in sync when "System" follows the device.
    locator<LocaleService>().handleDeviceLocalesChanged();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (context) {
            final repo = locator<MediaRepository>();
            return LibraryProvider(repo);
          },
        ),
        ChangeNotifierProvider(
          create: (context) {
            final repo = locator<MediaRepository>();
            return NotificationProvider(repo);
          },
        ),
        ChangeNotifierProvider(
          create: (context) {
            final repo = locator<MediaRepository>();
            return CacheAdminProvider(
              repo,
              localeService: locator<LocaleService>(),
            );
          },
        ),
        ChangeNotifierProvider(
          create: (context) {
            final repo = locator<MediaRepository>();
            return SearchProvider(
              repo,
              localeService: locator<LocaleService>(),
              prefs: locator<SharedPreferences>(),
              libraryProvider: context.read<LibraryProvider>(),
              notificationProvider: context.read<NotificationProvider>(),
              cacheAdminProvider: context.read<CacheAdminProvider>(),
            );
          },
        ),
        ChangeNotifierProvider(
          create: (context) {
            final prefs = locator<SharedPreferences>();
            return SettingsProvider(
              prefs,
              locator<TmdbCredentialStore>(),
              localeService: locator<LocaleService>(),
              hasExistingUserData:
                  locator<MediaListLocalDataSource>().hasUserData,
            );
          },
        ),
        ChangeNotifierProvider(
          create: (context) => locator<AchievementProvider>(),
        ),
        ChangeNotifierProvider(
          create: (context) =>
              BookLibraryProvider(locator<BookLibraryRepository>()),
        ),
        ChangeNotifierProvider(
          create: (context) => BookSearchProvider(
            repository: locator<BookRepository>(),
            library: locator<BookLibraryRepository>(),
            language: () => locator<LocaleService>().current.code,
          ),
        ),
        // Only the APK published on GitHub updates itself (#487): Google
        // Play forbids self-updates through REQUEST_INSTALL_PACKAGES.
        if (githubUpdatesEnabled)
          ChangeNotifierProvider(
            create: (context) => AppUpdateProvider(locator<AppUpdateService>()),
          ),
        // Session states live above the tabs so that they survive a change
        // of tab.
        ChangeNotifierProvider(create: (context) => HomeSessionProvider()),
        ChangeNotifierProvider(create: (context) => SwipeSessionProvider()),
        ChangeNotifierProvider(create: (context) => TogetherSessionProvider()),
      ],
      builder: (context, child) {
        final settings = context.watch<SettingsProvider>();
        return MaterialApp(
          onGenerateTitle: (context) => context.l10n.appTitle,
          localizationsDelegates: _localizationsDelegates,
          supportedLocales: _supportedLocales,
          locale: settings.locale,
          localeListResolutionCallback: _resolveLocale,
          // Keeps `intl` formatting (DateFormat, NumberFormat) on the app
          // language.
          builder: (context, child) => Builder(
            builder: (context) {
              Intl.defaultLocale = Localizations.localeOf(
                context,
              ).toLanguageTag();
              // Above the navigator: feedback messages stay visible over
              // pushed pages, sheets and dialogs.
              return AppMessageHost(child: child!);
            },
          ),
          theme: settings.lightPalette.toThemeData(),
          darkTheme: settings.darkPalette.toThemeData(),
          themeMode: settings.themeMode,
          home: const MainPage(),
          debugShowCheckedModeBanner: false,
        );
      },
    );
  }
}

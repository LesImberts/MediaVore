// App-level test harness (#462): boots the real app (real DI, real Isar,
// real providers) against a fake TMDB server. Journeys that cross screens go
// in `test/app/journeys/`; see `.ai/rules/testing.md`.
import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mediavore/core/di/injection.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/domain/entities/seen_item.dart';
import 'package:mediavore/core/navigation/app_tab.dart';
import 'package:mediavore/core/security/tmdb_credential_store.dart';
import 'package:mediavore/features/media_details/presentation/pages/media_detail_page.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:mediavore/features/search/presentation/pages/main_page.dart';
import 'package:mediavore/features/settings/presentation/providers/settings_provider.dart';
import 'package:mediavore/main.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import 'package:workmanager_android/workmanager_android.dart';

import '../helpers/fake_image_cache.dart';
import '../helpers/fake_image_http.dart';
import '../helpers/fake_tmdb.dart';

/// App booted by the running test.
TestApp? _current;

bool get _isLiveBinding =>
    WidgetsBinding.instance is LiveTestWidgetsFlutterBinding;

/// Well-formed TMDB v3 key (32 hex digits) used by default.
const String testTmdbCredential = '0123456789abcdef0123456789abcdef';

/// Initial state of the app, written before the first frame: preferences and
/// TMDB key directly in their stores, lists and history through the real
/// repository.
class AppSeed {
  const AppSeed({
    this.tmdbCredential = testTmdbCredential,
    this.prefs = const {},
    this.lists = const {},
    this.seen = const [],
  });

  /// Stored TMDB credential; null for a first launch without a key.
  final String? tmdbCredential;

  /// Initial SharedPreferences values (settings). The startup update check
  /// is off unless a test sets [SettingsProvider.autoCheckUpdatesKey]: it
  /// would call GitHub, which no fake answers.
  final Map<String, Object> prefs;

  Map<String, Object> get _effectivePrefs => {
    SettingsProvider.autoCheckUpdatesKey: false,
    ...prefs,
  };

  /// Lists to create, by name, with their items in order.
  final Map<String, List<MediaItem>> lists;

  /// Seen history.
  final List<SeenItem> seen;
}

/// The app booted by [bootTestApp].
class TestApp {
  TestApp._(this.tmdb, this.images, this.workmanager, this._links, this._dir);

  /// Fake TMDB server answering every API request.
  final FakeTmdb tmdb;

  /// Records the images the app loaded (always a transparent PNG).
  final FakeImageService images;

  /// Records the background sync registrations.
  final FakeWorkmanager workmanager;

  final StreamController<String> _links;
  final Directory _dir;

  /// Real repository, for assertions on persisted state.
  MediaRepository get repository => locator<MediaRepository>();

  /// Delivers [uri] as an incoming deep link (`app_links`).
  Future<void> openLink(WidgetTester tester, Uri uri) async {
    _links.add(uri.toString());
    await pumpUntilSettled(tester);
  }
}

/// Boots the real app: `bootstrapServices` (real DI, real Isar in a
/// disposable `test/tmp_app_*` directory) then `MediaVoreApp`, with TMDB
/// answered by [tmdb] (a default [FakeTmdb] when null).
///
/// Platform plugins are neutralised: path_provider, secure storage,
/// SharedPreferences, workmanager, app_links and the image cache (no
/// network, no sqflite). Everything is torn down at
/// the end of the test, which fails if a TMDB request was not covered.
Future<TestApp> bootTestApp(
  WidgetTester tester, {
  AppSeed seed = const AppSeed(),
  FakeTmdb? tmdb,
  FakeImageService? imageService,
  Widget Function(Widget)? wrapApp,
}) async {
  final server = tmdb ?? FakeTmdb();
  final live = _isLiveBinding;
  final Directory dir;

  if (live) {
    await _deleteLeftoverDatabase();
    // A reinstall within the test boots again with the platform still faked.
    final realWorkmanager = WorkmanagerPlatform.instance;
    if (realWorkmanager is! FakeWorkmanager) {
      await _cancelBackgroundTasks();
      addTearDown(() => WorkmanagerPlatform.instance = realWorkmanager);
    }
    final tmp = await getTemporaryDirectory();
    dir = Directory(
      '${tmp.path}/mediavore_test_${DateTime.now().microsecondsSinceEpoch}',
    )..createSync(recursive: true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    for (final entry in seed._effectivePrefs.entries) {
      await _writePref(prefs, entry.key, entry.value);
    }
    const storage = FlutterSecureStorage();
    await storage.deleteAll();
    if (seed.tmdbCredential != null) {
      await storage.write(
        key: TmdbCredentialStore.secureStorageKey,
        value: seed.tmdbCredential!,
      );
    }
    _simulateKeyboard(tester);
    _fakeImageHttp();
    _hostScreen(tester);
  } else {
    dir = Directory(
      '${Directory.current.path}/test/tmp_app_'
      '${DateTime.now().microsecondsSinceEpoch}',
    )..createSync(recursive: true);

    _fakePlatform(dir.path);
    // rootBundle caches asset loads across tests: a load a previous test left
    // pending on its fake clock would never complete in this one (big assets,
    // such as the achievement definitions, are decoded off the main isolate).
    rootBundle.clear();
    SharedPreferences.setMockInitialValues(seed._effectivePrefs);
    FlutterSecureStorage.setMockInitialValues({
      if (seed.tmdbCredential != null)
        TmdbCredentialStore.secureStorageKey: seed.tmdbCredential!,
    });
  }
  // On a device too: a real periodic sync (no initial delay) can run its
  // background isolate mid-test, against the real TMDB and the same Isar.
  final workmanager = FakeWorkmanager();
  WorkmanagerPlatform.instance = workmanager;
  // Incoming deep links are pushed by the test, on a device too.
  final links = _mockAppLinks(tester);

  final images = imageService ?? FakeImageService();
  CachedNetworkImageProvider.defaultCacheManager = fakeImageCacheManager(
    images,
    Directory('${dir.path}/images'),
  );

  // Safety net when a test skips [disposeTestApp]: no scratch dir leaks.
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  final app = _current = TestApp._(server, images, workmanager, links, dir);
  try {
    await tester.runAsync(() async {
      if (!live) await _initializeIsarCore();
      await bootstrapServices(tmdbHttpClientAdapter: server);
      await _applySeed(seed);
    });
    await tester.pumpWidget(
      wrapApp?.call(const MediaVoreApp()) ?? const MediaVoreApp(),
    );
    await pumpUntilSettled(tester);
    await _runDeferredCacheWarmup(tester, app);
  } catch (_) {
    // Close what the failed boot opened before reporting it.
    try {
      await disposeTestApp(tester, verifyTmdb: false);
    } catch (e) {
      debugPrint('[bootTestApp] teardown after a failed boot failed: $e');
    }
    rethrow;
  }
  return app;
}

/// Lets the cache warm-up that [MainPage] defers by [MainPage.warmupDelay]
/// run to its end at boot, as when it started with the first frame. Started
/// mid-journey, its Isar writes wait on the fake clock and a read made with
/// [WidgetTester.runAsync] then never completes.
Future<void> _runDeferredCacheWarmup(WidgetTester tester, TestApp app) async {
  await tester.pump(MainPage.warmupDelay);
  // Bounded: planning (progress still null) then one step per title.
  for (var round = 0; round < 50; round++) {
    await pumpUntilSettled(tester, quietSteps: 2);
    if (app.repository.cacheWarmupProgress.value == null) break;
  }
  await pumpUntilSettled(tester);
}

/// Simulated keyboard, as under `flutter test`: the integration_test binding
/// leaves text input to the platform, whose editing state can send back a
/// previous text after [WidgetTester.enterText].
void _simulateKeyboard(WidgetTester tester) {
  final input = tester.testTextInput;
  if (input.isRegistered) return;
  input.register();
  addTearDown(input.unregister);
}

/// The screen of `flutter test` (800x600 logical pixels, no insets, text
/// scale 1, en_US), which the journeys are written against: on a taller device
/// screen, Discover's two-title fixture page no longer scrolls, so its next
/// page never loads.
void _hostScreen(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(2400, 1800)
    ..devicePixelRatio = 3
    // No status bar, navigation bar or keyboard insets: a device's real ones
    // pushed the date picker's buttons below the 600 px screen.
    ..padding = FakeViewPadding.zero
    ..viewPadding = FakeViewPadding.zero
    ..viewInsets = FakeViewPadding.zero
    ..systemGestureInsets = FakeViewPadding.zero;
  tester.platformDispatcher
    ..textScaleFactorTestValue = 1
    ..localesTestValue = const [Locale('en', 'US')];
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearAllTestValues();
  });
}

/// No network, as under `flutter test`: the widgets that skip their image
/// only when `FLUTTER_TEST` is set load `NetworkImage`s on a device.
void _fakeImageHttp() {
  final previous = HttpOverrides.current;
  HttpOverrides.global = FakeImageHttpOverrides();
  addTearDown(() => HttpOverrides.global = previous);
}

/// The real database lives in the app documents directory on a device: a
/// run killed before [disposeTestApp] leaves it behind for the next one.
Future<void> _deleteLeftoverDatabase() async {
  final dir = await getApplicationDocumentsDirectory();
  for (final file in dir.listSync().whereType<File>()) {
    final name = file.uri.pathSegments.last;
    if (name.startsWith('${Isar.defaultName}.isar')) file.deleteSync();
  }
}

/// Cancels the background tasks a previous run (or a manual launch) left in
/// the device's real WorkManager, before it is faked.
///
/// The integration_test entry point does not run the Dart plugin registrant,
/// so the Android implementation is registered here: without it the call
/// reaches the placeholder and cancels nothing.
Future<void> _cancelBackgroundTasks() async {
  if (!Platform.isAndroid) return;
  WorkmanagerAndroid.registerWith();
  try {
    await Workmanager().cancelAll();
  } catch (e) {
    debugPrint('[bootTestApp] could not cancel background tasks: $e');
  }
}

Future<void> _writePref(SharedPreferences prefs, String key, Object value) =>
    switch (value) {
      final String v => prefs.setString(key, v),
      final bool v => prefs.setBool(key, v),
      final int v => prefs.setInt(key, v),
      final double v => prefs.setDouble(key, v),
      final List<String> v => prefs.setStringList(key, v),
      _ => throw ArgumentError.value(
        value,
        'seed.prefs[$key]',
        'Unsupported SharedPreferences type',
      ),
    };

Future<void>? _isarCore;

/// Loads the Isar native library once per test process.
/// A failed load is retried by the next test.
Future<void> _initializeIsarCore() => _isarCore ??=
    Isar.initializeIsarCore(download: true).catchError((Object e) {
      _isarCore = null;
      throw e;
    });

/// Fakes path_provider (scratch [root]); restores the previous instances and
/// clears the storage mocks at the end of the test.
///
/// The image cache is not restored: reading the default would build the real
/// `DefaultCacheManager` (sqflite on macOS, iOS and Android). It is parked on
/// a fake in the system temporary directory instead, so that a later test in
/// the same file never writes into a deleted scratch dir.
void _fakePlatform(String root) {
  final pathProvider = PathProviderPlatform.instance;
  final workmanager = WorkmanagerPlatform.instance;
  PathProviderPlatform.instance = _FakePathProvider(root);
  addTearDown(() {
    PathProviderPlatform.instance = pathProvider;
    WorkmanagerPlatform.instance = workmanager;
    CachedNetworkImageProvider.defaultCacheManager = fakeImageCacheManager(
      FakeImageService(),
      Directory('${Directory.systemTemp.path}/mediavore_test_images'),
    );
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
}

/// Tears down the app booted by [bootTestApp]: unmounts it, flushes the
/// pending timers, closes and deletes the database, resets the DI. Fails if
/// a TMDB request was not covered by the fake, unless [verifyTmdb] is false.
///
/// Must run inside the test body (before flutter_test checks that no timer
/// is pending); [testApp] does it.
Future<void> disposeTestApp(
  WidgetTester tester, {
  bool verifyTmdb = true,
}) async {
  final app = _current;
  if (app == null) return;
  _current = null;

  // Let pending loads finish: providers notify when their I/O completes.
  await pumpUntilSettled(tester);
  // Unmount, then run out the timers left by the tree (image cache cleanup,
  // auto-dismissed messages) on host fake time.
  await tester.pumpWidget(const SizedBox.shrink());
  if (_isLiveBinding) {
    await tester.pump();
  } else {
    await tester.pump(const Duration(minutes: 1));
  }
  // Reads started before the unmount (e.g. an achievement evaluation) still
  // run on real I/O: closing Isar under them leaves the native store in a
  // state that breaks the next app booted in this process.
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }

  if (locator.isRegistered<Isar>()) {
    final isar = locator<Isar>();
    if (isar.isOpen) {
      await _realAwait(tester, isar.close(deleteFromDisk: true));
    }
  }
  await _realAwait(tester, Future.sync(locator.reset));
  if (_isLiveBinding) {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await const FlutterSecureStorage().deleteAll();
  }
  await app._links.close();
  if (app._dir.existsSync()) app._dir.deleteSync(recursive: true);
  if (!verifyTmdb) return;
  expect(
    app.tmdb.unhandled,
    isEmpty,
    reason: 'TMDB requests not covered by FakeTmdb',
  );
}

/// Closes and reopens the app booted by [bootTestApp], as a user relaunching
/// it: unmounts the tree, then boots the services and the app again on the
/// same database, preferences and secure storage. [TestApp.tmdb] keeps
/// answering, and keeps its records.
Future<void> restartTestApp(WidgetTester tester) async {
  final app = _current;
  if (app == null) throw StateError('restartTestApp: no app booted');
  await pumpUntilSettled(tester);
  await tester.pumpWidget(const SizedBox.shrink());
  if (_isLiveBinding) {
    await tester.pump();
  } else {
    await tester.pump(const Duration(minutes: 1));
  }
  // bootstrapServices closes the open database (kept on disk) and resets
  // the DI before registering everything again.
  await tester.runAsync(
    () => bootstrapServices(tmdbHttpClientAdapter: app.tmdb),
  );
  await tester.pumpWidget(const MediaVoreApp());
  await pumpUntilSettled(tester);
}

/// [testWidgets] on the booted app: [bootTestApp], [body], then
/// [disposeTestApp] even when [body] fails. A failure of [body] is the one
/// reported: teardown problems never hide it.
void testApp(
  String description,
  Future<void> Function(WidgetTester tester, TestApp app) body, {
  AppSeed seed = const AppSeed(),
  FakeTmdb Function()? tmdb,
  FakeImageService Function()? imageService,
  Widget Function(Widget)? wrapApp,
  Timeout? timeout,
}) {
  testWidgets(description, (tester) async {
    final app = await bootTestApp(
      tester,
      seed: seed,
      tmdb: tmdb?.call(),
      imageService: imageService?.call(),
      wrapApp: wrapApp,
    );
    try {
      await body(tester, app);
    } catch (_) {
      try {
        await disposeTestApp(tester, verifyTmdb: false);
      } catch (e) {
        debugPrint('[testApp] teardown after a failure also failed: $e');
      }
      rethrow;
    }
    await disposeTestApp(tester);
  }, timeout: timeout);
}

/// Wipes the app as a reinstall (or a new phone) does: tears down the app
/// booted by [bootTestApp] (database, preferences, secure storage) and boots
/// a new one from [seed] with the same fake TMDB server.
///
/// The returned app replaces the previous one: [testApp] disposes it.
Future<TestApp> reinstallTestApp(
  WidgetTester tester, {
  AppSeed seed = const AppSeed(),
}) async {
  final previous = _current;
  if (previous == null) fail('no app to reinstall');
  await disposeTestApp(tester);
  return bootTestApp(tester, seed: seed, tmdb: previous.tmdb);
}

/// Waits for [future], which completes on real I/O (Isar), while letting
/// the fake-time microtasks it depends on run.
Future<T> _realAwait<T>(WidgetTester tester, Future<T> future) async {
  var done = false;
  late T result;
  Object? error;
  StackTrace? stack;
  unawaited(
    future.then(
      (value) {
        result = value;
        done = true;
      },
      onError: (Object e, StackTrace s) {
        error = e;
        stack = s;
        done = true;
      },
    ),
  );
  for (var i = 0; i < 1000 && !done; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }
  if (error != null) Error.throwWithStackTrace(error!, stack!);
  if (!done) fail('timed out waiting for real I/O');
  return result;
}

Future<void> _applySeed(AppSeed seed) async {
  final repository = locator<MediaRepository>();
  final existing = await repository.getAllListNames();
  for (final entry in seed.lists.entries) {
    if (!existing.contains(entry.key)) await repository.createList(entry.key);
    await repository.addAllToList(entry.value, entry.key);
  }
  if (seed.seen.isNotEmpty) await repository.markManyAsSeen(seed.seen);
}

/// Scrolls [finder] to the middle of its scrollable and waits for the
/// scroll to settle, before a tap: on a device a plain scroll (as
/// `scrollUntilVisible`) can stop with the target under a bar (tab bar,
/// sheet buttons) or keep moving on real time past the screen edge, and the
/// tap misses.
Future<void> centreForTap(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await pumpUntilSettled(tester);
}

/// Pumps frames and lets real I/O (Isar) complete until the app is idle:
/// no scheduled frame and no TMDB request in flight for [quietSteps]
/// consecutive steps.
///
/// Each step gives real time to native I/O ([realGap]) then advances fake
/// time by [step]. Bounded by [timeout] of fake time: an infinite animation
/// (spinner, shimmer) does not block, the pump just stops at the bound.
///
/// On a device, it also waits for the achievement banners to go away: they
/// stay up 4 s of real time over the top of the page (where the Library
/// lists and the Discover mode switch are) and swallow the next tap.
Future<void> pumpUntilSettled(
  WidgetTester tester, {
  Duration? step,
  Duration timeout = const Duration(seconds: 10),
  Duration? realGap,
  int quietSteps = 10,
}) async {
  // Bounded: a queue of banners shows one at a time, 300 ms apart.
  for (var round = 0; round < 10; round++) {
    await _settle(
      tester,
      step: step,
      timeout: timeout,
      realGap: realGap,
      quietSteps: quietSteps,
    );
    if (!_isLiveBinding || _achievementBanner.evaluate().isEmpty) return;
    for (var i = 0; i < 60 && _achievementBanner.evaluate().isNotEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
}

/// Pumps until [future] completes, giving real time to Isar at each step;
/// rethrows its error. For a chain of Isar writes with no frame or TMDB
/// request in between, which [pumpUntilSettled] can mistake for idle.
Future<void> pumpUntilDone(WidgetTester tester, Future<void> future) async {
  var done = false;
  Object? error;
  StackTrace? stack;
  unawaited(
    future.then(
      (_) => done = true,
      onError: (Object e, StackTrace s) {
        error = e;
        stack = s;
      },
    ),
  );
  await pumpUntil(tester, () => done || error != null);
  if (error != null) Error.throwWithStackTrace(error!, stack!);
  expect(done, isTrue, reason: 'still running');
}

/// Pumps until [condition] holds, giving real time to Isar at each step:
/// achievements follow the database through a watcher, on real time.
Future<void> pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  int steps = 300,
}) async {
  for (var i = 0; i < steps && !condition(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The banner `MainPage` shows when an achievement unlocks.
final Finder _achievementBanner = find.byWidgetPredicate((widget) {
  final key = widget.key;
  return key is ValueKey<String> && key.value.startsWith('achievement_banner_');
});

Future<void> _settle(
  WidgetTester tester, {
  required Duration? step,
  required Duration timeout,
  required Duration? realGap,
  required int quietSteps,
}) async {
  final live = _isLiveBinding;
  // On a device the clock is real: [quietSteps] steps of 60 ms outlast the
  // app's 500 ms debounces (search field), which schedule no frame.
  final effectiveStep = step ?? Duration(milliseconds: live ? 60 : 50);
  final effectiveGap = realGap ?? Duration(milliseconds: live ? 0 : 5);
  final adapter = _current?.tmdb;
  var quiet = 0;
  for (
    var elapsed = Duration.zero;
    elapsed < timeout;
    elapsed += effectiveStep
  ) {
    // Isar answers on a native port, outside fake time.
    if (effectiveGap > Duration.zero) {
      await tester.runAsync(() => Future<void>.delayed(effectiveGap));
    }
    await tester.pump(effectiveStep);
    final busy =
        tester.binding.hasScheduledFrame || (adapter?.inFlight ?? 0) > 0;
    quiet = busy ? 0 : quiet + 1;
    if (quiet >= quietSteps) return;
  }
}

/// Waits until no achievement banner covers the top of the screen: a
/// banner stays 4 s, and unlocks are evaluated on real I/O, so it can show
/// up after [pumpUntilSettled] returned.
Future<void> waitForAchievementBanners(WidgetTester tester) async {
  final banner = find.byWidgetPredicate(
    (w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('achievement_banner'),
  );
  for (var i = 0; i < 10 && banner.evaluate().isNotEmpty; i++) {
    await tester.pump(const Duration(seconds: 1));
    await pumpUntilSettled(tester);
  }
}

/// Selects [tab] in the tab bar.
Future<void> goToTab(WidgetTester tester, AppTab tab) async {
  await tester.tap(find.byKey(ValueKey(tab)));
  await pumpUntilSettled(tester);
}

/// Opens the detail page of the title [tmdbId], as a tap on a poster does.
Future<void> openDetail(
  WidgetTester tester,
  int tmdbId, {
  MediaType type = MediaType.movie,
}) async {
  final context = tester.element(find.byType(MainPage));
  unawaited(
    MediaDetailPage.show(
      context,
      MediaItem(
        id: tmdbId,
        title: '',
        overview: '',
        releaseDate: '',
        mediaType: type,
      ),
    ),
  );
  await pumpUntilSettled(tester);
}

/// Records the background sync registrations instead of scheduling them.
///
/// Implements [WorkmanagerAndroid] so that `Workmanager` keeps it on every
/// host (it replaces any other implementation by the host's one: on a Linux
/// CI runner, systemd timers).
class FakeWorkmanager extends Fake
    with MockPlatformInterfaceMixin
    implements WorkmanagerAndroid {
  final List<String> registered = [];
  bool initialized = false;

  @override
  Future<void> initialize(
    Function callbackDispatcher, {
    bool isInDebugMode = false,
  }) async => initialized = true;

  @override
  Future<void> registerPeriodicTask(
    String uniqueName,
    String taskName, {
    Duration? frequency,
    Duration? flexInterval,
    Map<String, dynamic>? inputData,
    Duration? initialDelay,
    Constraints? constraints,
    ExistingPeriodicWorkPolicy? existingWorkPolicy,
    BackoffPolicy? backoffPolicy,
    Duration? backoffPolicyDelay,
    String? tag,
    ForegroundServiceConfig? foregroundServiceConfig,
  }) async => registered.add(uniqueName);

  @override
  Future<void> registerOneOffTask(
    String uniqueName,
    String taskName, {
    Map<String, dynamic>? inputData,
    Duration? initialDelay,
    Constraints? constraints,
    bool expedited = false,
    ExistingWorkPolicy? existingWorkPolicy,
    BackoffPolicy? backoffPolicy,
    Duration? backoffPolicyDelay,
    String? tag,
    OutOfQuotaPolicy? outOfQuotaPolicy,
    ForegroundServiceConfig? foregroundServiceConfig,
  }) async => registered.add(uniqueName);
}

class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProvider(this.root);

  final String root;

  String _sub(String name) =>
      (Directory('$root/$name')..createSync(recursive: true)).path;

  @override
  Future<String?> getApplicationDocumentsPath() async => _sub('documents');

  @override
  Future<String?> getApplicationSupportPath() async => _sub('support');

  @override
  Future<String?> getApplicationCachePath() async => _sub('cache');

  @override
  Future<String?> getTemporaryPath() async => _sub('tmp');
}

/// No initial link; links pushed on the returned controller reach the app.
StreamController<String> _mockAppLinks(WidgetTester tester) {
  const messages = MethodChannel('com.llfbandit.app_links/messages');
  const events = EventChannel('com.llfbandit.app_links/events');
  final messenger = tester.binding.defaultBinaryMessenger;
  final links = StreamController<String>.broadcast();
  StreamSubscription<String>? forward;
  messenger.setMockMethodCallHandler(messages, (call) async => null);
  messenger.setMockStreamHandler(
    events,
    MockStreamHandler.inline(
      onListen: (arguments, sink) {
        forward = links.stream.listen(sink.success);
      },
      onCancel: (arguments) {
        unawaited(forward?.cancel());
      },
    ),
  );
  addTearDown(() {
    messenger.setMockMethodCallHandler(messages, null);
    messenger.setMockStreamHandler(events, null);
  });
  return links;
}

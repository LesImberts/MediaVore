import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mediavore/core/di/injection.dart';
import 'package:mediavore/main.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

void main() {
  group('BootstrapperApp', () {
    testWidgets('should show the app once initialization succeeds', (
      tester,
    ) async {
      var calls = 0;
      await tester.pumpWidget(
        BootstrapperApp(
          initializer: () async => calls++,
          app: const Text('APP', textDirection: TextDirection.ltr),
        ),
      );

      expect(find.text('Loading MediaVore...'), findsOneWidget);
      await tester.pump(); // post-frame callback
      await tester.pump();

      expect(calls, 1);
      expect(find.text('APP'), findsOneWidget);
    });

    testWidgets('should show a themed error screen and retry on failure', (
      tester,
    ) async {
      var calls = 0;
      final gate = Completer<void>();
      await tester.pumpWidget(
        BootstrapperApp(
          initializer: () async {
            calls++;
            if (calls == 1) throw StateError('boom');
            await gate.future;
          },
          app: const Text('APP', textDirection: TextDirection.ltr),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('MediaVore could not start'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      // Raw exception is hidden behind the collapsed details tile.
      expect(find.textContaining('boom'), findsNothing);

      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(find.text('Loading MediaVore...'), findsOneWidget);
      gate.complete();
      await tester.pump();

      expect(calls, 2);
      expect(find.text('APP'), findsOneWidget);
    });

    testWidgets('should ignore retry taps while an attempt is running', (
      tester,
    ) async {
      var calls = 0;
      final gate = Completer<void>();
      await tester.pumpWidget(
        BootstrapperApp(
          initializer: () async {
            calls++;
            if (calls == 1) throw StateError('boom');
            await gate.future;
            throw StateError('boom');
          },
          app: const SizedBox(),
        ),
      );
      await tester.pump();
      await tester.pump();

      await tester.tap(find.text('Retry'));
      await tester.pump();
      // Loading screen replaces the button, so a second tap cannot land.
      expect(find.text('Retry'), findsNothing);
      gate.complete();
      await tester.pump();

      expect(calls, 2);
      expect(find.text('Retry'), findsOneWidget);
    });
  });

  group('bootstrapServices', () {
    test('should close the prefetched Isar when init fails, so a retry '
        'opens it again', () async {
      await Isar.initializeIsarCore(download: true);
      final root = Directory(
        '${Directory.current.path}/test/tmp_bootstrap_retry_'
        '${DateTime.now().microsecondsSinceEpoch}',
      )..createSync(recursive: true);
      final pathProvider = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _FakePathProvider(root.path);
      FlutterSecureStorage.setMockInitialValues({});
      addTearDown(() async {
        if (locator.isRegistered<Isar>()) await locator<Isar>().close();
        await locator.reset();
        PathProviderPlatform.instance = pathProvider;
        SharedPreferences.setMockInitialValues({});
        FlutterSecureStorage.setMockInitialValues({});
        if (root.existsSync()) root.deleteSync(recursive: true);
      });

      // First attempt: prefs fail, which `init` awaits before Isar, while
      // the prefetch has opened Isar in parallel.
      SharedPreferencesStorePlatform.instance = _FailingPrefsStore();
      SharedPreferences.resetStatic();
      await expectLater(bootstrapServices(), throwsA(isA<StateError>()));
      expect(locator.isRegistered<Isar>(), isFalse);

      // Retry with working prefs: Isar must not be left open by the failed
      // attempt ("Instance has already been opened").
      SharedPreferences.setMockInitialValues({});
      await bootstrapServices();
      expect(locator<Isar>().isOpen, isTrue);
    });
  });
}

/// A SharedPreferences backend whose reads fail, to make `init` throw.
class _FailingPrefsStore extends SharedPreferencesStorePlatform
    with MockPlatformInterfaceMixin {
  Never _fail() => throw StateError('prefs unavailable');

  @override
  Future<Map<String, Object>> getAll() async => _fail();

  @override
  Future<bool> clear() async => _fail();

  @override
  Future<bool> remove(String key) async => _fail();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async =>
      _fail();
}

class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProvider(this.root);

  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async =>
      (Directory('$root/documents')..createSync(recursive: true)).path;
}

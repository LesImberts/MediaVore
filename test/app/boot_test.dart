import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/navigation/app_tab.dart';
import 'package:mediavore/core/navigation/app_tab_bar.dart';
import 'package:mediavore/core/services/background_task_service.dart';
import 'package:mediavore/features/onboarding/presentation/pages/onboarding_page.dart';
import 'package:mediavore/features/settings/presentation/pages/tmdb_credential_page.dart';
import 'package:mediavore/main.dart';

import 'harness.dart';

void main() {
  group('app boot', () {
    testApp('should show every tab without real network when a key is set', (
      tester,
      app,
    ) async {
      expect(find.byType(AppTabBar), findsOneWidget);
      for (final tab in AppTab.visibleTabs) {
        expect(find.byKey(ValueKey(tab)), findsOneWidget);
      }
      expect(find.byType(TmdbCredentialPage), findsNothing);
      // Every TMDB request reached the fake; any other is in `unhandled`.
      expect(app.tmdb.requestCount, greaterThan(0));
      expect(app.tmdb.unhandled, isEmpty);
      // Images came from the fake cache, never from image.tmdb.org.
      expect(app.images.requests, isNotEmpty);
      // The daily sync was scheduled on the fake, never on the host.
      expect(app.workmanager.registered, [fetchTaskIdentifier]);
    });

    testApp('should reach every tab', (tester, app) async {
      for (final tab in AppTab.visibleTabs) {
        await goToTab(tester, tab);
        final bar = tester.widget<AppTabBar>(find.byType(AppTabBar));
        expect(bar.selected, tab);
      }
    });

    testApp('should open the onboarding screen when no key is stored', (
      tester,
      app,
    ) async {
      expect(find.byType(OnboardingPage), findsOneWidget);
      expect(app.tmdb.requestCount, 0);
    }, seed: const AppSeed(tmdbCredential: null));

    testApp(
      'should boot even when background registration never completes',
      (tester, app) async {
        expect(find.byType(AppTabBar), findsOneWidget);
        expect(app.workmanager.registered, isEmpty);
      },
      // A hanging registration must not block the first frame: [MediaVoreApp]
      // fires it without awaiting it.
      wrapApp: (_) =>
          MediaVoreApp(registerBackgroundTasks: () => Completer<void>().future),
    );

    testApp('should boot even when background registration throws', (
      tester,
      app,
    ) async {
      expect(find.byType(AppTabBar), findsOneWidget);
      // The failure was caught and logged inside [registerBackgroundTasks]:
      // nothing got scheduled and the app stayed up.
      expect(app.workmanager.initialized, isFalse);
      expect(app.workmanager.registered, isEmpty);
    }, workmanagerOverride: _ThrowingWorkmanager());

    testApp(
      'should boot even when the workmanager initialization never completes',
      (tester, app) async {
        expect(find.byType(AppTabBar), findsOneWidget);
        expect(app.workmanager.registered, isEmpty);
      },
      // The real registration, on a platform call that hangs: before #611 the
      // bootstrap awaited it, so the app never showed.
      workmanagerOverride: _HangingWorkmanager(),
      timeout: const Timeout(Duration(seconds: 60)),
    );

    testApp(
      'should boot when an injected registration throws synchronously',
      (tester, app) async {
        expect(find.byType(AppTabBar), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
      // [MediaVoreApp] must not let any registration failure escape the
      // post-frame callback, not only the ones the real one already catches.
      wrapApp: (_) => MediaVoreApp(
        registerBackgroundTasks: () => throw StateError('registration failed'),
      ),
    );
  });
}

/// A [FakeWorkmanager] whose [FakeWorkmanager.initialize] fails, to prove the
/// real [registerBackgroundTasks] swallows it after the first frame.
class _ThrowingWorkmanager extends FakeWorkmanager {
  @override
  Future<void> initialize(
    Function callbackDispatcher, {
    bool isInDebugMode = false,
  }) async {
    throw StateError('workmanager initialize failed');
  }
}

/// A [FakeWorkmanager] whose [FakeWorkmanager.initialize] never completes.
class _HangingWorkmanager extends FakeWorkmanager {
  @override
  Future<void> initialize(
    Function callbackDispatcher, {
    bool isInDebugMode = false,
  }) => Completer<void>().future;
}

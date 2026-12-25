import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/services/app_update_service.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/utils/semver.dart';
import 'package:mediavore/features/settings/presentation/providers/app_update_provider.dart';
import 'package:mediavore/features/settings/presentation/widgets/app_update_dialog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

class _MockAppUpdateService extends Mock implements AppUpdateService {}

void main() {
  late _MockAppUpdateService mockService;

  const sampleRelease = GitHubRelease(
    tagName: 'v1.5.0',
    name: 'MediaVore v1.5.0',
    body: '- Added in-app updates',
    htmlUrl: 'https://github.com/Zimberts/MediaVore/releases/tag/v1.5.0',
    assets: [],
  );

  setUpAll(() {
    registerFallbackValue(sampleRelease);
    registerFallbackValue(CancelToken());
  });

  setUp(() {
    mockService = _MockAppUpdateService();
    when(
      () => mockService.checkForUpdate(
        currentVersion: any(named: 'currentVersion'),
      ),
    ).thenAnswer(
      (_) async => AppUpdateCheckResult(
        currentVersion: SemVer.parse('1.4.4'),
        remoteVersion: SemVer.parse('1.5.0'),
        release: sampleRelease,
        hasUpdate: true,
      ),
    );
  });

  Widget buildSubject(
    AppUpdateProvider provider, {
    UpdateUrlLauncher? urlLauncher,
    GitHubRelease release = sampleRelease,
    ThemeData? theme,
  }) => ChangeNotifierProvider<AppUpdateProvider>.value(
    value: provider,
    child: MaterialApp(
      theme: theme ?? ThemeData(),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: AppUpdateDialog(release: release, urlLauncher: urlLauncher),
      ),
    ),
  );

  /// A [GitHubRelease] with the given [body], mirroring `sampleRelease`.
  GitHubRelease releaseWith(String body) => GitHubRelease(
    tagName: 'v1.5.0',
    name: 'MediaVore v1.5.0',
    body: body,
    htmlUrl: 'https://github.com/Zimberts/MediaVore/releases/tag/v1.5.0',
    assets: const [],
  );

  /// The real v1.5.1 release body fetched from GitHub.
  String v151Body() =>
      File('test/fixtures/release_notes/v1.5.1.md').readAsStringSync();

  /// Plain text of every [Text], [RichText] and [SelectableText] in the tree.
  String dialogPlainText(WidgetTester tester) => [
    for (final widget in tester.widgetList<Text>(find.byType(Text)))
      widget.data ?? widget.textSpan?.toPlainText() ?? '',
    for (final widget in tester.widgetList<RichText>(find.byType(RichText)))
      widget.text.toPlainText(),
    for (final widget in tester.widgetList<SelectableText>(
      find.byType(SelectableText),
    ))
      widget.textSpan?.toPlainText() ?? '',
  ].join('\n');

  /// Fires the [TapGestureRecognizer] of every Markdown link, optionally
  /// restricted to the link whose text is [linkText] — the recognizers live on
  /// the text spans of the selectable Markdown, so they are invoked directly
  /// instead of synthesizing pointer events.
  void tapMarkdownLinks(WidgetTester tester, {String? linkText}) {
    final selectables = tester.widgetList<SelectableText>(
      find.descendant(
        of: find.byKey(AppUpdateDialog.changelogKey),
        matching: find.byType(SelectableText),
      ),
    );
    for (final selectable in selectables) {
      selectable.textSpan?.visitChildren((inlineSpan) {
        if (inlineSpan is TextSpan) {
          final recognizer = inlineSpan.recognizer;
          if (recognizer != null &&
              (linkText == null || inlineSpan.toPlainText() == linkText)) {
            (recognizer as TapGestureRecognizer).onTap!();
          }
        }
        return true;
      });
    }
  }

  group('AppUpdateDialog', () {
    testWidgets('should show download button and progress on Android', (
      tester,
    ) async {
      final downloadCompleter = Completer<File>();
      when(
        () => mockService.downloadAndVerifyApk(
          sampleRelease,
          cancelToken: any(named: 'cancelToken'),
          onProgress: any(named: 'onProgress'),
          onVerifying: any(named: 'onVerifying'),
        ),
      ).thenAnswer((invocation) {
        final onProgress =
            invocation.namedArguments[#onProgress] as void Function(double)?;
        onProgress?.call(0.4);
        return downloadCompleter.future;
      });
      when(() => mockService.installApk(any())).thenAnswer((_) async => true);

      final provider = AppUpdateProvider(mockService, isAndroid: true);
      await provider.checkForUpdate();

      await tester.pumpWidget(buildSubject(provider));
      await tester.pumpAndSettle();

      expect(find.textContaining('v1.5.0'), findsOneWidget);
      expect(find.textContaining('Added in-app updates'), findsOneWidget);
      expect(find.byKey(AppUpdateDialog.downloadButtonKey), findsOneWidget);

      await tester.tap(find.byKey(AppUpdateDialog.downloadButtonKey));
      await tester.pump();

      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.textContaining('40%'), findsOneWidget);

      downloadCompleter.complete(File('/tmp/mediavore-v1.5.0.apk'));
      await tester.pumpAndSettle();

      expect(find.byKey(AppUpdateDialog.installButtonKey), findsOneWidget);
    });

    testWidgets(
      'should show browser fallback when checksum verification fails',
      (tester) async {
        Uri? openedUrl;
        when(
          () => mockService.downloadAndVerifyApk(
            sampleRelease,
            cancelToken: any(named: 'cancelToken'),
            onProgress: any(named: 'onProgress'),
            onVerifying: any(named: 'onVerifying'),
          ),
        ).thenThrow(
          const ChecksumMismatchException(expected: 'aaa', actual: 'bbb'),
        );

        final provider = AppUpdateProvider(mockService, isAndroid: true);
        await provider.checkForUpdate();

        await tester.pumpWidget(
          buildSubject(
            provider,
            urlLauncher: (uri) async {
              openedUrl = uri;
              return true;
            },
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(AppUpdateDialog.downloadButtonKey));
        await tester.pumpAndSettle();

        expect(find.textContaining('SHA-256'), findsOneWidget);
        expect(
          find.byKey(AppUpdateDialog.openBrowserButtonKey),
          findsOneWidget,
        );

        await tester.tap(find.byKey(AppUpdateDialog.openBrowserButtonKey));
        await tester.pumpAndSettle();

        expect(openedUrl?.toString(), sampleRelease.htmlUrl);
      },
    );

    testWidgets('should show only browser launch on iOS', (tester) async {
      Uri? openedUrl;
      final provider = AppUpdateProvider(mockService, isAndroid: false);
      await provider.checkForUpdate();

      await tester.pumpWidget(
        buildSubject(
          provider,
          urlLauncher: (uri) async {
            openedUrl = uri;
            return true;
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(AppUpdateDialog.downloadButtonKey), findsNothing);
      expect(find.byKey(AppUpdateDialog.openBrowserButtonKey), findsOneWidget);

      await tester.tap(find.byKey(AppUpdateDialog.openBrowserButtonKey));
      await tester.pumpAndSettle();

      expect(openedUrl?.toString(), sampleRelease.htmlUrl);
    });

    testWidgets(
      'should render the v1.5.1 changelog as Markdown without raw markup',
      (tester) async {
        final provider = AppUpdateProvider(mockService, isAndroid: true);
        await provider.checkForUpdate();

        await tester.pumpWidget(
          buildSubject(provider, release: releaseWith(v151Body())),
        );
        await tester.pumpAndSettle();

        final rendered = dialogPlainText(tester);
        // No raw Markdown markers, no commit-hash or compare links.
        expect(rendered, isNot(contains('##')));
        expect(rendered, isNot(contains('**')));
        expect(
          rendered
              .split('\n')
              .where((line) => line.trimLeft().startsWith('* ')),
          isEmpty,
        );
        expect(rendered, isNot(contains('ab780d9')));
      },
    );

    testWidgets('should render the changelog sections and issue references', (
      tester,
    ) async {
      final provider = AppUpdateProvider(mockService, isAndroid: true);
      await provider.checkForUpdate();

      await tester.pumpWidget(
        buildSubject(provider, release: releaseWith(v151Body())),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(AppUpdateDialog.changelogKey), findsOneWidget);
      expect(find.textContaining('Bug fixes'), findsOneWidget);
      expect(find.textContaining('books:'), findsOneWidget);
      expect(find.textContaining('1.5.1 (2026-12-21)'), findsOneWidget);
    });

    testWidgets('should open the issue page when a Markdown link is tapped', (
      tester,
    ) async {
      final openedUrls = <Uri>[];
      final provider = AppUpdateProvider(mockService, isAndroid: true);
      await provider.checkForUpdate();

      await tester.pumpWidget(
        buildSubject(
          provider,
          release: releaseWith(v151Body()),
          urlLauncher: (uri) async {
            openedUrls.add(uri);
            return true;
          },
        ),
      );
      await tester.pumpAndSettle();

      tapMarkdownLinks(tester, linkText: '#593');
      await tester.pump();

      expect(openedUrls, [
        Uri.parse('https://github.com/Zimberts/MediaVore/issues/593'),
      ]);
    });

    testWidgets('should ignore http and javascript Markdown links', (
      tester,
    ) async {
      final openedUrls = <Uri>[];
      final provider = AppUpdateProvider(mockService, isAndroid: true);
      await provider.checkForUpdate();

      const body =
          'Check [http](http://example.com/evil) and '
          '[javascript](javascript:alert%281%29) and '
          '[https](https://example.com/ok).';

      await tester.pumpWidget(
        buildSubject(
          provider,
          release: releaseWith(body),
          urlLauncher: (uri) async {
            openedUrls.add(uri);
            return true;
          },
        ),
      );
      await tester.pumpAndSettle();

      tapMarkdownLinks(tester);
      await tester.pump();

      expect(openedUrls, [Uri.parse('https://example.com/ok')]);
    });

    testWidgets('should show the no-changelog placeholder for empty bodies', (
      tester,
    ) async {
      final provider = AppUpdateProvider(mockService, isAndroid: true);
      await provider.checkForUpdate();

      const checksumOnly =
          '<!-- mediavore-android-sha256 -->\n'
          '### Android APK\n\n'
          'SHA-256 (check with `sha256sum -c mediavore-v1.5.1.apk.sha256`):\n\n'
          '```\n'
          'df6ac26a07267b2b4e217a97c4b896399ef353d3dfef4f34211e00421b44d108 '
          'mediavore-v1.5.1.apk\n'
          '```';

      for (final body in ['', checksumOnly]) {
        await tester.pumpWidget(
          buildSubject(provider, release: releaseWith(body)),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('No release notes provided.'),
          findsOneWidget,
          reason: 'body: $body',
        );
        expect(find.byKey(AppUpdateDialog.changelogKey), findsNothing);
      }
    });

    testWidgets('should render the changelog in the dark theme', (
      tester,
    ) async {
      final provider = AppUpdateProvider(mockService, isAndroid: true);
      await provider.checkForUpdate();

      await tester.pumpWidget(
        buildSubject(
          provider,
          release: releaseWith(v151Body()),
          theme: AppPalette.defaultDark.toThemeData(),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Bug fixes'), findsOneWidget);
    });
  });
}

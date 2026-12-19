import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/features/settings/presentation/pages/google_books_key_page.dart';

import '../../../../helpers/mocks.dart';
import '../../../../helpers/pump_app.dart';

void main() {
  late FakeGoogleBooksKeyStore keyStore;
  final opened = <Uri?>[];

  setUp(() {
    keyStore = FakeGoogleBooksKeyStore('stored-key');
    opened.clear();
  });

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      testApp(
        GoogleBooksKeyPage(
          keyStore: keyStore,
          openUrl: (uri) async {
            opened.add(uri);
            return false;
          },
        ),
      ),
    );
  }

  /// Drags the page's [ListView] until [finder] is built and visible; the
  /// step-by-step instructions push the key field and buttons below the fold.
  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.dragUntilVisible(
      finder,
      find.byType(ListView),
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
  }

  group('GoogleBooksKeyPage', () {
    testWidgets('should show the stored key masked and allow editing', (
      tester,
    ) async {
      await pumpPage(tester);
      await scrollTo(tester, find.byKey(const Key('google_books_key_field')));

      final field = tester.widget<TextField>(
        find.byKey(const Key('google_books_key_field')),
      );
      expect(field.controller!.text, 'stored-key');
      expect(field.obscureText, isTrue);
      await scrollTo(tester, find.byKey(const Key('google_books_key_remove')));
      expect(find.text('Remove key'), findsOneWidget);
    });

    testWidgets('should save the trimmed key and pop true', (tester) async {
      final results = <bool?>[];
      await tester.pumpWidget(
        testApp(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async => results.add(
                await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => GoogleBooksKeyPage(
                      keyStore: keyStore,
                      openUrl: (uri) async => false,
                    ),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await scrollTo(tester, find.byKey(const Key('google_books_key_field')));
      await tester.enterText(
        find.byKey(const Key('google_books_key_field')),
        '  new-key  ',
      );
      await tester.pump();
      await scrollTo(tester, find.byKey(const Key('google_books_key_save')));
      await tester.tap(find.byKey(const Key('google_books_key_save')));
      await tester.pumpAndSettle();

      expect(keyStore.value, 'new-key');
      expect(results, [true]);
    });

    testWidgets('should not save an empty key', (tester) async {
      await pumpPage(tester);
      await keyStore.save('');
      await scrollTo(tester, find.byKey(const Key('google_books_key_field')));

      await tester.enterText(
        find.byKey(const Key('google_books_key_field')),
        '   ',
      );
      await tester.pump();
      await scrollTo(tester, find.byKey(const Key('google_books_key_save')));

      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('google_books_key_save')),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets('should toggle the key visibility', (tester) async {
      await pumpPage(tester);
      await scrollTo(tester, find.byKey(const Key('google_books_key_field')));

      var field = tester.widget<TextField>(
        find.byKey(const Key('google_books_key_field')),
      );
      expect(field.obscureText, isTrue);

      await tester.tap(find.byKey(const Key('google_books_key_visibility')));
      await tester.pump();
      field = tester.widget<TextField>(
        find.byKey(const Key('google_books_key_field')),
      );
      expect(field.obscureText, isFalse);
    });

    testWidgets('should remove the stored key and pop true', (tester) async {
      final results = <bool?>[];
      await tester.pumpWidget(
        testApp(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async => results.add(
                await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => GoogleBooksKeyPage(
                      keyStore: keyStore,
                      openUrl: (uri) async => false,
                    ),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await scrollTo(tester, find.byKey(const Key('google_books_key_remove')));
      await tester.tap(find.byKey(const Key('google_books_key_remove')));
      await tester.pumpAndSettle();

      expect(keyStore.hasValue, isFalse);
      expect(results, [true]);
    });

    testWidgets('should show the step-by-step instructions', (tester) async {
      await pumpPage(tester);

      expect(find.text('How to get a key'), findsOneWidget);
      expect(find.text('Required first'), findsOneWidget);
      await scrollTo(
        tester,
        find.text(
          'Open the Google Cloud console and create a project (or pick an '
          'existing one).',
        ),
      );
      expect(
        find.text(
          'Open the Google Cloud console and create a project (or pick an '
          'existing one).',
        ),
        findsOneWidget,
      );
      await scrollTo(
        tester,
        find.text(
          'In APIs & Services > Library, search for “Books API” and click '
          'Enable. Do this first: otherwise Books API is missing from the key '
          'restrictions and lookups fail.',
        ),
      );
      expect(
        find.text(
          'In APIs & Services > Library, search for “Books API” and click '
          'Enable. Do this first: otherwise Books API is missing from the key '
          'restrictions and lookups fail.',
        ),
        findsOneWidget,
      );
      await scrollTo(
        tester,
        find.text(
          'In APIs & Services > Credentials, click Create credentials > API '
          'key.',
        ),
      );
      expect(
        find.text(
          'In APIs & Services > Credentials, click Create credentials > API '
          'key.',
        ),
        findsOneWidget,
      );
      await scrollTo(
        tester,
        find.text(
          'Edit the key: under API restrictions, choose Restrict key, tick '
          'Books API, then Save.',
        ),
      );
      expect(
        find.text(
          'Edit the key: under API restrictions, choose Restrict key, tick '
          'Books API, then Save.',
        ),
        findsOneWidget,
      );
      await scrollTo(tester, find.text('Copy the key and paste it below.'));
      expect(find.text('Copy the key and paste it below.'), findsOneWidget);
      await scrollTo(
        tester,
        find.text(
          'The key is free: Google grants a daily quota and Books API needs '
          'no billing account. It stays stored on this device.',
        ),
      );
      expect(
        find.text(
          'The key is free: Google grants a daily quota and Books API needs '
          'no billing account. It stays stored on this device.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('should open the enable-Books-API page and copy the link when '
        'it fails', (tester) async {
      final clipboard = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          clipboard.add(call);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await pumpPage(tester);

      await tester.tap(
        find.byKey(const Key('google_books_key_open_enable_api')),
      );
      await tester.pumpAndSettle();

      expect(opened, [googleBooksEnableApiUri]);
      final url = googleBooksEnableApiUri.toString();
      expect(
        clipboard
            .map((call) => call.arguments)
            .whereType<Map<Object?, Object?>>()
            .any((args) => args['text'] == url),
        isTrue,
      );
      expect(
        find.text("Couldn't open the browser. Link copied: $url"),
        findsOneWidget,
      );
    });

    testWidgets('should open the credentials page and copy the link when it '
        'fails', (tester) async {
      await pumpPage(tester);

      await tester.tap(
        find.byKey(const Key('google_books_key_open_credentials')),
      );
      await tester.pumpAndSettle();

      expect(opened, [googleCloudCredentialsUri]);
    });
  });
}

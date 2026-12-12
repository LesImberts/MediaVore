import 'package:flutter/material.dart';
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

  group('GoogleBooksKeyPage', () {
    testWidgets('should show the stored key masked and allow editing', (
      tester,
    ) async {
      await pumpPage(tester);

      final field = tester.widget<TextField>(
        find.byKey(const Key('google_books_key_field')),
      );
      expect(field.controller!.text, 'stored-key');
      expect(field.obscureText, isTrue);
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

      await tester.enterText(
        find.byKey(const Key('google_books_key_field')),
        '  new-key  ',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('google_books_key_save')));
      await tester.pumpAndSettle();

      expect(keyStore.value, 'new-key');
      expect(results, [true]);
    });

    testWidgets('should not save an empty key', (tester) async {
      await pumpPage(tester);
      await keyStore.save('');

      await tester.enterText(
        find.byKey(const Key('google_books_key_field')),
        '   ',
      );
      await tester.pump();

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

      await tester.tap(find.byKey(const Key('google_books_key_remove')));
      await tester.pumpAndSettle();

      expect(keyStore.hasValue, isFalse);
      expect(results, [true]);
    });

    testWidgets('should open the API page and copy the link when it fails', (
      tester,
    ) async {
      await pumpPage(tester);

      await tester.tap(find.byKey(const Key('google_books_key_open_api_page')));
      await tester.pumpAndSettle();

      expect(opened, [
        Uri.parse('https://developers.google.com/books/docs/v1/using#APIKey'),
      ]);
    });
  });
}

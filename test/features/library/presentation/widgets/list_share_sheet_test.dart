import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/features/library/presentation/widgets/list_share_sheet.dart';

void main() {
  Future<void> pumpSheet(WidgetTester tester, {int manualCount = 0}) async {
    final qrKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppPalette.ink.toThemeData(),
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showListShareSheet(
                  context,
                  listName: 'Weekend',
                  shareLink: 'mediavore://share?v=3&name=Weekend&d=',
                  qrKey: qrKey,
                  onShareQrImage: () {},
                  onShareWebLink: () {},
                  manualCount: manualCount,
                ),
                child: const Text('Share'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
  }

  group('ListShareSheet', () {
    testWidgets('warns about manual media when manualCount is greater than 0', (
      tester,
    ) async {
      await pumpSheet(tester, manualCount: 2);

      expect(
        find.byKey(const Key('list_share_manual_not_shared')),
        findsOneWidget,
      );
      expect(
        find.text('2 manually added titles are not shared'),
        findsOneWidget,
      );
    });

    testWidgets('hides the warning when manualCount is 0', (tester) async {
      await pumpSheet(tester);

      expect(
        find.byKey(const Key('list_share_manual_not_shared')),
        findsNothing,
      );
    });
  });
}

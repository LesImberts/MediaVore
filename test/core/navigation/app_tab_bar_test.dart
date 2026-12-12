import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/navigation/app_tab.dart';
import 'package:mediavore/core/navigation/app_tab_bar.dart';
import 'package:mediavore/core/theme/app_palette.dart';

void main() {
  Future<void> pumpAppTabBar(WidgetTester tester, AppPalette palette) {
    return tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        theme: palette.toThemeData(),
        home: Scaffold(
          body: AppTabBar(
            tabs: AppTab.visibleTabs,
            selected: AppTab.home,
            onSelected: (_) {},
          ),
        ),
      ),
    );
  }

  Icon selectedHomeIcon(WidgetTester tester) {
    final home = find.byKey(const ValueKey(AppTab.home));
    return tester.widget<Icon>(
      find.descendant(of: home, matching: find.byType(Icon)),
    );
  }

  group('AppTabBar selected color', () {
    testWidgets('should tint the selected icon with the midnight accent', (
      tester,
    ) async {
      await pumpAppTabBar(tester, AppPalette.midnight);

      final color = selectedHomeIcon(tester).color;
      expect(color, AppPalette.midnight.primary);
      // The legacy accent, not the ink.
      expect(color, isNot(AppPalette.midnight.text));
    });

    testWidgets('should tint the selected icon with the ink for ink', (
      tester,
    ) async {
      await pumpAppTabBar(tester, AppPalette.ink);

      expect(selectedHomeIcon(tester).color, AppPalette.ink.text);
    });
  });
}

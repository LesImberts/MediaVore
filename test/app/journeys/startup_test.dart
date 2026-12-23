// Journey #610: Home renders before any background work.
//
// Regressions covered: tabs build lazily and the cache warm-up is deferred,
// so staying on Home makes no TMDB request ("trending" included), and the
// Discover trends are only fetched on the first visit to that tab.
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/navigation/app_tab.dart';
import 'package:mediavore/features/home/presentation/pages/home_page.dart';

import '../harness.dart';

void main() => registerStartupJourney();

/// Registers the #610 startup journey.
void registerStartupJourney() {
  group('startup journey', () {
    testApp('should keep Home TMDB-free, then load Discover on its visit', (
      tester,
      app,
    ) async {
      final tmdb = app.tmdb;
      expect(find.byType(HomePage), findsOneWidget);

      // #610: unvisited tabs and the deferred warm-up do not touch TMDB
      // while Home is on screen (the seed has no saved title to warm up).
      expect(tmdb.requestCount, 0, reason: 'no TMDB request at Home startup');
      expect(tmdb.countFor('trending'), 0, reason: 'no trends on Home');
      expect(tmdb.unhandled, isEmpty);
      expect(tester.takeException(), isNull);

      // The first Discover visit loads the trends of the week.
      await goToTab(tester, AppTab.discover);
      expect(tmdb.countFor('trending'), greaterThan(0));
      expect(tmdb.unhandled, isEmpty);
      expect(tester.takeException(), isNull);
    });
  });
}

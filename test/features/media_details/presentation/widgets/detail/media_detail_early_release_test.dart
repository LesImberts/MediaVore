import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/features/media_details/presentation/widgets/detail/media_detail_early_release.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import '../../../../../helpers/pump_app.dart';

class MockSearchProvider extends Mock implements SearchProvider {}

void main() {
  const tTvItem = MediaItem(
    id: 1,
    title: 'Breaking Bad',
    overview: 'High school teacher turns cook',
    releaseDate: '2008-01-20',
    mediaType: MediaType.tv,
  );

  const tMovieItem = MediaItem(
    id: 2,
    title: 'Dune',
    overview: 'Sand and spice',
    releaseDate: '2021-10-22',
  );

  late MockSearchProvider provider;

  setUp(() {
    provider = MockSearchProvider();
    when(() => provider.getSeriesEarlyReleaseDays(any())).thenReturn(0);
    when(
      () => provider.setSeriesEarlyReleaseDays(any(), any()),
    ).thenAnswer((_) async {});
  });

  Future<void> pumpEntry(WidgetTester tester, MediaItem item) async {
    await tester.pumpWidget(
      testApp(
        ChangeNotifierProvider<SearchProvider>.value(
          value: provider,
          child: MediaDetailEarlyRelease(item: item),
        ),
      ),
    );
  }

  Future<void> openDialog(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('detail_early_release')));
    await tester.pumpAndSettle();
  }

  group('MediaDetailEarlyRelease', () {
    testWidgets('should be hidden for a movie', (tester) async {
      await pumpEntry(tester, tMovieItem);

      expect(find.byKey(const ValueKey('detail_early_release')), findsNothing);
    });

    testWidgets('should show Off when the series has no lead stored', (
      tester,
    ) async {
      when(() => provider.getSeriesEarlyReleaseDays(1)).thenReturn(0);

      await pumpEntry(tester, tTvItem);

      expect(find.text('Episodes available early'), findsOneWidget);
      expect(find.text('Off'), findsOneWidget);
    });

    testWidgets('should show the lead and save an increased value', (
      tester,
    ) async {
      when(() => provider.getSeriesEarlyReleaseDays(1)).thenReturn(7);

      await pumpEntry(tester, tTvItem);
      expect(find.text('7 days early'), findsOneWidget);

      await openDialog(tester);
      expect(find.text('7'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('early_release_plus')));
      await tester.pumpAndSettle();
      expect(find.text('8'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      verify(() => provider.setSeriesEarlyReleaseDays(1, 8)).called(1);
    });

    testWidgets('should save 0 when the lead is switched off', (tester) async {
      when(() => provider.getSeriesEarlyReleaseDays(1)).thenReturn(7);

      await pumpEntry(tester, tTvItem);

      await openDialog(tester);
      // The stepper is only shown while the switch is on.
      expect(find.byKey(const ValueKey('early_release_plus')), findsOneWidget);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('early_release_plus')), findsNothing);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      verify(() => provider.setSeriesEarlyReleaseDays(1, 0)).called(1);
    });

    testWidgets('should enable with the default lead of 7', (tester) async {
      when(() => provider.getSeriesEarlyReleaseDays(1)).thenReturn(0);

      await pumpEntry(tester, tTvItem);

      await openDialog(tester);
      expect(find.byType(Switch), findsOneWidget);
      expect(find.byKey(const ValueKey('early_release_plus')), findsNothing);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.text('7'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      verify(() => provider.setSeriesEarlyReleaseDays(1, 7)).called(1);
    });

    testWidgets('should not save when the dialog is cancelled', (tester) async {
      when(() => provider.getSeriesEarlyReleaseDays(1)).thenReturn(0);

      await pumpEntry(tester, tTvItem);

      await openDialog(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      verifyNever(() => provider.setSeriesEarlyReleaseDays(any(), any()));
    });
  });
}

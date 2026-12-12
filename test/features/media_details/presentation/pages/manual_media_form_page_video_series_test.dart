import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/manual_media.dart';
import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/core/widgets/app_message.dart';
import 'package:mediavore/features/media_details/data/datasources/video_link_resolver.dart';
import 'package:mediavore/features/media_details/presentation/pages/manual_media_form_page.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import '../../../../helpers/mocks.dart';
import '../../../../helpers/pump_app.dart';

void main() {
  late MockMediaRepository mockRepo;
  late SearchProvider searchProvider;
  late MockVideoLinkResolver mockResolver;

  const videoDraft = VideoLinkDraft(
    title: 'First Video',
    author: 'My Channel',
    thumbnailUrl: 'https://example.com/t2.jpg',
    description: '',
    durationMinutes: 8,
    releaseDate: '2024-05-02',
    sourceUrl: 'https://example.com/video/1',
    sourceProvider: VideoLinkProvider.web,
  );
  const lastDraft = VideoLinkDraft(
    title: 'Last Video',
    author: 'My Channel',
    thumbnailUrl: 'https://example.com/t3.jpg',
    description: '',
    durationMinutes: 6,
    releaseDate: '2024-05-01',
    sourceUrl: 'https://example.com/video/3',
    sourceProvider: VideoLinkProvider.web,
  );

  setUpAll(() {
    registerFallbackValue(ManualMediaKind.videoSeries);
    registerFallbackValue(
      ManualMedia(
        localId: -1,
        kind: ManualMediaKind.videoSeries,
        title: 'Fallback',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
    );
  });

  setUp(() {
    mockRepo = MockMediaRepository();
    when(
      () => mockRepo.getAllListNames(),
    ).thenAnswer((_) async => ['watchlist']);
    when(() => mockRepo.getListEntries(any())).thenAnswer((_) async => []);
    when(() => mockRepo.getCacheSize()).thenAnswer((_) async => 0);
    when(() => mockRepo.getSeenDbSize()).thenAnswer((_) async => 0);
    when(() => mockRepo.getSeenItems()).thenAnswer((_) async => []);
    when(() => mockRepo.getWatchlistEntries()).thenAnswer((_) async => []);
    when(() => mockRepo.getLikedEntries()).thenAnswer((_) async => []);
    when(() => mockRepo.getNotifiedItems()).thenAnswer((_) async => []);
    when(() => mockRepo.getListPreviews(any())).thenAnswer((_) async => []);
    when(
      () => mockRepo.getListPreviews(any(), limit: any(named: 'limit')),
    ).thenAnswer((_) async => []);
    when(() => mockRepo.getAllManualMedia()).thenAnswer((_) async => []);
    searchProvider = SearchProvider(mockRepo);
    mockResolver = MockVideoLinkResolver();
  });

  Widget buildPage({ManualMedia? initialMedia}) {
    return ChangeNotifierProvider<SearchProvider>.value(
      value: searchProvider,
      child: testApp(
        ManualMediaFormPage(
          initialMedia: initialMedia,
          linkResolver: mockResolver,
        ),
        scaffold: false,
        builder: (context, child) => AppMessageHost(child: child!),
      ),
    );
  }

  /// Selects the videoSeries kind and gives [links] one per line.
  Future<void> selectVideoSeriesKind(WidgetTester tester) async {
    await tester.ensureVisible(
      find.byKey(const Key('manual_media_kind_videoSeries')),
    );
    await tester.tap(find.byKey(const Key('manual_media_kind_videoSeries')));
    await tester.pump();
  }

  Future<void> pasteLinks(WidgetTester tester, String rawLinks) async {
    await tester.enterText(
      find.byKey(ManualMediaFormPage.episodeLinksFieldKey),
      rawLinks,
    );
    await tester.ensureVisible(
      find.byKey(ManualMediaFormPage.episodeLinksAddButtonKey),
    );
    await tester.tap(find.byKey(ManualMediaFormPage.episodeLinksAddButtonKey));
    await tester.pumpAndSettle();
  }

  void stubCreate() {
    final created = ManualMedia(
      localId: -1,
      kind: ManualMediaKind.videoSeries,
      title: 'Playlist',
      episodes: const [
        ManualEpisode(
          episodeNumber: 1,
          sourceUrl: 'https://example.com/video/1',
        ),
      ],
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    when(
      () => mockRepo.createManualMedia(
        kind: any(named: 'kind'),
        title: any(named: 'title'),
        originalTitle: any(named: 'originalTitle'),
        overview: any(named: 'overview'),
        releaseDate: any(named: 'releaseDate'),
        runtime: any(named: 'runtime'),
        seasons: any(named: 'seasons'),
        posterPath: any(named: 'posterPath'),
        genres: any(named: 'genres'),
        originCountries: any(named: 'originCountries'),
        sourceUrl: any(named: 'sourceUrl'),
        sourceProvider: any(named: 'sourceProvider'),
        episodes: any(named: 'episodes'),
      ),
    ).thenAnswer((_) async => created);
  }

  group('ManualMediaFormPage video series from links', () {
    testWidgets('should build episodes from pasted links and save season 1', (
      tester,
    ) async {
      stubCreate();
      when(
        () => mockResolver.resolve('https://example.com/video/1'),
      ).thenAnswer((_) async => videoDraft);
      when(
        () => mockResolver.resolve('https://example.com/video/2'),
      ).thenThrow(const VideoLinkException(VideoLinkFailure.notFound, 'gone'));
      when(
        () => mockResolver.resolve('https://example.com/video/3'),
      ).thenAnswer((_) async => lastDraft);

      await tester.pumpWidget(buildPage());
      await selectVideoSeriesKind(tester);

      await pasteLinks(
        tester,
        'https://example.com/video/1\n'
        'https://example.com/video/2\n'
        'https://example.com/video/3',
      );

      // One row per link, in pasted order; the failing link stays link-only.
      expect(find.text('E1 · First Video · 8 min'), findsOneWidget);
      expect(find.text('E2 · https://example.com/video/2'), findsOneWidget);
      expect(find.text('E3 · Last Video · 6 min'), findsOneWidget);
      expect(
        find.text('3 episodes added, 1 without information'),
        findsOneWidget,
      );

      // The season editor is replaced by a read-only line.
      expect(find.text('1 season · 3 episodes'), findsOneWidget);
      expect(find.byKey(ManualMediaFormPage.addSeasonButtonKey), findsNothing);

      await tester.ensureVisible(find.byKey(ManualMediaFormPage.saveButtonKey));
      await tester.tap(find.byKey(ManualMediaFormPage.saveButtonKey));
      await tester.pumpAndSettle();

      // Prefilled series fields reach the repository: title from the first
      // author, earliest release date, first thumbnail as poster, one season.
      final captures = verify(
        () => mockRepo.createManualMedia(
          kind: any(named: 'kind'),
          title: captureAny(named: 'title'),
          originalTitle: any(named: 'originalTitle'),
          overview: any(named: 'overview'),
          releaseDate: captureAny(named: 'releaseDate'),
          runtime: any(named: 'runtime'),
          seasons: captureAny(named: 'seasons'),
          posterPath: captureAny(named: 'posterPath'),
          genres: any(named: 'genres'),
          originCountries: any(named: 'originCountries'),
          sourceUrl: any(named: 'sourceUrl'),
          sourceProvider: any(named: 'sourceProvider'),
          episodes: captureAny(named: 'episodes'),
        ),
      ).captured;
      expect(captures, hasLength(5));
      expect(captures[0], 'My Channel');
      expect(captures[1], '2024-05-01');
      expect(captures[2], [3]);
      expect(captures[3], 'https://example.com/t2.jpg');
      final episodes = captures[4] as List<ManualEpisode>;
      expect(episodes, hasLength(3));
      expect(episodes[0].episodeNumber, 1);
      expect(episodes[0].title, 'First Video');
      expect(episodes[1].sourceUrl, 'https://example.com/video/2');
      expect(episodes[1].title, isNull);
      expect(episodes[2].episodeNumber, 3);
      expect(episodes[2].releaseDate, '2024-05-01');
    });

    testWidgets('should renumber episodes after removing one', (tester) async {
      const drafts = [
        VideoLinkDraft(
          title: 'First',
          author: 'Channel',
          description: '',
          durationMinutes: 8,
          sourceUrl: 'https://example.com/video/1',
          sourceProvider: VideoLinkProvider.web,
        ),
        VideoLinkDraft(
          title: 'Second',
          author: 'Channel',
          description: '',
          durationMinutes: 8,
          sourceUrl: 'https://example.com/video/2',
          sourceProvider: VideoLinkProvider.web,
        ),
        VideoLinkDraft(
          title: 'Third',
          author: 'Channel',
          description: '',
          durationMinutes: 8,
          sourceUrl: 'https://example.com/video/3',
          sourceProvider: VideoLinkProvider.web,
        ),
      ];
      for (var i = 0; i < drafts.length; i++) {
        final url = 'https://example.com/video/${i + 1}';
        when(
          () => mockResolver.resolve(url),
        ).thenAnswer((_) async => drafts[i]);
      }

      await tester.pumpWidget(buildPage());
      await selectVideoSeriesKind(tester);
      await pasteLinks(
        tester,
        'https://example.com/video/1\n'
        'https://example.com/video/2\n'
        'https://example.com/video/3',
      );

      expect(find.text('E3 · Third · 8 min'), findsOneWidget);
      await tester.tap(find.byTooltip('Remove episode').at(1));
      await tester.pump();

      // The removed row is gone and the following ones are renumbered.
      expect(find.text('E2 · Second · 8 min'), findsNothing);
      expect(find.text('E2 · Third · 8 min'), findsOneWidget);
      expect(find.text('E3 · Third · 8 min'), findsNothing);
      expect(find.text('1 season · 2 episodes'), findsOneWidget);
    });

    testWidgets(
      'should restore the season editor after removing all episodes',
      (tester) async {
        when(
          () => mockResolver.resolve(any()),
        ).thenAnswer((_) async => videoDraft);

        await tester.pumpWidget(buildPage());
        await selectVideoSeriesKind(tester);
        await pasteLinks(
          tester,
          'https://example.com/video/1\n'
          'https://example.com/video/2',
        );

        expect(find.text('1 season · 2 episodes'), findsOneWidget);
        await tester.tap(find.text('Remove all episodes'));
        await tester.pump();

        expect(find.text('1 season · 2 episodes'), findsNothing);
        expect(find.text('E1 · First Video · 8 min'), findsNothing);
        expect(
          find.byKey(ManualMediaFormPage.addSeasonButtonKey),
          findsOneWidget,
        );
      },
    );

    testWidgets('should skip duplicate links when appending while editing', (
      tester,
    ) async {
      final existing = ManualMedia(
        localId: -2,
        kind: ManualMediaKind.videoSeries,
        title: 'Playlist',
        sourceUrl: 'https://example.com/playlist',
        episodes: const [
          ManualEpisode(
            episodeNumber: 1,
            title: 'First',
            sourceUrl: 'https://example.com/video/1',
          ),
          ManualEpisode(
            episodeNumber: 2,
            title: 'Second',
            sourceUrl: 'https://example.com/video/2',
          ),
        ],
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
      when(
        () => mockRepo.updateManualMedia(any()),
      ).thenAnswer((inv) async => inv.positionalArguments.first as ManualMedia);
      when(
        () => mockResolver.resolve('https://example.com/video/3'),
      ).thenAnswer((_) async => lastDraft);

      await tester.pumpWidget(buildPage(initialMedia: existing));

      await pasteLinks(
        tester,
        'https://example.com/video/2\n'
        'https://example.com/video/3',
      );

      // The duplicate is never resolved, the new link is appended.
      verifyNever(() => mockResolver.resolve('https://example.com/video/2'));
      verify(
        () => mockResolver.resolve('https://example.com/video/3'),
      ).called(1);
      expect(find.text('E1 · First'), findsOneWidget);
      expect(find.text('E2 · Second'), findsOneWidget);
      expect(find.text('E3 · Last Video · 6 min'), findsOneWidget);
      expect(find.text('1 episode added'), findsOneWidget);

      await tester.ensureVisible(find.byKey(ManualMediaFormPage.saveButtonKey));
      await tester.tap(find.byKey(ManualMediaFormPage.saveButtonKey));
      await tester.pumpAndSettle();

      final captured =
          verify(() => mockRepo.updateManualMedia(captureAny())).captured.single
              as ManualMedia;
      expect(captured.kind, ManualMediaKind.videoSeries);
      expect(captured.seasons, [3]);
      expect(captured.episodes, hasLength(3));
      expect(captured.episodes!.last.title, 'Last Video');
    });

    testWidgets('should keep the first 200 links of an oversized paste', (
      tester,
    ) async {
      when(
        () => mockResolver.resolve(any()),
      ).thenAnswer((_) async => videoDraft);

      await tester.pumpWidget(buildPage());
      await selectVideoSeriesKind(tester);

      final links = [
        for (var i = 0; i < 250; i++) 'https://example.com/video/$i',
      ].join('\n');
      await tester.enterText(
        find.byKey(ManualMediaFormPage.episodeLinksFieldKey),
        links,
      );
      await tester.ensureVisible(
        find.byKey(ManualMediaFormPage.episodeLinksAddButtonKey),
      );
      await tester.tap(
        find.byKey(ManualMediaFormPage.episodeLinksAddButtonKey),
      );
      await tester.pumpAndSettle();

      // Only the first 200 links are resolved (the resolver caps the paste);
      // the extras are ignored.
      expect(find.text('200 episodes added'), findsOneWidget);
      verify(() => mockResolver.resolve(any())).called(200);
    });
  });
}

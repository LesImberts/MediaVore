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
    title: 'Rick Astley - Never Gonna Give You Up',
    author: 'Rick Astley',
    thumbnailUrl: 'https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg',
    description: 'The official music video.',
    durationMinutes: 3,
    releaseDate: '2009-10-25',
    sourceUrl: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
    sourceProvider: VideoLinkProvider.youtube,
  );

  setUpAll(() {
    registerFallbackValue(ManualMediaKind.video);
    registerFallbackValue(
      ManualMedia(
        localId: -1,
        kind: ManualMediaKind.video,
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

  Future<void> selectVideoKind(WidgetTester tester) async {
    await tester.ensureVisible(
      find.byKey(const Key('manual_media_kind_video')),
    );
    await tester.tap(find.byKey(const Key('manual_media_kind_video')));
    await tester.pump();
  }

  group('ManualMediaFormPage fill zone', () {
    testWidgets('should show the fill zone for video, hide it for movie', (
      tester,
    ) async {
      await tester.pumpWidget(buildPage());

      // Default kind is movie: no zone.
      expect(find.byKey(ManualMediaFormPage.fillFromZoneKey), findsNothing);

      await selectVideoKind(tester);

      expect(find.byKey(ManualMediaFormPage.fillFromZoneKey), findsOneWidget);
      expect(find.byKey(ManualMediaFormPage.fillUrlFieldKey), findsOneWidget);
      expect(find.byKey(ManualMediaFormPage.fillButtonKey), findsOneWidget);
    });

    testWidgets('should prefill title, runtime, poster, description and '
        'release date from a resolved link', (tester) async {
      when(
        () => mockResolver.resolve('https://youtu.be/dQw4w9WgXcQ'),
      ).thenAnswer((_) async => videoDraft);

      await tester.pumpWidget(buildPage());
      await selectVideoKind(tester);

      await tester.enterText(
        find.byKey(ManualMediaFormPage.fillUrlFieldKey),
        'https://youtu.be/dQw4w9WgXcQ',
      );
      await tester.ensureVisible(find.byKey(ManualMediaFormPage.fillButtonKey));
      await tester.tap(find.byKey(ManualMediaFormPage.fillButtonKey));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<TextFormField>(
              find.byKey(ManualMediaFormPage.titleFieldKey),
            )
            .controller
            ?.text,
        videoDraft.title,
      );
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(ManualMediaFormPage.runtimeFieldKey),
            )
            .controller
            ?.text,
        '3',
      );
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(ManualMediaFormPage.sourceUrlFieldKey),
            )
            .controller
            ?.text,
        videoDraft.sourceUrl,
      );
      expect(find.text('Fields filled from the link'), findsOneWidget);

      // Saving persists the provider behind the draft.
      final created = ManualMedia(
        localId: -1,
        kind: ManualMediaKind.video,
        title: videoDraft.title!,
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

      await tester.ensureVisible(find.byKey(ManualMediaFormPage.saveButtonKey));
      await tester.tap(find.byKey(ManualMediaFormPage.saveButtonKey));
      await tester.pumpAndSettle();

      final create = verify(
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
          sourceProvider: captureAny(named: 'sourceProvider'),
          episodes: any(named: 'episodes'),
        ),
      ).captured;
      expect(create.single, 'youtube');
    });

    testWidgets(
      'should overwrite only empty fields and always the source URL',
      (tester) async {
        when(
          () => mockResolver.resolve('https://youtu.be/dQw4w9WgXcQ'),
        ).thenAnswer((_) async => videoDraft);

        await tester.pumpWidget(buildPage());
        await selectVideoKind(tester);

        // A title the user typed already must be preserved.
        await tester.enterText(
          find.byKey(ManualMediaFormPage.titleFieldKey),
          'My own title',
        );
        await tester.enterText(
          find.byKey(ManualMediaFormPage.fillUrlFieldKey),
          'https://youtu.be/dQw4w9WgXcQ',
        );
        await tester.ensureVisible(
          find.byKey(ManualMediaFormPage.fillButtonKey),
        );
        await tester.tap(find.byKey(ManualMediaFormPage.fillButtonKey));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<TextFormField>(
                find.byKey(ManualMediaFormPage.titleFieldKey),
              )
              .controller
              ?.text,
          'My own title',
        );
        // Runtime was empty: filled from the draft.
        expect(
          tester
              .widget<TextFormField>(
                find.byKey(ManualMediaFormPage.runtimeFieldKey),
              )
              .controller
              ?.text,
          '3',
        );
        // The source URL always reflects the normalized link.
        expect(
          tester
              .widget<TextFormField>(
                find.byKey(ManualMediaFormPage.sourceUrlFieldKey),
              )
              .controller
              ?.text,
          videoDraft.sourceUrl,
        );
      },
    );

    testWidgets('should keep the form usable when resolution fails', (
      tester,
    ) async {
      when(
        () => mockResolver.resolve('https://youtu.be/missing'),
      ).thenThrow(const VideoLinkException(VideoLinkFailure.notFound, 'gone'));

      await tester.pumpWidget(buildPage());
      await selectVideoKind(tester);

      await tester.enterText(
        find.byKey(ManualMediaFormPage.fillUrlFieldKey),
        'https://youtu.be/missing',
      );
      await tester.tap(find.byKey(ManualMediaFormPage.fillButtonKey));
      await tester.pumpAndSettle();

      expect(find.text('No video found at this link.'), findsOneWidget);
      // The form is still editable and the button can be pressed again.
      expect(find.byKey(ManualMediaFormPage.titleFieldKey), findsOneWidget);
      final fill = tester.widget<FilledButton>(
        find.byKey(ManualMediaFormPage.fillButtonKey),
      );
      expect(fill.onPressed, isNotNull);
      await tester.enterText(
        find.byKey(ManualMediaFormPage.titleFieldKey),
        'Still usable',
      );
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(ManualMediaFormPage.titleFieldKey),
            )
            .controller
            ?.text,
        'Still usable',
      );
    });

    testWidgets('should ask when the link is already added, and fill on '
        '"Fill anyway"', (tester) async {
      when(
        () => mockResolver.resolve('https://youtu.be/dQw4w9WgXcQ'),
      ).thenAnswer((_) async => videoDraft);
      when(() => mockRepo.getAllManualMedia()).thenAnswer(
        (_) async => [
          ManualMedia(
            localId: -4,
            kind: ManualMediaKind.video,
            title: 'Rick Astley - Never Gonna Give You Up',
            sourceUrl: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
            createdAt: DateTime.utc(2025),
            updatedAt: DateTime.utc(2025),
          ),
        ],
      );

      await tester.pumpWidget(buildPage());
      await selectVideoKind(tester);

      await tester.enterText(
        find.byKey(ManualMediaFormPage.fillUrlFieldKey),
        'https://youtu.be/dQw4w9WgXcQ',
      );
      await tester.ensureVisible(find.byKey(ManualMediaFormPage.fillButtonKey));
      await tester.tap(find.byKey(ManualMediaFormPage.fillButtonKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Already added'), findsOneWidget);
      expect(find.text('Fill anyway'), findsOneWidget);

      await tester.tap(find.text('Fill anyway'));
      await tester.pumpAndSettle();

      expect(find.text('Already added'), findsNothing);
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(ManualMediaFormPage.titleFieldKey),
            )
            .controller
            ?.text,
        videoDraft.title,
      );
    });

    testWidgets('should not propose the item being edited as a duplicate', (
      tester,
    ) async {
      when(
        () => mockResolver.resolve('https://youtu.be/dQw4w9WgXcQ'),
      ).thenAnswer((_) async => videoDraft);
      final edited = ManualMedia(
        localId: -7,
        kind: ManualMediaKind.video,
        title: 'My own video',
        sourceUrl: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
        createdAt: DateTime.utc(2025),
        updatedAt: DateTime.utc(2025),
      );
      when(
        () => mockRepo.getAllManualMedia(),
      ).thenAnswer((_) async => [edited]);

      await tester.pumpWidget(buildPage(initialMedia: edited));

      await tester.enterText(
        find.byKey(ManualMediaFormPage.fillUrlFieldKey),
        'https://youtu.be/dQw4w9WgXcQ',
      );
      await tester.ensureVisible(find.byKey(ManualMediaFormPage.fillButtonKey));
      await tester.tap(find.byKey(ManualMediaFormPage.fillButtonKey));
      await tester.pumpAndSettle();

      // No "Already added" dialog: the only match is the item being edited.
      expect(find.text('Already added'), findsNothing);
      // The user-typed title is kept, empty fields are prefilled.
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(ManualMediaFormPage.titleFieldKey),
            )
            .controller
            ?.text,
        'My own video',
      );
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(ManualMediaFormPage.runtimeFieldKey),
            )
            .controller
            ?.text,
        '3',
      );
    });
  });
}

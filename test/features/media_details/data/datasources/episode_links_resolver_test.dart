import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/features/media_details/data/datasources/episode_links_resolver.dart';
import 'package:mediavore/features/media_details/data/datasources/video_link_resolver.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../helpers/mocks.dart';

void main() {
  late MockVideoLinkResolver resolver;

  setUp(() {
    resolver = MockVideoLinkResolver();
  });

  const draft = VideoLinkDraft(
    title: 'Episode One',
    author: 'Channel',
    thumbnailUrl: 'https://example.com/thumb.jpg',
    description: '',
    durationMinutes: 12,
    releaseDate: '2024-05-01',
    sourceUrl: 'https://www.youtube.com/watch?v=abc',
    sourceProvider: VideoLinkProvider.youtube,
  );

  Future<List<EpisodeLinkResult>> resolve(
    List<String> links, {
    List<String> existingUrls = const [],
    int concurrency = 4,
    void Function(int, int)? onProgress,
  }) => resolveEpisodeLinks(
    resolver,
    links,
    existingUrls: existingUrls,
    concurrency: concurrency,
    onProgress: onProgress,
  );

  group('resolveEpisodeLinks', () {
    test('should resolve one episode per link in pasted order', () async {
      when(() => resolver.resolve(any())).thenAnswer((_) async => draft);

      final results = await resolve([
        ' https://www.youtube.com/watch?v=abc ',
        '\nhttps://vimeo.com/42\n',
        '',
        '   ',
      ]);

      expect(results, hasLength(2));
      expect(results[0].sourceUrl, 'https://www.youtube.com/watch?v=abc');
      expect(results[1].sourceUrl, 'https://vimeo.com/42');
      // Metadata comes from the draft.
      expect(results[0].title, 'Episode One');
      expect(results[0].author, 'Channel');
      expect(results[0].thumbnailUrl, 'https://example.com/thumb.jpg');
      expect(results[0].runtime, 12);
      expect(results[0].releaseDate, '2024-05-01');
      expect(results[0].sourceProvider, VideoLinkProvider.youtube);
      expect(results[0].hasMetadata, isTrue);
      expect(results[1].hasMetadata, isTrue);
    });

    test(
      'should normalize overlapping link spellings to one episode',
      () async {
        when(() => resolver.resolve(any())).thenAnswer((_) async => draft);

        final results = await resolve([
          'https://www.youtube.com/watch?v=abc',
          'https://youtu.be/abc',
        ]);

        expect(results, hasLength(1));
        verify(
          () => resolver.resolve('https://www.youtube.com/watch?v=abc'),
        ).called(1);
      },
    );

    test('should skip links already present in existingUrls', () async {
      when(() => resolver.resolve(any())).thenAnswer((_) async => draft);

      final results = await resolve(
        ['https://www.youtube.com/watch?v=abc', 'https://vimeo.com/42'],
        existingUrls: ['https://www.youtube.com/watch?v=abc'],
      );

      expect(results, hasLength(1));
      expect(results.single.sourceUrl, 'https://vimeo.com/42');
    });

    test('should keep order while respecting concurrency', () async {
      var active = 0;
      var maxActive = 0;
      when(() => resolver.resolve(any())).thenAnswer((invocation) async {
        final url = invocation.positionalArguments.first as String;
        active++;
        if (active > maxActive) maxActive = active;
        await Future<void>.delayed(
          Duration(milliseconds: url.hashCode.abs() % 5),
        );
        active--;
        return draft;
      });

      final urls = [
        for (var i = 0; i < 10; i++) 'https://example.com/video/$i',
      ];
      final results = await resolve(urls, concurrency: 2);

      expect(maxActive, 2);
      expect(results.map((r) => r.sourceUrl).toList(), urls);
    });

    test('should report progress over the deduplicated total', () async {
      when(() => resolver.resolve(any())).thenAnswer((_) async => draft);

      final progress = <(int, int)>[];
      await resolve([
        'https://www.youtube.com/watch?v=abc',
        'https://youtu.be/abc',
        'https://vimeo.com/42',
      ], onProgress: (done, total) => progress.add((done, total)));

      expect(progress, [(1, 2), (2, 2)]);
    });

    test('should cap the number of resolved links at 200', () async {
      when(() => resolver.resolve(any())).thenAnswer((_) async => draft);

      final links = [
        for (var i = 0; i < 250; i++) 'https://example.com/video/$i',
      ];
      final results = await resolve(links);

      expect(results, hasLength(maxEpisodeLinksPerPaste));
      expect(results.last.sourceUrl, 'https://example.com/video/199');
      verify(() => resolver.resolve(any())).called(maxEpisodeLinksPerPaste);
    });

    test(
      'should keep a failing link as a link-only episode in order',
      () async {
        when(() => resolver.resolve(any())).thenAnswer((_) async => draft);
        when(() => resolver.resolve('https://example.com/fails')).thenThrow(
          const VideoLinkException(VideoLinkFailure.notFound, 'gone'),
        );

        final results = await resolve([
          'https://www.youtube.com/watch?v=abc',
          'https://example.com/fails',
          'https://vimeo.com/42',
        ]);

        expect(results, hasLength(3));
        expect(results[0].sourceUrl, 'https://www.youtube.com/watch?v=abc');
        expect(results[1].sourceUrl, 'https://example.com/fails');
        expect(results[1].hasMetadata, isFalse);
        expect(results[1].title, isNull);
        expect(results[2].sourceUrl, 'https://vimeo.com/42');
      },
    );

    test('should return nothing when every link is a duplicate', () async {
      when(() => resolver.resolve(any())).thenAnswer((_) async => draft);

      final results = await resolve(
        ['https://www.youtube.com/watch?v=abc'],
        existingUrls: ['https://www.youtube.com/watch?v=abc'],
      );

      expect(results, isEmpty);
      verifyNever(() => resolver.resolve(any()));
    });
  });
}

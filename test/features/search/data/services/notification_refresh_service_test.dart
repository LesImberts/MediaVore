import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_details.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/features/search/data/datasources/media_remote_data_source.dart';
import 'package:mediavore/features/search/data/services/media_details_service.dart';
import 'package:mediavore/features/search/data/services/next_episode_scanner.dart';
import 'package:mediavore/features/search/data/services/notification_refresh_service.dart';
import 'package:mediavore/features/search/data/services/quick_add_service.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../helpers/mocks.dart';

class MockMediaDetailsService extends Mock implements MediaDetailsService {}

class MockNextEpisodeScanner extends Mock implements NextEpisodeScanner {}

class MockQuickAddService extends Mock implements QuickAddService {}

void main() {
  late MockMediaRemoteDataSource remote;
  late MockMediaListLocalDataSource local;
  late MockMediaCache cache;
  late MockMediaDetailsService details;
  late MockNextEpisodeScanner scanner;
  late MockQuickAddService quickAdd;
  late NotificationRefreshService notifications;

  setUpAll(() {
    registerFallbackValue(MediaType.tv);
    registerFallbackValue(
      const MediaItem(id: 0, title: '', overview: '', releaseDate: ''),
    );
    registerFallbackValue(
      MediaDetails(
        item: const MediaItem(id: 0, title: '', overview: '', releaseDate: ''),
        cast: const [],
      ),
    );
  });

  setUp(() {
    remote = MockMediaRemoteDataSource();
    local = MockMediaListLocalDataSource();
    cache = MockMediaCache();
    details = MockMediaDetailsService();
    scanner = MockNextEpisodeScanner();
    quickAdd = MockQuickAddService();

    // refreshReturningSeries is only interested in notifications that exist;
    // an un-notified series returns from refreshNotificationDate right away.
    when(() => local.isNotified(any(), any())).thenAnswer((_) async => false);
    when(
      () => local.markNotifiedRefreshed(any(), any(), any()),
    ).thenAnswer((_) async {});
    when(() => cache.cacheItem(any())).thenAnswer((_) async {});
    when(() => cache.cacheDetails(any())).thenAnswer((_) async {});
    when(
      () => quickAdd.populateFromSeenHistory(tmdbId: any(named: 'tmdbId')),
    ).thenAnswer((_) async {});

    notifications = NotificationRefreshService(
      remoteDataSource: remote,
      localDataSource: local,
      cache: cache,
      details: details,
      scanner: scanner,
      quickAdd: quickAdd,
    );
  });

  group('refreshReturningSeries', () {
    test(
      'should fetch details through one bundle request and cache the Creator as director',
      () async {
        const show = MediaItem(
          id: 7,
          title: 'Show',
          overview: '',
          releaseDate: '2020-01-01',
          mediaType: MediaType.tv,
        );
        when(
          () => remote.getMediaDetailsBundle(7, type: MediaType.tv),
        ).thenAnswer(
          (_) async => const MediaDetailsBundle(
            item: show,
            credits: {
              'cast': <dynamic>[],
              'crew': <dynamic>[
                {'id': 1, 'name': 'Vince Gilligan', 'job': 'Creator'},
                {'id': 2, 'name': 'Mark Johnson', 'job': 'Executive Producer'},
              ],
            },
            similar: [],
            recommendations: [],
            watchProviders: {},
            videos: [],
          ),
        );

        await notifications.refreshReturningSeries(7);

        verify(
          () => remote.getMediaDetailsBundle(7, type: MediaType.tv),
        ).called(1);
        verifyNever(() => remote.getMediaItem(any(), type: any(named: 'type')));
        verifyNever(
          () => remote.getMediaCredits(any(), type: any(named: 'type')),
        );
        verifyNever(() => remote.getSimilarMedia(any(), any()));
        verifyNever(() => remote.getRecommendedMedia(any(), any()));
        verifyNever(() => remote.getWatchProviders(any(), any()));
        verifyNever(() => remote.getVideos(any(), any()));

        verify(() => cache.cacheItem(show)).called(1);
        final cached =
            verify(() => cache.cacheDetails(captureAny())).captured.single
                as MediaDetails;
        expect(cached.item, show);
        expect(cached.director?.name, 'Vince Gilligan');
        expect(cached.director?.job, 'Creator');
      },
    );
  });
}

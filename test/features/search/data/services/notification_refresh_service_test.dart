import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/features/search/data/services/media_details_service.dart';
import 'package:mediavore/features/search/data/services/next_episode_scanner.dart';
import 'package:mediavore/features/search/data/services/notification_refresh_service.dart';
import 'package:mediavore/features/search/data/services/quick_add_service.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../helpers/mocks.dart';

void main() {
  late MockMediaRemoteDataSource remote;
  late NotificationRefreshService service;

  setUpAll(() {
    registerFallbackValue(MediaType.tv);
  });

  setUp(() {
    remote = MockMediaRemoteDataSource();
    final local = MockMediaListLocalDataSource();
    final cache = MockMediaCache();
    final details = MediaDetailsService(remoteDataSource: remote, cache: cache);
    final scanner = NextEpisodeScanner(details);
    service = NotificationRefreshService(
      remoteDataSource: remote,
      localDataSource: local,
      cache: cache,
      details: details,
      scanner: scanner,
      quickAdd: QuickAddService(
        remoteDataSource: remote,
        localDataSource: local,
        cache: cache,
        details: details,
        scanner: scanner,
      ),
    );
  });

  group('NotificationRefreshService.refreshReturningSeries', () {
    test(
      'should log and leave no uncaught error when every request fails',
      () async {
        final error = Exception('offline');
        when(
          () => remote.getMediaItem(any(), type: any(named: 'type')),
        ).thenAnswer((_) async => throw error);
        when(
          () => remote.getMediaCredits(any(), type: any(named: 'type')),
        ).thenAnswer((_) async => throw error);
        when(
          () => remote.getSimilarMedia(any(), any()),
        ).thenAnswer((_) async => throw error);
        when(
          () => remote.getRecommendedMedia(any(), any()),
        ).thenAnswer((_) async => throw error);
        when(
          () => remote.getWatchProviders(any(), any()),
        ).thenAnswer((_) async => throw error);
        when(
          () => remote.getVideos(any(), any()),
        ).thenAnswer((_) async => throw error);

        final logs = <String>[];
        final originalDebugPrint = debugPrint;
        debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
        addTearDown(() => debugPrint = originalDebugPrint);

        final uncaught = <Object>[];
        final done = Completer<void>();
        unawaited(
          runZonedGuarded(
            () async {
              await service.refreshReturningSeries(42);
              // Let any error left on an unlistened future surface.
              await Future<void>.delayed(Duration.zero);
              done.complete();
            },
            (e, _) {
              uncaught.add(e);
              if (!done.isCompleted) done.complete();
            },
          ),
        );
        await done.future;

        expect(uncaught, isEmpty);
        expect(
          logs,
          contains('Failed to refresh returning series 42: Exception: offline'),
        );
      },
    );
  });
}

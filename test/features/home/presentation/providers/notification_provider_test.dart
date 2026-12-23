import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/features/home/presentation/providers/notification_provider.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../helpers/mocks.dart';

void main() {
  late MockMediaRepository mockRepository;
  late NotificationProvider provider;

  final tNotified = NotifiedItem(
    tmdbId: 201,
    title: 'Stranger Things',
    posterPath: '/stranger.jpg',
    type: MediaType.tv,
    autoNotify: true,
  );

  const tSeries = MediaItem(
    id: 201,
    title: 'Stranger Things',
    overview: 'Upside Down',
    releaseDate: '2016-07-15',
    mediaType: MediaType.tv,
  );

  setUpAll(() {
    registerFallbackValue(tSeries);
  });

  setUp(() {
    mockRepository = MockMediaRepository();
    when(
      () => mockRepository.getNotifiedItems(),
    ).thenAnswer((_) async => [tNotified]);
    when(
      () => mockRepository.watchNotifiedItems(),
    ).thenAnswer((_) => const Stream.empty());
    when(
      () => mockRepository.toggleNotification(any()),
    ).thenAnswer((_) async {});
    when(() => mockRepository.refreshNotifiedItems()).thenAnswer((_) async {});

    provider = NotificationProvider(mockRepository);
  });

  tearDown(() {
    provider.dispose();
  });

  group('NotificationProvider', () {
    test('initializes and checks isNotified correctly', () async {
      await provider.init();

      expect(provider.notifiedItems.length, 1);
      expect(provider.isNotified(tSeries), isTrue);
    });

    test('toggleNotification updates notified state', () async {
      await provider.init();
      when(() => mockRepository.getNotifiedItems()).thenAnswer((_) async => []);

      await provider.toggleNotification(tSeries);

      verify(() => mockRepository.toggleNotification(tSeries)).called(1);
      expect(provider.isNotified(tSeries), isFalse);
    });

    test('refreshNotifiedItems toggles isNotifiedRefreshing state', () async {
      await provider.init();

      final states = <bool>[];
      provider.addListener(() => states.add(provider.isNotifiedRefreshing));

      await provider.refreshNotifiedItems();

      expect(states, contains(true));
      expect(provider.isNotifiedRefreshing, isFalse);
      verify(() => mockRepository.refreshNotifiedItems()).called(1);
    });

    test(
      'should collapse a burst of notified-item writes into one reload',
      () async {
        final writes = StreamController<void>();
        when(
          () => mockRepository.watchNotifiedItems(),
        ).thenAnswer((_) => writes.stream);
        addTearDown(writes.close);

        var reloads = 0;
        when(() => mockRepository.getNotifiedItems()).thenAnswer((_) async {
          reloads++;
          return [tNotified];
        });

        await provider.init();

        for (var i = 0; i < 5; i++) {
          writes.add(null);
        }
        expect(
          reloads,
          1,
          reason: 'a burst of writes is buffered, not reloaded one by one',
        );

        await Future<void>.delayed(const Duration(milliseconds: 350));

        expect(reloads, 2, reason: 'one reload fires once the burst settles');
      },
    );

    test('should cancel a pending reload when disposed', () async {
      final writes = StreamController<void>();
      when(
        () => mockRepository.watchNotifiedItems(),
      ).thenAnswer((_) => writes.stream);

      var reloads = 0;
      when(() => mockRepository.getNotifiedItems()).thenAnswer((_) async {
        reloads++;
        return [tNotified];
      });

      final fresh = NotificationProvider(mockRepository);

      // The constructor's init loads once, then subscribes: wait for the
      // subscription before pushing an event (a single-subscription stream
      // cannot be listened twice, so no second `init()` here).
      await untilCalled(() => mockRepository.watchNotifiedItems());
      expect(reloads, 1);

      // The debounce timer is now pending, before its delay elapses.
      writes.add(null);
      await pumpEventQueue();
      expect(reloads, 1);

      fresh.dispose();

      await Future<void>.delayed(const Duration(milliseconds: 350));

      expect(reloads, 1, reason: 'dispose cancels the pending debounce reload');
      unawaited(writes.close());
    });
  });
}

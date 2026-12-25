import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_details.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/domain/entities/seen_item.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:mediavore/features/settings/presentation/providers/cache_admin_provider.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../helpers/mocks.dart';

void main() {
  setUpAll(() {
    registerFallbackValue(ImportMode.append);
    registerFallbackValue(MediaType.movie);
    registerFallbackValue(
      SeenItem(
        tmdbId: 1,
        type: MediaType.movie,
        title: 'T',
        seenDate: DateTime.now(),
      ),
    );
  });

  late MockMediaRepository mockRepository;
  late CacheAdminProvider provider;

  setUp(() {
    mockRepository = MockMediaRepository();
    when(() => mockRepository.getCacheSize()).thenAnswer((_) async => 1024);
    when(() => mockRepository.getSeenDbSize()).thenAnswer((_) async => 2048);
    when(
      () => mockRepository.clearCache(complete: any(named: 'complete')),
    ).thenAnswer((_) async {});
    when(() => mockRepository.fillCache()).thenAnswer((_) async {});
    when(
      () => mockRepository.exportAllData(),
    ).thenAnswer((_) async => [1, 2, 3]);

    provider = CacheAdminProvider(mockRepository);
  });

  tearDown(() {
    provider.dispose();
  });

  group('CacheAdminProvider', () {
    test('initializes cache and db sizes', () async {
      await provider.init();

      expect(provider.cacheSize, 1024);
      expect(provider.seenDbSize, 2048);
    });

    test('clearCache updates cache size and manages loading state', () async {
      await provider.init();
      when(() => mockRepository.getCacheSize()).thenAnswer((_) async => 0);

      final loadingStates = <bool>[];
      provider.addListener(() => loadingStates.add(provider.isCacheLoading));

      await provider.clearCache(complete: true);

      expect(loadingStates, contains(true));
      expect(provider.isCacheLoading, isFalse);
      expect(provider.cacheSize, 0);
      verify(() => mockRepository.clearCache(complete: true)).called(1);
    });

    test('clearCache drops the loading flag exactly once on success', () async {
      await provider.init();
      when(() => mockRepository.getCacheSize()).thenAnswer((_) async => 0);

      final loadingStates = <bool>[];
      provider.addListener(() => loadingStates.add(provider.isCacheLoading));

      await provider.clearCache(complete: true);

      expect(loadingStates, [true, false]);
      expect(provider.isCacheLoading, isFalse);
      expect(provider.cacheSize, 0);
    });

    test('fillCache drops the loading flag exactly once on success', () async {
      await provider.init();
      when(() => mockRepository.getCacheSize()).thenAnswer((_) async => 4096);

      final loadingStates = <bool>[];
      provider.addListener(() => loadingStates.add(provider.isCacheLoading));

      await provider.fillCache();

      expect(loadingStates, [true, false]);
      expect(provider.isCacheLoading, isFalse);
      expect(provider.cacheSize, 4096);
    });

    test('exportAllData delegates to repository', () async {
      final data = await provider.exportAllData();
      expect(data, [1, 2, 3]);
      verify(() => mockRepository.exportAllData()).called(1);
    });
  });

  group('CacheAdminProvider loading flags on error', () {
    test(
      'should not leak an uncaught error when the constructor init fails',
      () async {
        when(
          () => mockRepository.getCacheSize(),
        ).thenAnswer((_) async => throw Exception('size boom'));

        final uncaught = <Object>[];
        late CacheAdminProvider failing;
        await runZonedGuarded(() async {
          failing = CacheAdminProvider(mockRepository);
          await pumpEventQueue();
        }, (e, _) => uncaught.add(e));

        expect(uncaught, isEmpty);
        expect(failing.isCacheLoading, isFalse);
        failing.dispose();
      },
    );

    test(
      'updateCacheSize should reset the loading flag when the repository throws',
      () async {
        when(
          () => mockRepository.getCacheSize(),
        ).thenThrow(Exception('size boom'));

        await expectLater(provider.updateCacheSize(), throwsException);

        expect(provider.isCacheLoading, isFalse);
      },
    );

    test(
      'updateSeenDbSize should reset the loading flag when the repository throws',
      () async {
        when(
          () => mockRepository.getSeenDbSize(),
        ).thenThrow(Exception('db boom'));

        await expectLater(provider.updateSeenDbSize(), throwsException);

        expect(provider.isDbSizeLoading, isFalse);
      },
    );

    test(
      'clearCache should reset the loading flag when the repository throws',
      () async {
        when(
          () => mockRepository.clearCache(complete: any(named: 'complete')),
        ).thenThrow(Exception('clear boom'));

        await expectLater(provider.clearCache(complete: true), throwsException);

        expect(provider.isCacheLoading, isFalse);
      },
    );

    test(
      'fillCache should reset the loading flag when the repository throws',
      () async {
        when(
          () => mockRepository.fillCache(),
        ).thenThrow(Exception('fill boom'));

        await expectLater(provider.fillCache(), throwsException);

        expect(provider.isCacheLoading, isFalse);
      },
    );
  });

  group('CacheAdminProvider import results', () {
    void stubImport() {
      when(
        () => mockRepository.importAllData(
          any(),
          mode: any(named: 'mode'),
          onProgress: any(named: 'onProgress'),
        ),
      ).thenAnswer((_) async {});
    }

    test('should report failure when the repository import throws', () async {
      when(
        () => mockRepository.importAllData(
          any(),
          mode: any(named: 'mode'),
          onProgress: any(named: 'onProgress'),
        ),
      ).thenThrow(Exception('import boom'));

      await provider.importAllData([1, 2, 3]);

      expect(provider.lastOperationResult, StorageOperationResult.failure);
      expect(provider.lastOperationError, contains('import boom'));
      expect(provider.importStatus, contains('import boom'));
      expect(provider.isImporting, isFalse);
    });

    test('should report failure when onImported throws', () async {
      stubImport();

      await provider.importAllData([
        1,
        2,
        3,
      ], onImported: () async => throw Exception('reload boom'));

      expect(provider.lastOperationResult, StorageOperationResult.failure);
      expect(provider.lastOperationError, contains('reload boom'));
      expect(provider.isImporting, isFalse);
    });

    test('should report success only after onImported completes', () async {
      stubImport();
      String? statusWhileReloading;
      var onImportedCompleted = false;

      await provider.importAllData(
        [1, 2, 3],
        onImported: () async {
          statusWhileReloading = provider.importStatus;
          expect(
            provider.lastOperationResult,
            StorageOperationResult.none,
            reason: 'Result must not be success before onImported finishes',
          );
          onImportedCompleted = true;
        },
      );

      expect(
        statusWhileReloading,
        fallbackLocalizations.progressReloadingCache,
      );
      expect(onImportedCompleted, isTrue);
      expect(provider.lastOperationResult, StorageOperationResult.success);
      expect(provider.lastOperationError, isNull);
      expect(provider.importStatus, fallbackLocalizations.progressDone);
      expect(provider.isImporting, isFalse);
    });
  });

  group('CacheAdminProvider refetch results', () {
    test('should report success when nothing is refetched', () async {
      when(() => mockRepository.getSeenItems()).thenAnswer((_) async => []);

      await provider.refetchMissingData();

      expect(provider.lastOperationResult, StorageOperationResult.success);
      expect(provider.lastOperationError, isNull);
      expect(provider.importStatus, fallbackLocalizations.progressDone);
      expect(provider.isImporting, isFalse);
    });

    test('should report failure when seen items cannot load', () async {
      when(() => mockRepository.getSeenItems()).thenThrow(Exception('db boom'));

      await provider.refetchMissingData();

      expect(provider.lastOperationResult, StorageOperationResult.failure);
      expect(provider.lastOperationError, contains('db boom'));
      expect(provider.importStatus, contains('db boom'));
      expect(provider.isImporting, isFalse);
    });

    test(
      'should refetch an episode runtime from its season, not the show',
      () async {
        final episode = SeenItem(
          id: 1,
          tmdbId: 2,
          type: MediaType.tv,
          title: 'Show S1E1',
          seenDate: DateTime.utc(2026),
          seasonNumber: 1,
          episodeNumber: 1,
        );
        when(
          () => mockRepository.getSeenItems(),
        ).thenAnswer((_) async => [episode]);
        when(() => mockRepository.getSeasonDetails(2, 1)).thenAnswer(
          (_) async => {
            'episodes': <dynamic>[
              {'episode_number': 1, 'runtime': 25},
            ],
          },
        );
        // The show reports 60 min; the episode's 25 min must win.
        when(
          () => mockRepository.getMediaDetails(2, type: MediaType.tv),
        ).thenAnswer(
          (_) async => MediaDetails(
            item: const MediaItem(
              id: 2,
              title: 'Show',
              overview: '',
              releaseDate: '2020-01-01',
              mediaType: MediaType.tv,
              runtime: 60,
            ),
            cast: const [],
          ),
        );

        await provider.refetchMissingData();

        expect(provider.lastOperationResult, StorageOperationResult.success);
        final updated =
            verify(
                  () => mockRepository.updateSeenEntry(captureAny()),
                ).captured.single
                as SeenItem;
        expect(updated.runtime, 25);
        expect(updated.seasonNumber, 1);
        expect(updated.episodeNumber, 1);
        verify(() => mockRepository.getSeasonDetails(2, 1)).called(1);
        verifyNever(
          () => mockRepository.getMediaDetails(any(), type: any(named: 'type')),
        );
      },
    );

    test(
      'should fall back to the show runtime when the episode has no runtime',
      () async {
        final episode = SeenItem(
          id: 2,
          tmdbId: 2,
          type: MediaType.tv,
          title: 'Show S1E2',
          seenDate: DateTime.utc(2026, 1, 2),
          seasonNumber: 1,
          episodeNumber: 2,
        );
        when(
          () => mockRepository.getSeenItems(),
        ).thenAnswer((_) async => [episode]);
        // Episode 2 is absent from the season: no episode runtime to use.
        when(() => mockRepository.getSeasonDetails(2, 1)).thenAnswer(
          (_) async => {
            'episodes': <dynamic>[
              {'episode_number': 1, 'runtime': 25},
            ],
          },
        );
        when(
          () => mockRepository.getMediaDetails(2, type: MediaType.tv),
        ).thenAnswer(
          (_) async => MediaDetails(
            item: const MediaItem(
              id: 2,
              title: 'Show',
              overview: '',
              releaseDate: '2020-01-01',
              mediaType: MediaType.tv,
              runtime: 60,
            ),
            cast: const [],
          ),
        );

        await provider.refetchMissingData();

        final updated =
            verify(
                  () => mockRepository.updateSeenEntry(captureAny()),
                ).captured.single
                as SeenItem;
        expect(updated.runtime, 60);
      },
    );

    test(
      'should fall back to the show runtime when the season lookup fails',
      () async {
        final episode = SeenItem(
          id: 4,
          tmdbId: 2,
          type: MediaType.tv,
          title: 'Show S1E3',
          seenDate: DateTime.utc(2026, 1, 4),
          seasonNumber: 1,
          episodeNumber: 3,
        );
        when(
          () => mockRepository.getSeenItems(),
        ).thenAnswer((_) async => [episode]);
        when(
          () => mockRepository.getSeasonDetails(2, 1),
        ).thenThrow(Exception('season offline'));
        when(
          () => mockRepository.getMediaDetails(2, type: MediaType.tv),
        ).thenAnswer(
          (_) async => MediaDetails(
            item: const MediaItem(
              id: 2,
              title: 'Show',
              overview: '',
              releaseDate: '2020-01-01',
              mediaType: MediaType.tv,
              runtime: 60,
            ),
            cast: const [],
          ),
        );

        await provider.refetchMissingData();

        expect(provider.lastOperationResult, StorageOperationResult.success);
        final updated =
            verify(
                  () => mockRepository.updateSeenEntry(captureAny()),
                ).captured.single
                as SeenItem;
        expect(updated.runtime, 60);
      },
    );

    test('should refetch a movie runtime from the movie details', () async {
      final movie = SeenItem(
        id: 3,
        tmdbId: 1,
        type: MediaType.movie,
        title: 'Movie',
        seenDate: DateTime.utc(2026, 1, 3),
      );
      when(
        () => mockRepository.getSeenItems(),
      ).thenAnswer((_) async => [movie]);
      when(() => mockRepository.getMediaDetails(1)).thenAnswer(
        (_) async => MediaDetails(
          item: const MediaItem(
            id: 1,
            title: 'Movie',
            overview: '',
            releaseDate: '2020-01-01',
            runtime: 120,
          ),
          cast: const [],
        ),
      );

      await provider.refetchMissingData();

      final updated =
          verify(
                () => mockRepository.updateSeenEntry(captureAny()),
              ).captured.single
              as SeenItem;
      expect(updated.runtime, 120);
      verify(() => mockRepository.getMediaDetails(1)).called(1);
    });

    test(
      'should fetch a season once for two episodes of the same season',
      () async {
        final first = SeenItem(
          id: 4,
          tmdbId: 2,
          type: MediaType.tv,
          title: 'Show S1E1',
          seenDate: DateTime.utc(2026),
          seasonNumber: 1,
          episodeNumber: 1,
        );
        final second = SeenItem(
          id: 5,
          tmdbId: 2,
          type: MediaType.tv,
          title: 'Show S1E2',
          seenDate: DateTime.utc(2026, 1, 2),
          seasonNumber: 1,
          episodeNumber: 2,
        );
        when(
          () => mockRepository.getSeenItems(),
        ).thenAnswer((_) async => [first, second]);
        when(() => mockRepository.getSeasonDetails(2, 1)).thenAnswer(
          (_) async => {
            'episodes': <dynamic>[
              {'episode_number': 1, 'runtime': 25},
              {'episode_number': 2, 'runtime': 31},
            ],
          },
        );

        await provider.refetchMissingData();

        verify(() => mockRepository.getSeasonDetails(2, 1)).called(1);
        verify(() => mockRepository.updateSeenEntry(any())).called(2);
        verifyNever(
          () => mockRepository.getMediaDetails(any(), type: any(named: 'type')),
        );
      },
    );

    test(
      'should not share the details of a movie and a show with the same id',
      () async {
        final movie = SeenItem(
          id: 7,
          tmdbId: 9,
          type: MediaType.movie,
          title: 'Movie',
          seenDate: DateTime.utc(2026),
        );
        final show = SeenItem(
          id: 8,
          tmdbId: 9,
          type: MediaType.tv,
          title: 'Show',
          seenDate: DateTime.utc(2026, 1, 2),
        );
        when(
          () => mockRepository.getSeenItems(),
        ).thenAnswer((_) async => [movie, show]);
        MediaDetails detailsWith(int runtime) => MediaDetails(
          item: MediaItem(
            id: 9,
            title: 'T',
            overview: '',
            releaseDate: '2020-01-01',
            runtime: runtime,
          ),
          cast: const [],
        );
        when(
          () => mockRepository.getMediaDetails(9),
        ).thenAnswer((_) async => detailsWith(120));
        when(
          () => mockRepository.getMediaDetails(9, type: MediaType.tv),
        ).thenAnswer((_) async => detailsWith(42));

        await provider.refetchMissingData();

        final updated = verify(
          () => mockRepository.updateSeenEntry(captureAny()),
        ).captured.cast<SeenItem>();
        expect({for (final i in updated) i.id: i.runtime}, {7: 120, 8: 42});
      },
    );

    test('should not touch items that already have a runtime', () async {
      final known = SeenItem(
        id: 6,
        tmdbId: 2,
        type: MediaType.tv,
        title: 'Show S1E1',
        seenDate: DateTime.utc(2026),
        seasonNumber: 1,
        episodeNumber: 1,
        runtime: 45,
      );
      when(
        () => mockRepository.getSeenItems(),
      ).thenAnswer((_) async => [known]);

      await provider.refetchMissingData();

      expect(provider.lastOperationResult, StorageOperationResult.success);
      verifyNever(() => mockRepository.updateSeenEntry(any()));
      verifyNever(() => mockRepository.getSeasonDetails(any(), any()));
      verifyNever(
        () => mockRepository.getMediaDetails(any(), type: any(named: 'type')),
      );
    });
  });
}

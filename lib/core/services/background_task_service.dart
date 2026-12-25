import 'package:flutter/foundation.dart';
import 'package:mediavore/core/cache/cache_warmup_policy.dart';
import 'package:mediavore/core/di/injection.config.dart';
import 'package:mediavore/core/di/injection.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/domain/entities/seen_item.dart';
import 'package:mediavore/core/security/tmdb_credential_store.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:workmanager/workmanager.dart';

const fetchTask = 'dailySync';
const fetchTaskIdentifier = 'fr.zimberts.mediavore.dailySync';
const refreshReturningSeriesTask = 'refreshReturningSeries';
const refreshReturningSeriesPrefix = 'refresh_';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      debugPrint('Native called background task: $task');

      // The daily sync below refreshes what it needs; skip the full cache
      // warm-up that MediaRepositoryImpl would otherwise start on creation.
      CacheWarmupPolicy.isBackgroundIsolate = true;

      // Initialize full DI safely so we can use locator<MediaRepository>()
      // It includes opening Isar gracefully.
      await init(locator);

      // Every task below needs TMDB: without a credential each request would
      // fail, so don't start them.
      if (!locator<TmdbCredentialStore>().hasCredential) {
        debugPrint('No TMDB credential; skipping background task $task.');
        return true;
      }

      final repo = locator<MediaRepository>();

      if (task == fetchTask ||
          task == fetchTaskIdentifier ||
          task == Workmanager.iOSBackgroundTask) {
        debugPrint('Running daily background sync...');
        final seenItems = await repo.getSeenItems();

        final Map<int, List<SeenItem>> tvWatches = {};
        for (var item in seenItems) {
          if (item.type.name == 'tv') {
            // MediaType.tv
            tvWatches.putIfAbsent(item.tmdbId, () => []).add(item);
          }
        }

        for (final entry in tvWatches.entries) {
          final tmdbId = entry.key;
          if (tmdbId < 0) continue;
          final watches = entry.value;

          int maxSeason = 0;
          int maxEpisode = 0;
          for (var w in watches) {
            final s = w.seasonNumber ?? 0;
            final e = w.episodeNumber ?? 0;
            if (s > maxSeason) {
              maxSeason = s;
              maxEpisode = e;
            } else if (s == maxSeason && e > maxEpisode) {
              maxEpisode = e;
            }
          }

          try {
            final details = await repo.getMediaDetails(
              tmdbId,
              type: MediaType.values.firstWhere((t) => t.name == 'tv'),
            );
            final mediaItem = details.item;

            final isReturning =
                mediaItem.status?.toLowerCase() == 'returning series';
            final isLastEpisode =
                mediaItem.lastSeasonNumber == maxSeason &&
                mediaItem.lastEpisodeNumber == maxEpisode;

            if (isReturning && isLastEpisode) {
              final cacheDate = await repo.getCacheUpdateDate(
                tmdbId,
                MediaType.values.firstWhere((t) => t.name == 'tv'),
              );
              if (cacheDate == null) continue;

              // Weekly shows publish at any time, so refresh once a day
              // instead of guessing the air weekday.
              final age = DateTime.now().difference(cacheDate).inDays;

              if (age >= 1) {
                debugPrint('Daily sync refreshing returning series: $tmdbId');
                await repo.refreshReturningSeries(tmdbId);
              }
            }
          } catch (e) {
            debugPrint(
              '[Background] refreshReturningSeries($tmdbId) failed: $e',
            );
          }
        }

        // Reconcile Releases entries missing fresh data, one series at a time.
        // Each series is throttled internally to at most once a day.
        try {
          final notified = await repo.getNotifiedItems();
          for (final n in notified) {
            await repo.refreshNotificationForSeries(n.tmdbId, n.type);
          }
        } catch (e) {
          debugPrint('[Background] notification refresh failed: $e');
        }
      } else if (task == refreshReturningSeriesTask ||
          task.startsWith(refreshReturningSeriesPrefix)) {
        final id = inputData?['tmdbId'] as int?;
        if (id != null) {
          debugPrint('Running 1-off refresh for series ID: $id...');
          await repo.refreshReturningSeries(id);
        }
      }
      return true;
    } catch (err, stack) {
      debugPrint('Background Task Failed: $err');
      debugPrint(stack.toString());
      return false; // return false on failure
    }
  });
}

class BackgroundTaskService {
  static Future<void> initialize() {
    return Workmanager().initialize(callbackDispatcher);
  }

  /// Idempotent: `update` keeps the already-enqueued periodic work (and its
  /// schedule) instead of re-enqueuing it on every launch, while still
  /// applying any change to its configuration.
  static Future<void> registerDailySync() {
    return Workmanager().registerPeriodicTask(
      fetchTaskIdentifier,
      fetchTask,
      frequency: const Duration(days: 1),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      constraints: Constraints(
        networkType: NetworkType.connected, // Only run on wifi/data
      ),
    );
  }

  static Future<void> dispatchOneOffRefresh(int tmdbId) {
    return Workmanager().registerOneOffTask(
      'refresh_${tmdbId}_${DateTime.now().millisecondsSinceEpoch}', // Unique ID
      refreshReturningSeriesTask,
      inputData: {'tmdbId': tmdbId},
      constraints: Constraints(networkType: NetworkType.connected),
    );
  }
}

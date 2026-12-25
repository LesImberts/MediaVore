import 'package:injectable/injectable.dart';
import 'package:isar_community/isar.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/features/books/data/datasources/book_local_data_source.dart';
import 'package:mediavore/features/books/data/models/book_model.dart';
import 'package:mediavore/features/books/data/models/book_read_record.dart';
import 'package:mediavore/features/media_details/data/models/liked_item.dart';
import 'package:mediavore/features/media_details/data/models/manual_media_model.dart';
import 'package:mediavore/features/media_details/data/models/media_list_item.dart';
import 'package:mediavore/features/media_details/data/models/notified_item_model.dart';
import 'package:mediavore/features/media_details/data/models/quick_add_item_model.dart';
import 'package:mediavore/features/media_details/data/models/quick_add_opt_out_model.dart';
import 'package:mediavore/features/media_details/data/models/seen_item_model.dart';
import 'package:mediavore/features/media_details/data/models/swipe_decision_model.dart';
import 'package:mediavore/features/media_details/data/models/user_list.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';

@lazySingleton
class MediaListLocalDataSource {
  final Isar _isar;

  MediaListLocalDataSource(this._isar);

  /// Whether the database already holds user data: seen history, list
  /// items, likes, release alerts, swipe decisions, or a list other than the
  /// default watchlist. Synchronous (a few counts) so the first frame can
  /// decide whether to show the first-launch onboarding.
  bool hasUserData() =>
      _isar.seenItemModels.countSync() > 0 ||
      _isar.mediaListItems.countSync() > 0 ||
      _isar.likedItems.countSync() > 0 ||
      _isar.notifiedItemModels.countSync() > 0 ||
      _isar.swipeDecisionModels.countSync() > 0 ||
      _isar.userLists.filter().not().nameEqualTo('watchlist').countSync() > 0;

  Future<void> addToList({
    required int id,
    required String type,
    required String listName,
    required String title,
  }) async {
    await _isar.writeTxn(
      () =>
          _addToListInTxn(id: id, type: type, listName: listName, title: title),
    );
  }

  /// Atomically adds [items] to [listName] in order, skipping any already present.
  Future<void> addAllToList({
    required List<MediaItem> items,
    required String listName,
  }) async {
    if (items.isEmpty) return;
    await _isar.writeTxn(() async {
      for (final item in items) {
        await _addToListInTxn(
          id: item.id,
          type: item.mediaType.name,
          listName: listName,
          title: item.title,
        );
      }
    });
  }

  /// Atomically moves [items] from [fromList] to [toList] in order,
  /// skipping any already present in [toList].
  Future<void> moveItems({
    required List<MediaItem> items,
    required String fromList,
    required String toList,
  }) async {
    if (items.isEmpty || fromList == toList) return;
    await _isar.writeTxn(() async {
      for (final item in items) {
        await _addToListInTxn(
          id: item.id,
          type: item.mediaType.name,
          listName: toList,
          title: item.title,
        );
        await _isar.mediaListItems
            .filter()
            .idEqualTo(item.id)
            .typeEqualTo(item.mediaType.name)
            .listNameEqualTo(fromList)
            .deleteAll();
      }
    });
  }

  /// Must run inside a write transaction.
  Future<void> _addToListInTxn({
    required int id,
    required String type,
    required String listName,
    required String title,
  }) async {
    final existing = await _isar.mediaListItems
        .filter()
        .idEqualTo(id)
        .typeEqualTo(type)
        .listNameEqualTo(listName)
        .findFirst();

    if (existing == null) {
      final maxItem = await _isar.mediaListItems
          .filter()
          .listNameEqualTo(listName)
          .sortByPositionDesc()
          .findFirst();
      final nextPosition = maxItem != null ? maxItem.position + 1 : 0;

      final item = MediaListItem(
        id: id,
        type: type,
        listName: listName,
        title: title,
        position: nextPosition,
      );
      await _isar.mediaListItems.put(item);
    }
  }

  Future<void> removeFromList(int id, String type, String listName) async {
    await _isar.writeTxn(() async {
      await _isar.mediaListItems
          .filter()
          .idEqualTo(id)
          .typeEqualTo(type)
          .listNameEqualTo(listName)
          .deleteAll();
    });
  }

  Future<List<MediaListItem>> getListItems(String listName) async {
    return await _isar.mediaListItems
        .filter()
        .listNameEqualTo(listName)
        .sortByPosition()
        .findAll();
  }

  Future<List<String>> getListEntries(String listName) async {
    final items = await getListItems(listName);
    return items.map((item) => '${item.id}:${item.type}').toList();
  }

  Future<void> updateListOrder(
    String listName,
    List<String> orderedEntries,
  ) async {
    await _isar.writeTxn(() async {
      for (int i = 0; i < orderedEntries.length; i++) {
        final parts = orderedEntries[i].split(':');
        final id = int.parse(parts[0]);
        final type = parts[1];

        final item = await _isar.mediaListItems
            .filter()
            .idEqualTo(id)
            .typeEqualTo(type)
            .listNameEqualTo(listName)
            .findFirst();

        if (item != null) {
          item.position = i;
          await _isar.mediaListItems.put(item);
        }
      }
    });
  }

  Future<List<String>> getAllListNames() async {
    final lists = await _isar.userLists.where().findAll();
    final names = lists.map((l) => l.name).toList();
    if (!names.contains('watchlist')) {
      names.insert(0, 'watchlist');
    }
    return names;
  }

  Future<void> createList(String name) async {
    await _isar.writeTxn(() => _createListInTxn(name));
  }

  /// Must run inside a write transaction.
  Future<void> _createListInTxn(String name) async {
    final existing = await _isar.userLists
        .filter()
        .nameEqualTo(name)
        .findFirst();
    if (existing == null) {
      await _isar.userLists.put(UserList(name: name));
    }
  }

  Future<void> deleteList(String name) async {
    if (name.toLowerCase() == 'watchlist') return; // Cannot delete watchlist
    await _isar.writeTxn(() async {
      await _isar.userLists.filter().nameEqualTo(name).deleteAll();
      await _isar.mediaListItems.filter().listNameEqualTo(name).deleteAll();
    });
  }

  // Seen Items methods
  Future<void> markAsSeen(SeenItemModel item) async {
    await _isar.writeTxn(() async {
      await _isar.seenItemModels.put(item);
    });
  }

  Future<void> markManyAsSeen(List<SeenItemModel> items) async {
    await _isar.writeTxn(() async {
      await _isar.seenItemModels.putAll(items);
    });
  }

  /// Removes the seen entries of [tmdbId] of [type], scoped to a season
  /// and/or an episode when those are provided; otherwise every viewing of
  /// the title (a movie, or a whole series) is removed.
  Future<void> removeFromSeen(
    int tmdbId,
    String type, {
    int? seasonNumber,
    int? episodeNumber,
  }) async {
    await _isar.writeTxn(() async {
      var query = _isar.seenItemModels
          .filter()
          .tmdbIdEqualTo(tmdbId)
          .typeEqualTo(type);
      if (seasonNumber != null) {
        query = query.seasonNumberEqualTo(seasonNumber);
      }
      if (episodeNumber != null) {
        query = query.episodeNumberEqualTo(episodeNumber);
      }
      await query.deleteAll();
    });
  }

  Future<List<SeenItemModel>> getAllSeenItems() async {
    return await _isar.seenItemModels
        .where()
        .sortBySeenDateDesc()
        .thenBySeasonNumberDesc()
        .thenByEpisodeNumberDesc()
        .findAll();
  }

  Future<List<SeenItemModel>> getSeenStatus(int tmdbId, String type) async {
    return await _isar.seenItemModels
        .filter()
        .tmdbIdEqualTo(tmdbId)
        .typeEqualTo(type)
        .findAll();
  }

  Future<void> deleteSeenEntry(int isarId) async {
    await _isar.writeTxn(() async {
      await _isar.seenItemModels.delete(isarId);
    });
  }

  Future<SeenItemModel?> getSeenEntryByIsarId(int isarId) async {
    return await _isar.seenItemModels.get(isarId);
  }

  Future<void> updatePosterPath(
    int tmdbId,
    String type,
    String posterPath,
  ) async {
    await _isar.writeTxn(() async {
      final items = await _isar.seenItemModels
          .filter()
          .tmdbIdEqualTo(tmdbId)
          .typeEqualTo(type, caseSensitive: false)
          .findAll();

      for (final item in items) {
        if (item.posterPath == null || item.posterPath!.isEmpty) {
          final updated = SeenItemModel(
            tmdbId: item.tmdbId,
            type: item.type,
            title: item.title,
            posterPath: posterPath,
            seenDate: item.seenDate,
            seasonNumber: item.seasonNumber,
            episodeNumber: item.episodeNumber,
            runtime: item.runtime,
            genres: item.genres,
          );
          updated.isarId = item.isarId;
          await _isar.seenItemModels.put(updated);
        }
      }
    });
  }

  Future<List<SeenItemModel>> getExportData({
    DateTime? start,
    DateTime? end,
    int? tmdbId,
    String? type,
  }) async {
    if (start == null && end == null && tmdbId == null && type == null) {
      return await _isar.seenItemModels.where().findAll();
    }

    var query = _isar.seenItemModels.filter().isarIdIsNotNull();

    if (start != null) {
      query = query.and().seenDateGreaterThan(start, include: true);
    }
    if (end != null) {
      query = query.and().seenDateLessThan(end, include: true);
    }
    if (tmdbId != null) {
      query = query.and().tmdbIdEqualTo(tmdbId);
    }
    if (type != null) {
      query = query.and().typeEqualTo(type);
    }

    return await query.findAll();
  }

  Future<void> importSeenItems(
    List<SeenItemModel> items, {
    required ImportMode mode,
  }) async {
    await _isar.writeTxn(() => _importSeenInTxn(items, mode));
  }

  /// Must run inside a write transaction.
  Future<void> _importSeenInTxn(List<SeenItemModel> items, ImportMode mode) =>
      _importItemsInTxn(
        _isar.seenItemModels,
        items,
        mode: mode,
        // Same entry: same episode seen within a second of each other.
        exists: (item) => _isar.seenItemModels
            .filter()
            .tmdbIdEqualTo(item.tmdbId)
            .typeEqualTo(item.type)
            .seasonNumberEqualTo(item.seasonNumber)
            .episodeNumberEqualTo(item.episodeNumber)
            .seenDateBetween(
              item.seenDate.subtract(const Duration(seconds: 1)),
              item.seenDate.add(const Duration(seconds: 1)),
            )
            .findFirst()
            .then((e) => e != null),
      );

  Future<int> getSeenDbSize() async {
    return await _isar.seenItemModels.getSize();
  }

  // Like methods
  Future<void> toggleLike({
    required int tmdbId,
    required String type,
    required String title,
  }) async {
    await _isar.writeTxn(() async {
      final existing = await _isar.likedItems
          .filter()
          .tmdbIdEqualTo(tmdbId)
          .typeEqualTo(type)
          .findFirst();

      if (existing != null) {
        await _isar.likedItems.delete(existing.isarId!);
      } else {
        await _isar.likedItems.put(
          LikedItem(tmdbId: tmdbId, type: type, title: title),
        );
      }
    });
  }

  Future<bool> isLiked(int tmdbId, String type) async {
    final count = await _isar.likedItems
        .filter()
        .tmdbIdEqualTo(tmdbId)
        .typeEqualTo(type)
        .count();
    return count > 0;
  }

  Future<List<LikedItem>> getLikedItems() async {
    return await _isar.likedItems.where().findAll();
  }

  // Notification methods
  Future<void> toggleNotification({
    required int tmdbId,
    required String type,
    required String title,
    String? posterPath,
    DateTime? releaseDate,
    int? seasonNumber,
    int? episodeNumber,
    int? runtime,
    bool autoNotify = false,
  }) async {
    await _isar.writeTxn(() async {
      final existing = await _isar.notifiedItemModels
          .filter()
          .tmdbIdEqualTo(tmdbId)
          .typeEqualTo(type)
          .findFirst();

      if (existing != null) {
        if (!autoNotify) {
          await _isar.notifiedItemModels.delete(existing.isarId!);
        } else if (releaseDate != null) {
          final updated = NotifiedItemModel(
            tmdbId: tmdbId,
            type: type,
            title: title,
            posterPath: posterPath ?? existing.posterPath,
            releaseDate: releaseDate,
            seasonNumber: seasonNumber ?? existing.seasonNumber,
            episodeNumber: episodeNumber ?? existing.episodeNumber,
            runtime: runtime ?? existing.runtime,
            autoNotify: existing.autoNotify,
            lastRefreshedAt: existing.lastRefreshedAt,
          );
          updated.isarId = existing.isarId;
          await _isar.notifiedItemModels.put(updated);
        }
      } else {
        await _isar.notifiedItemModels.put(
          NotifiedItemModel(
            tmdbId: tmdbId,
            type: type,
            title: title,
            posterPath: posterPath,
            releaseDate: releaseDate,
            seasonNumber: seasonNumber,
            episodeNumber: episodeNumber,
            runtime: runtime,
            autoNotify: autoNotify,
          ),
        );
      }
    });
  }

  Future<void> updateNotificationDate(
    int tmdbId,
    String type,
    DateTime date, {
    int? seasonNumber,
    int? episodeNumber,
    int? runtime,
  }) async {
    await _isar.writeTxn(() async {
      final existing = await _isar.notifiedItemModels
          .filter()
          .tmdbIdEqualTo(tmdbId)
          .typeEqualTo(type)
          .findFirst();

      if (existing != null) {
        final updated = NotifiedItemModel(
          tmdbId: existing.tmdbId,
          type: existing.type,
          title: existing.title,
          posterPath: existing.posterPath,
          releaseDate: date,
          seasonNumber: seasonNumber ?? existing.seasonNumber,
          episodeNumber: episodeNumber ?? existing.episodeNumber,
          runtime: runtime ?? existing.runtime,
          autoNotify: existing.autoNotify,
          lastRefreshedAt: existing.lastRefreshedAt,
        );
        updated.isarId = existing.isarId;
        await _isar.notifiedItemModels.put(updated);
      }
    });
  }

  /// Sets the episode a notified entry points at, allowing a `null` release
  /// date so an announced-but-undated episode can be shown as "date TBA".
  ///
  /// Unlike [updateNotificationDate], passing `null` here clears the field
  /// instead of preserving the previous value.
  Future<void> setNotificationEpisode(
    int tmdbId,
    String type, {
    required int? seasonNumber,
    required int? episodeNumber,
    required DateTime? releaseDate,
    int? runtime,
  }) async {
    await _isar.writeTxn(() async {
      final existing = await _isar.notifiedItemModels
          .filter()
          .tmdbIdEqualTo(tmdbId)
          .typeEqualTo(type)
          .findFirst();

      if (existing != null) {
        final updated = NotifiedItemModel(
          tmdbId: existing.tmdbId,
          type: existing.type,
          title: existing.title,
          posterPath: existing.posterPath,
          releaseDate: releaseDate,
          seasonNumber: seasonNumber,
          episodeNumber: episodeNumber,
          runtime: runtime,
          autoNotify: existing.autoNotify,
          lastRefreshedAt: existing.lastRefreshedAt,
        );
        updated.isarId = existing.isarId;
        await _isar.notifiedItemModels.put(updated);
      }
    });
  }

  /// Rewrites the notified entry for [tmdbId]/[type] so it no longer points at a
  /// specific episode: the release date, season, episode and runtime are cleared
  /// (a `null` date otherwise cannot be stored through [updateNotificationDate]).
  ///
  /// Used when a series is caught up but has a new season planned, so the UI
  /// renders "Returning — new season planned" instead of a stale episode.
  Future<void> markNotificationAsReturning(int tmdbId, String type) async {
    await _isar.writeTxn(() async {
      final existing = await _isar.notifiedItemModels
          .filter()
          .tmdbIdEqualTo(tmdbId)
          .typeEqualTo(type)
          .findFirst();

      if (existing != null) {
        final updated = NotifiedItemModel(
          tmdbId: existing.tmdbId,
          type: existing.type,
          title: existing.title,
          posterPath: existing.posterPath,
          autoNotify: existing.autoNotify,
          lastRefreshedAt: existing.lastRefreshedAt,
        );
        updated.isarId = existing.isarId;
        await _isar.notifiedItemModels.put(updated);
      }
    });
  }

  /// Stamps when the notified entry for [tmdbId]/[type] was last refreshed from
  /// the network, driving the once-a-day refresh throttle.
  Future<void> markNotifiedRefreshed(
    int tmdbId,
    String type,
    DateTime at,
  ) async {
    await _isar.writeTxn(() async {
      final existing = await _isar.notifiedItemModels
          .filter()
          .tmdbIdEqualTo(tmdbId)
          .typeEqualTo(type)
          .findFirst();

      if (existing != null) {
        final updated = NotifiedItemModel(
          tmdbId: existing.tmdbId,
          type: existing.type,
          title: existing.title,
          posterPath: existing.posterPath,
          releaseDate: existing.releaseDate,
          seasonNumber: existing.seasonNumber,
          episodeNumber: existing.episodeNumber,
          runtime: existing.runtime,
          autoNotify: existing.autoNotify,
          lastRefreshedAt: at,
        );
        updated.isarId = existing.isarId;
        await _isar.notifiedItemModels.put(updated);
      }
    });
  }

  Future<NotifiedItemModel?> getNotifiedItem(int tmdbId, String type) async {
    return await _isar.notifiedItemModels
        .filter()
        .tmdbIdEqualTo(tmdbId)
        .typeEqualTo(type)
        .findFirst();
  }

  Future<bool> isNotified(int tmdbId, String type) async {
    final count = await _isar.notifiedItemModels
        .filter()
        .tmdbIdEqualTo(tmdbId)
        .typeEqualTo(type)
        .count();
    return count > 0;
  }

  // QuickAdd methods
  Future<List<QuickAddItemModel>> getQuickAddItems() async {
    return await _isar.quickAddItemModels
        .where()
        .sortByInsertedAtDesc()
        .findAll();
  }

  Future<void> addQuickAddItem(QuickAddItemModel item) async {
    await _isar.writeTxn(() async {
      // avoid duplicates for same tmdb/season/episode
      final existingCount = await _isar.quickAddItemModels
          .filter()
          .tmdbIdEqualTo(item.tmdbId)
          .seasonNumberEqualTo(item.seasonNumber)
          .episodeNumberEqualTo(item.episodeNumber)
          .count();
      if (existingCount == 0) {
        await _isar.quickAddItemModels.put(item);
      }
    });
  }

  Future<void> updateQuickAddItemRuntime(int isarId, int? runtime) async {
    await _isar.writeTxn(() async {
      final existing = await _isar.quickAddItemModels.get(isarId);
      if (existing != null) {
        final updated = QuickAddItemModel(
          tmdbId: existing.tmdbId,
          type: existing.type,
          seasonNumber: existing.seasonNumber,
          episodeNumber: existing.episodeNumber,
          insertedAt: existing.insertedAt,
          airDate: existing.airDate,
          title: existing.title,
          posterPath: existing.posterPath,
          runtime: runtime,
        );
        updated.isarId = existing.isarId;
        await _isar.quickAddItemModels.put(updated);
      }
    });
  }

  Future<void> removeQuickAddItemById(int isarId) async {
    await _isar.writeTxn(() async {
      await _isar.quickAddItemModels.delete(isarId);
    });
  }

  /// Removes the Quick Add queue entries of [tmdbId] of [type]; the series'
  /// opt-outs are never touched.
  Future<void> removeQuickAddItemsByTmdb(int tmdbId, String type) async {
    await _isar.writeTxn(() async {
      await _isar.quickAddItemModels
          .filter()
          .tmdbIdEqualTo(tmdbId)
          .typeEqualTo(type)
          .deleteAll();
    });
  }

  Future<void> clearQuickAddItems() async {
    await _isar.writeTxn(() async {
      await _isar.quickAddItemModels.clear();
    });
  }

  Future<void> removeQuickAddItemByTmdbSeasonEpisode(
    int tmdbId, {
    int? seasonNumber,
    int? episodeNumber,
  }) async {
    await _isar.writeTxn(() async {
      var query = _isar.quickAddItemModels.filter().tmdbIdEqualTo(tmdbId);
      if (seasonNumber != null) {
        query = query.seasonNumberEqualTo(seasonNumber);
      }
      if (episodeNumber != null) {
        query = query.episodeNumberEqualTo(episodeNumber);
      }
      await query.deleteAll();
    });
  }

  /// Removes the quick-add entries of [episodes], in one transaction.
  Future<void> removeQuickAddItemsForEpisodes(
    List<({int tmdbId, int seasonNumber, int episodeNumber})> episodes,
  ) async {
    if (episodes.isEmpty) return;
    await _isar.writeTxn(() async {
      for (final episode in episodes) {
        await _isar.quickAddItemModels
            .filter()
            .tmdbIdEqualTo(episode.tmdbId)
            .seasonNumberEqualTo(episode.seasonNumber)
            .episodeNumberEqualTo(episode.episodeNumber)
            .deleteAll();
      }
    });
  }

  // Opt-out methods
  Future<void> addOptOut(
    int tmdbId, {
    int? seasonNumber,
    int? episodeNumber,
  }) async {
    await _isar.writeTxn(() async {
      final existingQuery = _isar.quickAddOptOutModels.filter().tmdbIdEqualTo(
        tmdbId,
      );
      final existing = await (seasonNumber != null && episodeNumber != null
          ? existingQuery
                .and()
                .seasonNumberEqualTo(seasonNumber)
                .episodeNumberEqualTo(episodeNumber)
                .findFirst()
          : existingQuery.findFirst());

      if (existing == null) {
        await _isar.quickAddOptOutModels.put(
          QuickAddOptOutModel(
            tmdbId: tmdbId,
            seasonNumber: seasonNumber,
            episodeNumber: episodeNumber,
            optedOutAt: DateTime.now(),
          ),
        );
      }

      // remove only quick-add entries matching this streak (if provided) or the tmdbId+nulls
      var q = _isar.quickAddItemModels.filter().tmdbIdEqualTo(tmdbId);
      if (seasonNumber != null) q = q.seasonNumberEqualTo(seasonNumber);
      if (episodeNumber != null) q = q.episodeNumberEqualTo(episodeNumber);
      await q.deleteAll();
    });
  }

  Future<void> removeOptOut(
    int tmdbId, {
    int? seasonNumber,
    int? episodeNumber,
  }) async {
    await _isar.writeTxn(() async {
      var q = _isar.quickAddOptOutModels.filter().tmdbIdEqualTo(tmdbId);
      if (seasonNumber != null) q = q.and().seasonNumberEqualTo(seasonNumber);
      if (episodeNumber != null) {
        q = q.and().episodeNumberEqualTo(episodeNumber);
      }
      await q.deleteAll();
    });
  }

  /// Every opt-out of Quick Add, in no particular order.
  Future<List<QuickAddOptOutModel>> getOptOuts() async {
    return await _isar.quickAddOptOutModels.where().findAll();
  }

  /// Whether [tmdbId] (at the given episode, when set) is excluded from
  /// Quick Add: by an opt-out of that episode or of the whole series (empty
  /// season and episode).
  Future<bool> isOptedOut(
    int tmdbId, {
    int? seasonNumber,
    int? episodeNumber,
  }) async {
    final rows = await _isar.quickAddOptOutModels
        .filter()
        .tmdbIdEqualTo(tmdbId)
        .findAll();
    return rows.any(
      (o) =>
          (o.seasonNumber == null && o.episodeNumber == null) ||
          ((seasonNumber == null || o.seasonNumber == seasonNumber) &&
              (episodeNumber == null || o.episodeNumber == episodeNumber)),
    );
  }

  Future<List<NotifiedItemModel>> getNotifiedItems() async {
    return await _isar.notifiedItemModels.where().findAll();
  }

  Stream<void> watchNotifiedItems() {
    return _isar.notifiedItemModels.watchLazy();
  }

  Future<void> importLikedItems(
    List<LikedItem> items, {
    required ImportMode mode,
    void Function(double progress, String status)? onProgress,
  }) async {
    await _isar.writeTxn(() => _importLikedInTxn(items, mode, onProgress));
  }

  /// Must run inside a write transaction.
  Future<void> _importLikedInTxn(
    List<LikedItem> items,
    ImportMode mode,
    void Function(double progress, String status)? onProgress,
  ) => _importItemsInTxn(
    _isar.likedItems,
    items,
    mode: mode,
    uniqueKey: true,
    onProgress: onProgress,
    writeStatus: 'Importing likes...',
    mergeStatus: (i) => 'Processing like $i',
    exists: (item) => _isar.likedItems
        .filter()
        .tmdbIdEqualTo(item.tmdbId)
        .typeEqualTo(item.type)
        .findFirst()
        .then((e) => e != null),
  );

  Future<void> importNotifiedItems(
    List<NotifiedItemModel> items, {
    required ImportMode mode,
    void Function(double progress, String status)? onProgress,
  }) async {
    await _isar.writeTxn(() => _importNotifiedInTxn(items, mode, onProgress));
  }

  /// Must run inside a write transaction.
  Future<void> _importNotifiedInTxn(
    List<NotifiedItemModel> items,
    ImportMode mode,
    void Function(double progress, String status)? onProgress,
  ) => _importItemsInTxn(
    _isar.notifiedItemModels,
    items,
    mode: mode,
    uniqueKey: true,
    onProgress: onProgress,
    writeStatus: 'Importing notifications...',
    mergeStatus: (i) => 'Processing notification $i',
    exists: (item) => _isar.notifiedItemModels
        .filter()
        .tmdbIdEqualTo(item.tmdbId)
        .typeEqualTo(item.type)
        .findFirst()
        .then((e) => e != null),
  );

  Future<void> importListsData(
    Map<String, List<MediaListItem>> lists, {
    required ImportMode mode,
    void Function(double progress, String status)? onProgress,
  }) async {
    await _isar.writeTxn(() => _importListsInTxn(lists, mode, onProgress));
  }

  /// Must run inside a write transaction.
  Future<void> _importListsInTxn(
    Map<String, List<MediaListItem>> lists,
    ImportMode mode,
    void Function(double progress, String status)? onProgress,
  ) async {
    if (mode == ImportMode.replace) {
      await _isar.mediaListItems.where().deleteAll();
      await _isar.userLists.where().deleteAll();
    }

    int i = 0;
    for (final entry in lists.entries) {
      onProgress?.call(i / lists.length, 'Importing list ${i + 1}');
      await _createListInTxn(entry.key);
      for (final item in entry.value) {
        // _addToListInTxn avoids duplicates
        await _addToListInTxn(
          id: item.id,
          type: item.type,
          listName: entry.key,
          title: item.title,
        );
      }
      i++;
    }
  }

  Future<void> importQuickAddItems(
    List<QuickAddItemModel> items, {
    required ImportMode mode,
    void Function(double progress, String status)? onProgress,
  }) async {
    await _isar.writeTxn(() => _importQuickAddInTxn(items, mode, onProgress));
  }

  /// Must run inside a write transaction.
  Future<void> _importQuickAddInTxn(
    List<QuickAddItemModel> items,
    ImportMode mode,
    void Function(double progress, String status)? onProgress,
  ) => _importItemsInTxn(
    _isar.quickAddItemModels,
    items,
    mode: mode,
    onProgress: onProgress,
    writeStatus: 'Importing quick add...',
    mergeStatus: (i) => 'Processing quick add $i',
    exists: (item) => _isar.quickAddItemModels
        .filter()
        .tmdbIdEqualTo(item.tmdbId)
        .seasonNumberEqualTo(item.seasonNumber)
        .episodeNumberEqualTo(item.episodeNumber)
        .findFirst()
        .then((e) => e != null),
  );

  /// Shared replace / append / merge import into [collection]. Must run inside
  /// a write transaction.
  ///
  /// - [ImportMode.replace] clears the collection, then writes every item.
  /// - [ImportMode.append] writes every item. With [uniqueKey] (the collection
  ///   has a unique index on the key that [exists] checks) it writes only
  ///   items for which [exists] is `false`, keeping the existing rows
  ///   unchanged — consistent with books in append mode.
  /// - [ImportMode.merge] writes only items for which [exists] is `false`.
  ///   Items are checked one by one in the transaction, so duplicates within
  ///   [items] are also written once.
  ///
  /// [writeStatus] / [mergeStatus] (1-based index) label [onProgress] updates.
  Future<void> _importItemsInTxn<T>(
    IsarCollection<T> collection,
    List<T> items, {
    required ImportMode mode,
    required Future<bool> Function(T item) exists,
    bool uniqueKey = false,
    void Function(double progress, String status)? onProgress,
    String writeStatus = 'Importing...',
    String Function(int index)? mergeStatus,
  }) async {
    final total = items.length;

    if (mode == ImportMode.replace) {
      await collection.clear();
    }
    if (mode == ImportMode.replace ||
        (mode == ImportMode.append && !uniqueKey)) {
      for (int i = 0; i < total; i++) {
        onProgress?.call(i / total, writeStatus);
      }
      await collection.putAll(items);
      return;
    }

    for (int i = 0; i < total; i++) {
      final item = items[i];
      onProgress?.call(i / total, mergeStatus?.call(i + 1) ?? writeStatus);
      if (!await exists(item)) {
        await collection.put(item);
      }
    }
  }

  /// Imports every collection in a single write transaction, so a failure at
  /// any stage rolls back the whole import and leaves the database unchanged.
  ///
  /// Empty collections are skipped (they are not cleared in replace mode).
  Future<void> importAll({
    required ImportMode mode,
    List<SeenItemModel> seen = const [],
    List<LikedItem> likes = const [],
    List<NotifiedItemModel> notifications = const [],
    List<QuickAddItemModel> quickAdd = const [],
    Map<String, List<MediaListItem>> lists = const {},
    List<QuickAddOptOutModel> optOuts = const [],
    List<ManualMediaModel> manualMedia = const [],
    List<BookModel> books = const [],
    List<BookReadRecord> bookReads = const [],
  }) async {
    await _isar.writeTxn(() async {
      if (manualMedia.isNotEmpty) {
        await _importItemsInTxn(
          _isar.manualMediaModels,
          manualMedia,
          mode: mode,
          uniqueKey: true,
          writeStatus: 'Importing manual media...',
          exists: (m) => _isar.manualMediaModels
              .where()
              .localIdEqualTo(m.localId)
              .findFirst()
              .then((e) => e != null),
        );
      }
      if (seen.isNotEmpty) await _importSeenInTxn(seen, mode);
      if (likes.isNotEmpty) await _importLikedInTxn(likes, mode, null);
      if (notifications.isNotEmpty) {
        await _importNotifiedInTxn(notifications, mode, null);
      }
      if (quickAdd.isNotEmpty) await _importQuickAddInTxn(quickAdd, mode, null);
      if (lists.isNotEmpty) await _importListsInTxn(lists, mode, null);
      if (optOuts.isNotEmpty) await _importOptOutsInTxn(optOuts, mode);
      if (quickAdd.isNotEmpty || optOuts.isNotEmpty) {
        await _dropOptedOutQuickAddInTxn();
      }
      await BookLocalDataSource.importInTxn(
        _isar,
        mode: mode,
        books: books,
        reads: bookReads,
      );
    });
  }

  /// Rewrites the title, poster and genres copied into user rows (seen
  /// history, lists, likes, quick add) for one `(id, type)` media item, after
  /// a manual media item was edited.
  Future<void> syncMediaSnapshot(
    int id,
    String type, {
    required String title,
    String? posterPath,
    List<String>? genres,
  }) async {
    await _isar.writeTxn(() async {
      final seen = await _isar.seenItemModels
          .filter()
          .tmdbIdEqualTo(id)
          .typeEqualTo(type)
          .findAll();
      await _isar.seenItemModels.putAll([
        for (final s in seen)
          SeenItemModel(
            tmdbId: s.tmdbId,
            type: s.type,
            title: title,
            posterPath: posterPath,
            seenDate: s.seenDate,
            seasonNumber: s.seasonNumber,
            episodeNumber: s.episodeNumber,
            runtime: s.runtime,
            genres: genres,
          )..isarId = s.isarId,
      ]);
      final listed = await _isar.mediaListItems
          .filter()
          .idEqualTo(id)
          .typeEqualTo(type)
          .findAll();
      await _isar.mediaListItems.putAll([
        for (final l in listed)
          MediaListItem(
            id: l.id,
            type: l.type,
            title: title,
            listName: l.listName,
            position: l.position,
          )..isarId = l.isarId,
      ]);
      final liked = await _isar.likedItems
          .filter()
          .tmdbIdEqualTo(id)
          .typeEqualTo(type)
          .findAll();
      await _isar.likedItems.putAll([
        for (final l in liked)
          LikedItem(tmdbId: l.tmdbId, type: l.type, title: title)
            ..isarId = l.isarId,
      ]);
      final quickAdd = await _isar.quickAddItemModels
          .filter()
          .tmdbIdEqualTo(id)
          .typeEqualTo(type)
          .findAll();
      await _isar.quickAddItemModels.putAll([
        for (final q in quickAdd)
          QuickAddItemModel(
            isarId: q.isarId,
            tmdbId: q.tmdbId,
            type: q.type,
            seasonNumber: q.seasonNumber,
            episodeNumber: q.episodeNumber,
            insertedAt: q.insertedAt,
            airDate: q.airDate,
            title: title,
            posterPath: posterPath,
            runtime: q.runtime,
          ),
      ]);
    });
  }

  /// Removes all user references (seen history, lists, likes, notifications,
  /// quick add, opt-outs) for a single `(id, type)` media item.
  Future<void> deleteAllReferencesForMedia(int id, String type) async {
    await _isar.writeTxn(() async {
      await _isar.seenItemModels
          .filter()
          .tmdbIdEqualTo(id)
          .typeEqualTo(type)
          .deleteAll();
      await _isar.mediaListItems
          .filter()
          .idEqualTo(id)
          .typeEqualTo(type)
          .deleteAll();
      await _isar.likedItems
          .filter()
          .tmdbIdEqualTo(id)
          .typeEqualTo(type)
          .deleteAll();
      await _isar.notifiedItemModels
          .filter()
          .tmdbIdEqualTo(id)
          .typeEqualTo(type)
          .deleteAll();
      await _isar.quickAddItemModels
          .filter()
          .tmdbIdEqualTo(id)
          .typeEqualTo(type)
          .deleteAll();
      await _isar.quickAddOptOutModels.filter().tmdbIdEqualTo(id).deleteAll();
    });
  }

  /// Imports Quick Add opt-outs. Must run inside a write transaction.
  Future<void> _importOptOutsInTxn(
    List<QuickAddOptOutModel> optOuts,
    ImportMode mode,
  ) => _importItemsInTxn(
    _isar.quickAddOptOutModels,
    optOuts,
    mode: mode,
    writeStatus: 'Importing quick add opt-outs...',
    exists: (o) => _isar.quickAddOptOutModels
        .filter()
        .tmdbIdEqualTo(o.tmdbId)
        .seasonNumberEqualTo(o.seasonNumber)
        .episodeNumberEqualTo(o.episodeNumber)
        .findFirst()
        .then((e) => e != null),
  );

  /// Drops the queued episodes that an opt-out excludes (as [addOptOut]
  /// does), whether the opt-out was imported or already on the device: an
  /// imported archive cannot bring back a streak the user excluded. Must run
  /// inside a write transaction.
  Future<void> _dropOptedOutQuickAddInTxn() async {
    for (final o in await _isar.quickAddOptOutModels.where().findAll()) {
      var q = _isar.quickAddItemModels.filter().tmdbIdEqualTo(o.tmdbId);
      if (o.seasonNumber != null) q = q.seasonNumberEqualTo(o.seasonNumber);
      if (o.episodeNumber != null) q = q.episodeNumberEqualTo(o.episodeNumber);
      await q.deleteAll();
    }
  }

  Future<void> recordSwipeDecision(SwipeDecisionModel decision) async {
    await _isar.writeTxn(() async {
      await _isar.swipeDecisionModels.put(decision);
    });
  }

  Future<void> recordSwipeDecisions(List<SwipeDecisionModel> decisions) async {
    await _isar.writeTxn(() async {
      await _isar.swipeDecisionModels.putAll(decisions);
    });
  }

  Future<List<SwipeDecisionModel>> getSwipeDecisions() async {
    return await _isar.swipeDecisionModels
        .where()
        .sortByDecidedAtDesc()
        .findAll();
  }

  Future<Set<int>> getDecidedTmdbIds() async {
    final decisions = await _isar.swipeDecisionModels.where().findAll();
    return decisions.map((d) => d.tmdbId).toSet();
  }

  Future<SwipeDecisionModel?> undoLastSwipeDecision() async {
    return await _isar.writeTxn(() async {
      final latest = await _isar.swipeDecisionModels
          .where()
          .sortByDecidedAtDesc()
          .findFirst();
      if (latest != null && latest.isarId != null) {
        if (latest.collectionId != null) {
          final sagaDecisions = await _isar.swipeDecisionModels
              .filter()
              .collectionIdEqualTo(latest.collectionId)
              .findAll();
          for (final d in sagaDecisions) {
            if (d.isarId != null) {
              await _isar.swipeDecisionModels.delete(d.isarId!);
            }
          }
        } else {
          await _isar.swipeDecisionModels.delete(latest.isarId!);
        }
      }
      return latest;
    });
  }

  Future<void> clearAllSwipeDecisions() async {
    await _isar.writeTxn(() async {
      await _isar.swipeDecisionModels.clear();
    });
  }
}

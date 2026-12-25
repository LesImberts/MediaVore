import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mediavore/core/cache/cached_media.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/features/media_details/data/datasources/media_list_local_data_source.dart';
import 'package:mediavore/features/media_details/data/models/liked_item.dart';
import 'package:mediavore/features/media_details/data/models/media_list_item.dart';
import 'package:mediavore/features/media_details/data/models/notified_item_model.dart';
import 'package:mediavore/features/media_details/data/models/quick_add_item_model.dart';
import 'package:mediavore/features/media_details/data/models/seen_item_model.dart';
import 'package:mediavore/features/media_details/data/models/user_list.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';

void main() {
  late MediaListLocalDataSource dataSource;
  late Isar isar;
  late String tempPath;

  setUpAll(() async {
    await Isar.initializeIsarCore(download: true);
    tempPath = '${Directory.current.path}/test/tmp_media_list';
    if (!Directory(tempPath).existsSync()) {
      Directory(tempPath).createSync(recursive: true);
    }
  });

  setUp(() async {
    isar = await Isar.open(
      [
        MediaListItemSchema,
        UserListSchema,
        SeenItemModelSchema,
        CachedMediaSchema,
        CachedActorProfileSchema,
        CachedSeasonSchema,
        LikedItemSchema,
        NotifiedItemModelSchema,
        QuickAddItemModelSchema,
      ],
      directory: tempPath,
      name: 'test_media_list_db',
    );
    dataSource = MediaListLocalDataSource(isar);
  });

  tearDown(() async {
    await isar.close(deleteFromDisk: true);
  });

  group('MediaListLocalDataSource - Seen Items', () {
    final tSeenItem = SeenItemModel(
      tmdbId: 1,
      type: 'movie',
      title: 'Dune',
      seenDate: DateTime(2023, 10),
    );

    test('should mark an item as seen and retrieve it', () async {
      await dataSource.markAsSeen(tSeenItem);

      final seenItems = await dataSource.getAllSeenItems();
      expect(seenItems.length, 1);
      expect(seenItems.first.title, 'Dune');
    });

    test(
      'should allow multiple seen entries for the same item (Multi-viewing)',
      () async {
        final firstDate = DateTime(2023, 10);
        final secondDate = DateTime(2023, 10, 2);

        await dataSource.markAsSeen(
          SeenItemModel(
            tmdbId: 1,
            type: 'movie',
            title: 'Dune',
            seenDate: firstDate,
          ),
        );
        await dataSource.markAsSeen(
          SeenItemModel(
            tmdbId: 1,
            type: 'movie',
            title: 'Dune',
            seenDate: secondDate,
          ),
        );

        final seenItems = await dataSource.getAllSeenItems();

        expect(seenItems.length, 2);
        expect(seenItems[0].seenDate, secondDate); // Sorted DESC
        expect(seenItems[1].seenDate, firstDate);
      },
    );

    test(
      'should remove all seen items for a specific TMDB ID and type',
      () async {
        await dataSource.markAsSeen(tSeenItem);
        await dataSource.markAsSeen(
          SeenItemModel(
            tmdbId: 1,
            type: 'movie',
            title: 'Dune',
            seenDate: DateTime.now(),
          ),
        );

        await dataSource.removeFromSeen(1, 'movie');

        final seenItems = await dataSource.getAllSeenItems();
        expect(seenItems, isEmpty);
      },
    );

    test(
      'should update poster path for all entries of a specific item',
      () async {
        await dataSource.markAsSeen(
          SeenItemModel(
            tmdbId: 1,
            type: 'movie',
            title: 'A',
            seenDate: DateTime.now(),
          ),
        );
        await dataSource.markAsSeen(
          SeenItemModel(
            tmdbId: 1,
            type: 'movie',
            title: 'A',
            seenDate: DateTime.now(),
          ),
        );

        await dataSource.updatePosterPath(1, 'movie', '/new_path.jpg');

        final items = await dataSource.getAllSeenItems();
        expect(items[0].posterPath, '/new_path.jpg');
        expect(items[1].posterPath, '/new_path.jpg');
      },
    );

    test(
      'should keep runtime and genres when updatePosterPath fills the poster',
      () async {
        await dataSource.markAsSeen(
          SeenItemModel(
            tmdbId: 1,
            type: 'movie',
            title: 'A',
            seenDate: DateTime(2024, 5, 2),
            runtime: 110,
            genres: const ['Action'],
          ),
        );

        await dataSource.updatePosterPath(1, 'movie', '/new_path.jpg');

        final item = (await dataSource.getAllSeenItems()).single;
        expect(item.posterPath, '/new_path.jpg');
        expect(item.runtime, 110);
        expect(item.genres, ['Action']);
      },
    );
  });

  group('MediaListLocalDataSource - removing series viewings', () {
    final s1e1 = SeenItemModel(
      tmdbId: 7001,
      type: 'tv',
      title: 'Series',
      seenDate: DateTime.utc(2026, 10),
      seasonNumber: 1,
      episodeNumber: 1,
    );
    SeenItemModel s1e2(DateTime date) => SeenItemModel(
      tmdbId: 7001,
      type: 'tv',
      title: 'Series',
      seenDate: date,
      seasonNumber: 1,
      episodeNumber: 2,
    );
    final s2e1 = SeenItemModel(
      tmdbId: 7001,
      type: 'tv',
      title: 'Series',
      seenDate: DateTime.utc(2026, 10, 3),
      seasonNumber: 2,
      episodeNumber: 1,
    );
    final sameIdMovie = SeenItemModel(
      tmdbId: 7001,
      type: 'movie',
      title: 'Movie',
      seenDate: DateTime.utc(2026, 10, 4),
    );
    final otherSeries = SeenItemModel(
      tmdbId: 7002,
      type: 'tv',
      title: 'Other',
      seenDate: DateTime.utc(2026, 10, 5),
      seasonNumber: 1,
      episodeNumber: 1,
    );

    Future<void> seed() async {
      await dataSource.markAsSeen(s1e1);
      await dataSource.markAsSeen(s1e2(DateTime.utc(2026, 10, 2)));
      await dataSource.markAsSeen(s1e2(DateTime.utc(2026, 10, 2, 12)));
      await dataSource.markAsSeen(s2e1);
      await dataSource.markAsSeen(sameIdMovie);
      await dataSource.markAsSeen(otherSeries);
    }

    String seenKey(SeenItemModel e) =>
        '${e.type}:${e.tmdbId}:${e.seasonNumber ?? ''}:${e.episodeNumber ?? ''}';

    test('should remove every viewing of a series, keeping the movie with the '
        'same id and other series', () async {
      await seed();

      await dataSource.removeFromSeen(7001, 'tv');

      final remaining = await dataSource.getAllSeenItems();
      expect(remaining, hasLength(2));
      expect(
        remaining.map(seenKey),
        containsAll(['movie:7001::', 'tv:7002:1:1']),
      );
    });

    test('should remove both viewings of one episode only when a season and '
        'episode are given', () async {
      await seed();

      await dataSource.removeFromSeen(
        7001,
        'tv',
        seasonNumber: 1,
        episodeNumber: 2,
      );

      final remaining = await dataSource.getAllSeenItems();
      expect(remaining, hasLength(4));
      expect(
        remaining.map(seenKey),
        containsAll([
          'tv:7001:1:1',
          'tv:7001:2:1',
          'movie:7001::',
          'tv:7002:1:1',
        ]),
      );
    });

    test('should remove only the viewings of the given season', () async {
      await seed();

      await dataSource.removeFromSeen(7001, 'tv', seasonNumber: 1);

      final remaining = await dataSource.getAllSeenItems();
      expect(remaining, hasLength(3));
      expect(
        remaining.map(seenKey),
        containsAll(['tv:7001:2:1', 'movie:7001::', 'tv:7002:1:1']),
      );
    });

    test('should remove the Quick Add entries of one series only, keeping a '
        'movie with the same id and other series', () async {
      await dataSource.addQuickAddItem(
        QuickAddItemModel(
          tmdbId: 7001,
          type: 'tv',
          seasonNumber: 2,
          episodeNumber: 1,
          insertedAt: DateTime.utc(2026, 10, 3),
        ),
      );
      await dataSource.addQuickAddItem(
        QuickAddItemModel(
          tmdbId: 7001,
          type: 'movie',
          insertedAt: DateTime.utc(2026, 10, 4),
        ),
      );
      await dataSource.addQuickAddItem(
        QuickAddItemModel(
          tmdbId: 7002,
          type: 'tv',
          seasonNumber: 1,
          episodeNumber: 2,
          insertedAt: DateTime.utc(2026, 10, 5),
        ),
      );

      await dataSource.removeQuickAddItemsByTmdb(7001, 'tv');

      final remaining = await isar.quickAddItemModels.where().findAll();
      expect(
        remaining.map((e) => '${e.type}:${e.tmdbId}'),
        containsAll(['movie:7001', 'tv:7002']),
      );
      expect(
        remaining.where((e) => e.tmdbId == 7001 && e.type == 'tv'),
        isEmpty,
      );
    });
  });

  group('MediaListLocalDataSource - Lists', () {
    test('should create, list and delete user lists', () async {
      await dataSource.createList('Custom List');

      var lists = await dataSource.getAllListNames();
      expect(lists, contains('Custom List'));
      expect(lists, contains('watchlist')); // Watchlist always exists

      await dataSource.deleteList('Custom List');
      lists = await dataSource.getAllListNames();
      expect(lists, isNot(contains('Custom List')));
    });

    test('should add to list and prevent position gaps on deletion', () async {
      await dataSource.addToList(
        id: 1,
        type: 'movie',
        listName: 'watchlist',
        title: 'A',
      );
      await dataSource.addToList(
        id: 2,
        type: 'movie',
        listName: 'watchlist',
        title: 'B',
      );
      await dataSource.addToList(
        id: 3,
        type: 'movie',
        listName: 'watchlist',
        title: 'C',
      );

      final itemsBeforeDelete = await dataSource.getListItems('watchlist');
      expect(itemsBeforeDelete.map((e) => e.position).toList(), [0, 1, 2]);

      // Remove middle item
      await dataSource.removeFromList(2, 'movie', 'watchlist');

      // Add a new item
      await dataSource.addToList(
        id: 4,
        type: 'movie',
        listName: 'watchlist',
        title: 'D',
      );

      final itemsAfterAdd = await dataSource.getListItems('watchlist');
      // Positions should be preserved for existing items, and D appended to max + 1
      expect(itemsAfterAdd.map((e) => e.position).toList(), [0, 2, 3]);
      expect(itemsAfterAdd.map((e) => e.title).toList(), ['A', 'C', 'D']);
    });

    test('should add to list and update position', () async {
      await dataSource.addToList(
        id: 1,
        type: 'movie',
        listName: 'watchlist',
        title: 'A',
      );
      await dataSource.addToList(
        id: 2,
        type: 'movie',
        listName: 'watchlist',
        title: 'B',
      );

      final items = await dataSource.getListItems('watchlist');
      expect(items[0].title, 'A');
      expect(items[0].position, 0);
      expect(items[1].title, 'B');
      expect(items[1].position, 1);
    });

    test('should update list order', () async {
      await dataSource.addToList(
        id: 1,
        type: 'movie',
        listName: 'watchlist',
        title: 'A',
      );
      await dataSource.addToList(
        id: 2,
        type: 'movie',
        listName: 'watchlist',
        title: 'B',
      );

      await dataSource.updateListOrder('watchlist', ['2:movie', '1:movie']);

      final items = await dataSource.getListItems('watchlist');
      expect(items[0].id, 2);
      expect(items[1].id, 1);
    });

    test(
      'should add all items to list atomically without duplicates in order',
      () async {
        await dataSource.addToList(
          id: 1,
          type: 'movie',
          listName: 'watchlist',
          title: 'Film 1',
        );

        final toAdd = [
          const MediaItem(
            id: 1, // already in list, should not duplicate
            title: 'Film 1',
            overview: '',
            releaseDate: '2010-01-01',
          ),
          const MediaItem(
            id: 2,
            title: 'Film 2',
            overview: '',
            releaseDate: '2012-01-01',
          ),
          const MediaItem(
            id: 3,
            title: 'Film 3',
            overview: '',
            releaseDate: '2015-01-01',
          ),
        ];

        await dataSource.addAllToList(items: toAdd, listName: 'watchlist');

        final items = await dataSource.getListItems('watchlist');
        expect(items.length, 3);
        expect(items[0].id, 1);
        expect(items[0].position, 0);
        expect(items[1].id, 2);
        expect(items[1].position, 1);
        expect(items[2].id, 3);
        expect(items[2].position, 2);
      },
    );
  });

  group('MediaListLocalDataSource - Likes', () {
    test('should toggle like status', () async {
      expect(await dataSource.isLiked(1, 'movie'), isFalse);

      await dataSource.toggleLike(tmdbId: 1, type: 'movie', title: 'Dune');
      expect(await dataSource.isLiked(1, 'movie'), isTrue);

      await dataSource.toggleLike(tmdbId: 1, type: 'movie', title: 'Dune');
      expect(await dataSource.isLiked(1, 'movie'), isFalse);
    });

    test('should retrieve all liked items', () async {
      await dataSource.toggleLike(tmdbId: 1, type: 'movie', title: 'A');
      await dataSource.toggleLike(tmdbId: 2, type: 'movie', title: 'B');

      final liked = await dataSource.getLikedItems();
      expect(liked.length, 2);
    });
  });

  group('MediaListLocalDataSource - Notifications', () {
    test('should toggle notification', () async {
      expect(await dataSource.isNotified(1, 'movie'), isFalse);

      await dataSource.toggleNotification(tmdbId: 1, type: 'movie', title: 'A');
      expect(await dataSource.isNotified(1, 'movie'), isTrue);

      await dataSource.toggleNotification(tmdbId: 1, type: 'movie', title: 'A');
      expect(await dataSource.isNotified(1, 'movie'), isFalse);
    });

    test('should update notification date', () async {
      final initialDate = DateTime(2023, 10);
      final newDate = DateTime(2023, 10, 2);

      await dataSource.toggleNotification(
        tmdbId: 1,
        type: 'movie',
        title: 'A',
        releaseDate: initialDate,
      );
      await dataSource.updateNotificationDate(1, 'movie', newDate);

      final notified = await dataSource.getNotifiedItems();
      expect(notified.first.releaseDate, newDate);
    });

    test(
      'autoNotify should update release date if item already exists',
      () async {
        final initialDate = DateTime(2023, 10);
        final newDate = DateTime(2023, 10, 2);

        await dataSource.toggleNotification(
          tmdbId: 1,
          type: 'movie',
          title: 'A',
          releaseDate: initialDate,
        );
        // Call again with autoNotify=true
        await dataSource.toggleNotification(
          tmdbId: 1,
          type: 'movie',
          title: 'A',
          releaseDate: newDate,
          autoNotify: true,
        );

        final notified = await dataSource.getNotifiedItems();
        expect(notified.first.releaseDate, newDate);
        expect(notified.length, 1); // Should not have been deleted
      },
    );

    test('should persist runtime on toggleNotification', () async {
      await dataSource.toggleNotification(
        tmdbId: 1,
        type: 'movie',
        title: 'A',
        runtime: 135,
      );

      final notified = await dataSource.getNotifiedItems();
      expect(notified.length, 1);
      expect(notified.first.runtime, 135);
    });

    test(
      'should update runtime via updateNotificationDate and preserve it when null',
      () async {
        await dataSource.toggleNotification(
          tmdbId: 1,
          type: 'movie',
          title: 'A',
          runtime: 135,
        );

        await dataSource.updateNotificationDate(
          1,
          'movie',
          DateTime(2023, 10, 2),
          runtime: 90,
        );
        var notified = await dataSource.getNotifiedItems();
        expect(notified.first.runtime, 90);

        // Omitting runtime preserves the existing value (runtime ?? existing.runtime)
        await dataSource.updateNotificationDate(
          1,
          'movie',
          DateTime(2023, 10, 3),
        );
        notified = await dataSource.getNotifiedItems();
        expect(notified.first.runtime, 90);
      },
    );

    test('should stamp and preserve lastRefreshedAt', () async {
      await dataSource.toggleNotification(
        tmdbId: 1,
        type: 'tv',
        title: 'Show',
        releaseDate: DateTime(2024),
      );

      final stamp = DateTime(2024, 6);
      await dataSource.markNotifiedRefreshed(1, 'tv', stamp);

      await dataSource.updateNotificationDate(1, 'tv', DateTime(2024, 2, 2));

      final notified = await dataSource.getNotifiedItem(1, 'tv');
      expect(notified, isNotNull);
      expect(notified!.lastRefreshedAt, stamp);
      expect(notified.releaseDate, DateTime(2024, 2, 2));
    });

    test('should clear episode info via markNotificationAsReturning', () async {
      await dataSource.toggleNotification(
        tmdbId: 1,
        type: 'tv',
        title: 'Show',
        posterPath: '/p.jpg',
        releaseDate: DateTime(2024),
        seasonNumber: 2,
        episodeNumber: 3,
        runtime: 40,
        autoNotify: true,
      );

      await dataSource.markNotificationAsReturning(1, 'tv');

      final notified = await dataSource.getNotifiedItem(1, 'tv');
      expect(notified, isNotNull);
      expect(notified!.releaseDate, isNull);
      expect(notified.seasonNumber, isNull);
      expect(notified.episodeNumber, isNull);
      expect(notified.runtime, isNull);
      expect(notified.posterPath, '/p.jpg');
      expect(notified.autoNotify, isTrue);
    });

    test(
      'should store an undated episode via setNotificationEpisode',
      () async {
        await dataSource.toggleNotification(
          tmdbId: 1,
          type: 'tv',
          title: 'Show',
          releaseDate: DateTime(2024),
          seasonNumber: 1,
          episodeNumber: 1,
        );

        await dataSource.setNotificationEpisode(
          1,
          'tv',
          seasonNumber: 5,
          episodeNumber: 1,
          releaseDate: null,
        );

        final notified = await dataSource.getNotifiedItem(1, 'tv');
        expect(notified!.seasonNumber, 5);
        expect(notified.episodeNumber, 1);
        expect(notified.releaseDate, isNull);
      },
    );
  });

  group('MediaListLocalDataSource - Import modes', () {
    LikedItem like(int id) =>
        LikedItem(tmdbId: id, type: 'movie', title: 'M$id');
    SeenItemModel seenAt(int id, DateTime date) =>
        SeenItemModel(tmdbId: id, type: 'movie', title: 'M$id', seenDate: date);

    test('should clear existing items in replace mode', () async {
      await dataSource.importLikedItems([like(1)], mode: ImportMode.append);

      await dataSource.importLikedItems([
        like(2),
        like(3),
      ], mode: ImportMode.replace);

      final ids = (await dataSource.getLikedItems()).map((e) => e.tmdbId);
      expect(ids, unorderedEquals([2, 3]));
    });

    test('should only add missing items in merge mode', () async {
      await dataSource.importLikedItems([like(1)], mode: ImportMode.append);
      final progress = <String>[];

      await dataSource.importLikedItems(
        [like(1), like(2), like(2)],
        mode: ImportMode.merge,
        onProgress: (_, status) => progress.add(status),
      );

      final ids = (await dataSource.getLikedItems()).map((e) => e.tmdbId);
      expect(ids, unorderedEquals([1, 2]));
      expect(progress, [
        'Processing like 1',
        'Processing like 2',
        'Processing like 3',
      ]);
    });

    test('should merge seen entries within one second as duplicates', () async {
      final date = DateTime(2024, 1, 1, 20);
      await dataSource.importSeenItems([
        seenAt(1, date),
      ], mode: ImportMode.append);

      await dataSource.importSeenItems([
        seenAt(1, date.add(const Duration(milliseconds: 500))),
        seenAt(1, date.add(const Duration(days: 1))),
      ], mode: ImportMode.merge);

      expect(await dataSource.getAllSeenItems(), hasLength(2));
    });

    test('should keep duplicates in append mode for seen entries', () async {
      final date = DateTime(2024, 1, 1, 20);
      final items = [seenAt(1, date)];
      await dataSource.importSeenItems(items, mode: ImportMode.append);

      await dataSource.importSeenItems([
        seenAt(1, date),
      ], mode: ImportMode.append);

      expect(await dataSource.getAllSeenItems(), hasLength(2));
    });
  });

  group('MediaListLocalDataSource - moveItems', () {
    const movie1 = MediaItem(
      id: 1,
      title: 'Alpha',
      overview: '',
      releaseDate: '2020',
    );
    const movie2 = MediaItem(
      id: 2,
      title: 'Beta',
      overview: '',
      releaseDate: '2021',
    );
    const movie3 = MediaItem(
      id: 3,
      title: 'Gamma',
      overview: '',
      releaseDate: '2022',
    );

    test(
      'should atomically move items to target end in order and remove from source',
      () async {
        await dataSource.addAllToList(
          items: [movie1, movie2],
          listName: 'source',
        );
        await dataSource.addAllToList(items: [movie3], listName: 'target');

        await dataSource.moveItems(
          items: [movie1, movie2],
          fromList: 'source',
          toList: 'target',
        );

        expect(await dataSource.getListEntries('source'), isEmpty);
        expect(await dataSource.getListEntries('target'), [
          '3:movie',
          '1:movie',
          '2:movie',
        ]);
      },
    );

    test(
      'should skip duplicates in target while still removing from source',
      () async {
        await dataSource.addAllToList(
          items: [movie1, movie2],
          listName: 'source',
        );
        await dataSource.addAllToList(items: [movie1], listName: 'target');

        await dataSource.moveItems(
          items: [movie1, movie2],
          fromList: 'source',
          toList: 'target',
        );

        expect(await dataSource.getListEntries('source'), isEmpty);
        expect(await dataSource.getListEntries('target'), [
          '1:movie',
          '2:movie',
        ]);
      },
    );

    test(
      'should be a no-op when items is empty or lists are identical',
      () async {
        await dataSource.addAllToList(items: [movie1], listName: 'source');

        await dataSource.moveItems(
          items: const [],
          fromList: 'source',
          toList: 'target',
        );
        await dataSource.moveItems(
          items: [movie1],
          fromList: 'source',
          toList: 'source',
        );

        expect(await dataSource.getListEntries('source'), ['1:movie']);
        expect(await dataSource.getListEntries('target'), isEmpty);
      },
    );
  });

  group('MediaListLocalDataSource - syncMediaSnapshot', () {
    test(
      'should rewrite the copied title, poster and genres of one item',
      () async {
        await dataSource.markAsSeen(
          SeenItemModel(
            tmdbId: -1,
            type: 'tv',
            title: 'Old',
            posterPath: 'manual_posters/old.jpg',
            seenDate: DateTime.utc(2026, 11, 1),
            seasonNumber: 1,
            episodeNumber: 2,
            runtime: 20,
            genres: ['Drama'],
          ),
        );
        await dataSource.addToList(
          id: -1,
          type: 'tv',
          listName: 'watchlist',
          title: 'Old',
        );
        await dataSource.toggleLike(tmdbId: -1, type: 'tv', title: 'Old');
        await dataSource.addQuickAddItem(
          QuickAddItemModel(
            tmdbId: -1,
            type: 'tv',
            seasonNumber: 1,
            episodeNumber: 3,
            insertedAt: DateTime.utc(2026, 11, 2),
            title: 'Old',
          ),
        );
        // Another item with the same title must not change.
        await dataSource.addToList(
          id: 42,
          type: 'tv',
          listName: 'watchlist',
          title: 'Old',
        );

        await dataSource.syncMediaSnapshot(
          -1,
          'tv',
          title: 'New',
          posterPath: 'manual_posters/new.jpg',
          genres: ['Comedy'],
        );

        final seen = (await dataSource.getAllSeenItems()).single;
        expect(seen.title, 'New');
        expect(seen.posterPath, 'manual_posters/new.jpg');
        expect(seen.genres, ['Comedy']);
        expect(seen.episodeNumber, 2);
        expect(seen.runtime, 20);
        final listed = await dataSource.getListItems('watchlist');
        expect({for (final l in listed) l.id: l.title}, {-1: 'New', 42: 'Old'});
        expect((await dataSource.getLikedItems()).single.title, 'New');
        final quickAdd = await isar.quickAddItemModels.where().findAll();
        expect(quickAdd.single.title, 'New');
        expect(quickAdd.single.episodeNumber, 3);
      },
    );
  });
}

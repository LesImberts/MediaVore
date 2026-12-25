import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mediavore/features/media_details/data/datasources/media_list_local_data_source.dart';
import 'package:mediavore/features/media_details/data/models/liked_item.dart';
import 'package:mediavore/features/media_details/data/models/media_list_item.dart';
import 'package:mediavore/features/media_details/data/models/notified_item_model.dart';
import 'package:mediavore/features/media_details/data/models/quick_add_item_model.dart';
import 'package:mediavore/features/media_details/data/models/quick_add_opt_out_model.dart';
import 'package:mediavore/features/media_details/data/models/seen_item_model.dart';
import 'package:mediavore/features/media_details/data/models/swipe_decision_model.dart';
import 'package:mediavore/features/media_details/data/models/user_list.dart';

void main() {
  late MediaListLocalDataSource dataSource;
  late Isar isar;
  late String tempPath;

  setUpAll(() async {
    await Isar.initializeIsarCore(download: true);
    tempPath = '${Directory.current.path}/test/tmp_swipe_decisions';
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
        LikedItemSchema,
        NotifiedItemModelSchema,
        QuickAddItemModelSchema,
        QuickAddOptOutModelSchema,
        SwipeDecisionModelSchema,
      ],
      directory: tempPath,
      name: 'test_swipe_decisions_db',
    );
    dataSource = MediaListLocalDataSource(isar);
  });

  tearDown(() async {
    await isar.close(deleteFromDisk: true);
  });

  test(
    'recordSwipeDecision persists a movie and a series decision with its type',
    () async {
      final movie = SwipeDecisionModel(
        tmdbId: 101,
        title: 'Inception',
        decision: 'added',
        decidedAt: DateTime.now(),
        targetList: 'watchlist',
      );
      final series = SwipeDecisionModel(
        tmdbId: 102,
        title: 'Severance',
        mediaType: 'tv',
        decision: 'added',
        decidedAt: DateTime.now(),
        targetList: 'watchlist',
      );

      await dataSource.recordSwipeDecision(movie);
      await dataSource.recordSwipeDecision(series);

      final decisions = await dataSource.getSwipeDecisions();
      expect(decisions.map((d) => d.tmdbId), containsAll([101, 102]));
      final movieDecision = decisions.singleWhere((d) => d.tmdbId == 101);
      final seriesDecision = decisions.singleWhere((d) => d.tmdbId == 102);
      expect(movieDecision.mediaType, 'movie');
      expect(seriesDecision.mediaType, 'tv');
      expect(movieDecision.title, 'Inception');
      expect(movieDecision.decision, 'added');
    },
  );

  test(
    'recordSwipeDecisions persists batch and undoLastSwipeDecision rolls back saga',
    () async {
      final now = DateTime.now();
      final d1 = SwipeDecisionModel(
        tmdbId: 201,
        title: 'Saga Part 1',
        decision: 'added',
        decidedAt: now,
        collectionId: 999,
        collectionName: 'Epic Saga',
        targetList: 'watchlist',
      );
      final d2 = SwipeDecisionModel(
        tmdbId: 202,
        title: 'Saga Part 2',
        decision: 'added',
        decidedAt: now,
        collectionId: 999,
        collectionName: 'Epic Saga',
        targetList: 'watchlist',
      );

      await dataSource.recordSwipeDecisions([d1, d2]);

      var decisions = await dataSource.getSwipeDecisions();
      expect(decisions.map((d) => d.tmdbId).toSet(), {201, 202});

      // Undo saga
      final undone = await dataSource.undoLastSwipeDecision();
      expect(undone, isNotNull);
      expect(undone!.collectionId, 999);

      decisions = await dataSource.getSwipeDecisions();
      expect(decisions, isEmpty);
    },
  );

  test('clearAllSwipeDecisions clears all stored decisions', () async {
    await dataSource.recordSwipeDecision(
      SwipeDecisionModel(
        tmdbId: 301,
        title: 'Movie 301',
        decision: 'discarded',
        decidedAt: DateTime.now(),
      ),
    );

    expect((await dataSource.getSwipeDecisions()).isNotEmpty, true);

    await dataSource.clearAllSwipeDecisions();
    expect((await dataSource.getSwipeDecisions()).isEmpty, true);
  });

  group('hasUserData', () {
    test(
      'should be false on a fresh database with only the watchlist',
      () async {
        await isar.writeTxn(
          () => isar.userLists.put(UserList(name: 'watchlist')),
        );

        expect(dataSource.hasUserData(), isFalse);
      },
    );

    test('should be true when only swipe decisions exist', () async {
      await dataSource.recordSwipeDecision(
        SwipeDecisionModel(
          tmdbId: 1,
          title: 'Dune',
          decision: 'skipped',
          decidedAt: DateTime(2026),
        ),
      );

      expect(dataSource.hasUserData(), isTrue);
    });

    test('should be true when a custom list exists, even empty', () async {
      await dataSource.createList('Favourites');

      expect(dataSource.hasUserData(), isTrue);
    });

    test('should be true when an item is in the watchlist', () async {
      await dataSource.addToList(
        id: 1,
        type: 'movie',
        listName: 'watchlist',
        title: 'Dune',
      );

      expect(dataSource.hasUserData(), isTrue);
    });
  });
}

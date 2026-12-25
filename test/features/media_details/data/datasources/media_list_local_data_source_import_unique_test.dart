import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mediavore/core/domain/entities/manual_media.dart';
import 'package:mediavore/features/media_details/data/datasources/media_list_local_data_source.dart';
import 'package:mediavore/features/media_details/data/models/liked_item.dart';
import 'package:mediavore/features/media_details/data/models/manual_media_model.dart';
import 'package:mediavore/features/media_details/data/models/media_list_item.dart';
import 'package:mediavore/features/media_details/data/models/notified_item_model.dart';
import 'package:mediavore/features/media_details/data/models/quick_add_item_model.dart';
import 'package:mediavore/features/media_details/data/models/quick_add_opt_out_model.dart';
import 'package:mediavore/features/media_details/data/models/seen_item_model.dart';
import 'package:mediavore/features/media_details/data/models/user_list.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';

ManualMediaModel _manual(int localId, String title) => ManualMediaModel(
  localId: localId,
  kind: ManualMediaKind.movie,
  title: title,
  createdAt: DateTime.utc(2025),
  updatedAt: DateTime.utc(2025),
);

void main() {
  late Isar isar;
  late MediaListLocalDataSource local;
  late String tempPath;

  setUpAll(() async {
    await Isar.initializeIsarCore(download: true);
    tempPath = '${Directory.current.path}/test/tmp_datasource_import_unique';
    Directory(tempPath).createSync(recursive: true);
  });

  tearDownAll(() {
    final dir = Directory(tempPath);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  setUp(() async {
    isar = await Isar.open(
      [
        QuickAddItemModelSchema,
        QuickAddOptOutModelSchema,
        MediaListItemSchema,
        UserListSchema,
        SeenItemModelSchema,
        LikedItemSchema,
        NotifiedItemModelSchema,
        ManualMediaModelSchema,
      ],
      directory: tempPath,
      name: 'unique_${DateTime.now().microsecondsSinceEpoch}',
    );
    local = MediaListLocalDataSource(isar);
  });

  tearDown(() async {
    await isar.close(deleteFromDisk: true);
  });

  Future<List<(int, String)>> manualRows() async => [
    for (final m in await isar.manualMediaModels.where().findAll())
      (m.localId, m.title),
  ]..sort((a, b) => a.$1.compareTo(b.$1));

  group('importAll append over existing unique rows (#616)', () {
    test('should keep an existing manual media row and add the new ones '
        'when mode is append', () async {
      await isar.writeTxn(() => isar.manualMediaModels.put(_manual(1, 'Mine')));

      await local.importAll(
        mode: ImportMode.append,
        manualMedia: [_manual(1, 'From backup'), _manual(2, 'New')],
      );

      expect(await manualRows(), [(1, 'Mine'), (2, 'New')]);
    });

    test('should write a manual media row only once when the backup holds '
        'it twice', () async {
      await local.importAll(
        mode: ImportMode.append,
        manualMedia: [_manual(3, 'Dup'), _manual(3, 'Dup')],
      );

      expect(await manualRows(), [(3, 'Dup')]);
    });

    test(
      'should keep the existing like unchanged when mode is append',
      () async {
        await local.toggleLike(tmdbId: 2, type: 'movie', title: 'Local title');

        await local.importAll(
          mode: ImportMode.append,
          likes: [
            LikedItem(tmdbId: 2, type: 'movie', title: 'Backup title'),
            LikedItem(tmdbId: 2, type: 'tv', title: 'Same id, other type'),
          ],
        );

        final likes = [
          for (final l in await local.getLikedItems())
            (l.tmdbId, l.type, l.title),
        ]..sort((a, b) => a.$2.compareTo(b.$2));
        expect(likes, [
          (2, 'movie', 'Local title'),
          (2, 'tv', 'Same id, other type'),
        ]);
      },
    );

    test('should leave the database unchanged when a unique row clashes in '
        'replace mode', () async {
      await local.toggleLike(tmdbId: 9, type: 'movie', title: 'Kept');

      // Replace still writes every row: a duplicate within the backup is a
      // real error and the single transaction rolls everything back.
      await expectLater(
        local.importAll(
          mode: ImportMode.replace,
          seen: [
            SeenItemModel(
              tmdbId: 10,
              type: 'movie',
              title: 'Seen',
              seenDate: DateTime.utc(2025),
            ),
          ],
          likes: [
            LikedItem(tmdbId: 20, type: 'movie', title: 'Dup'),
            LikedItem(tmdbId: 20, type: 'movie', title: 'Dup'),
          ],
        ),
        throwsA(isA<IsarError>()),
      );

      expect((await local.getLikedItems()).map((l) => l.tmdbId), [9]);
      expect(await local.getAllSeenItems(), isEmpty);
    });
  });
}

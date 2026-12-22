import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mediavore/core/cache/cached_media.dart';
import 'package:mediavore/core/cache/media_cache.dart';
import 'package:mediavore/core/domain/entities/manual_media.dart';
import 'package:mediavore/core/utils/export_import_serializer.dart';
import 'package:mediavore/features/achievements/data/models/achievement_model.dart';
import 'package:mediavore/features/media_details/data/datasources/manual_media_local_data_source.dart';
import 'package:mediavore/features/media_details/data/datasources/media_list_local_data_source.dart';
import 'package:mediavore/features/media_details/data/models/liked_item.dart';
import 'package:mediavore/features/media_details/data/models/manual_media_model.dart';
import 'package:mediavore/features/media_details/data/models/media_list_item.dart';
import 'package:mediavore/features/media_details/data/models/notified_item_model.dart';
import 'package:mediavore/features/media_details/data/models/quick_add_item_model.dart';
import 'package:mediavore/features/media_details/data/models/quick_add_opt_out_model.dart';
import 'package:mediavore/features/media_details/data/models/seen_item_model.dart';
import 'package:mediavore/features/media_details/data/models/swipe_decision_model.dart';
import 'package:mediavore/features/media_details/data/models/user_list.dart';
import 'package:mediavore/features/search/data/datasources/media_remote_data_source.dart';
import 'package:mediavore/features/search/data/services/import_export_service.dart';
import 'package:mediavore/features/search/data/services/media_details_service.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockRemote extends Mock implements MediaRemoteDataSource {}

void main() {
  group('ExportEnvelope manualMedia', () {
    test(
      'should round-trip manual media and omit local poster paths',
      () async {
        final now = DateTime.utc(2026, 11, 28, 12);
        final envelope = ExportEnvelope(
          version: 1,
          exportedAt: now,
          manualMedia: [
            ManualMediaModel(
              localId: -1,
              kind: ManualMediaKind.video,
              title: 'Local Video',
              posterPath: '/data/user/0/app/manual_posters/p.jpg',
              runtime: 12,
              genres: ['Documentary'],
              originCountries: ['FR'],
              sourceUrl: 'https://example.com/v',
              createdAt: now,
              updatedAt: now,
            ),
            ManualMediaModel(
              localId: -2,
              kind: ManualMediaKind.tv,
              title: 'Web Series',
              posterPath: 'https://example.com/poster.jpg',
              seasons: [4, 6],
              createdAt: now,
              updatedAt: now,
            ),
          ],
          seen: [
            SeenItemModel(
              tmdbId: -1,
              type: 'movie',
              title: 'Local Video',
              seenDate: now,
              runtime: 12,
            ),
          ],
          likes: [LikedItem(tmdbId: -1, type: 'movie', title: 'Local Video')],
          lists: {
            'watchlist': [
              MediaListItem(id: -2, type: 'tv', title: 'Web Series'),
            ],
          },
        );

        final bytes = envelope.toZipBytes();
        final decoded = ExportEnvelope.fromZipBytes(bytes);

        expect(decoded.warnings, isEmpty);
        expect(decoded.manualMedia.length, 2);
        expect(decoded.manualMedia[0].localId, -1);
        expect(decoded.manualMedia[0].posterPath, isNull);
        expect(
          decoded.manualMedia[1].posterPath,
          'https://example.com/poster.jpg',
        );
        expect(decoded.manualMedia[1].seasons, [4, 6]);
        expect(decoded.seen.single.tmdbId, -1);
        expect(decoded.likes.single.tmdbId, -1);
        expect(decoded.lists['watchlist']?.single.id, -2);
      },
    );

    test(
      'should round-trip video series episodes through the archive',
      () async {
        final now = DateTime.utc(2026, 11, 28, 12);
        final envelope = ExportEnvelope(
          version: 1,
          exportedAt: now,
          manualMedia: [
            ManualMediaModel(
              localId: -7,
              kind: ManualMediaKind.videoSeries,
              title: 'Playlist',
              seasons: const [2],
              sourceUrl: 'https://example.com/playlist',
              createdAt: now,
              updatedAt: now,
              episodes: [
                ManualEpisodeModel(
                  episodeNumber: 2,
                  sourceUrl: 'https://a.b/2',
                  runtime: 10,
                ),
                ManualEpisodeModel(
                  episodeNumber: 1,
                  title: 'First "episode"',
                  sourceUrl: 'https://a.b/1',
                  runtime: 8,
                  releaseDate: '2024-01-01',
                  thumbnailUrl: 'https://a.b/t1.jpg',
                ),
              ],
            ),
          ],
        );

        final decoded = ExportEnvelope.fromZipBytes(envelope.toZipBytes());

        expect(decoded.warnings, isEmpty);
        final series = decoded.manualMedia.single;
        expect(series.kind, ManualMediaKind.videoSeries);
        expect(series.episodes, hasLength(2));
        // Episode rows are read back sorted by episode number.
        final first = series.episodes![0];
        expect(first.episodeNumber, 1);
        expect(first.title, 'First "episode"');
        expect(first.sourceUrl, 'https://a.b/1');
        expect(first.runtime, 8);
        expect(first.releaseDate, '2024-01-01');
        expect(first.thumbnailUrl, 'https://a.b/t1.jpg');
        expect(series.episodes![1].episodeNumber, 2);
        expect(series.episodes![1].title, isNull);
        expect(series.episodes![1].runtime, 10);
      },
    );

    test('should omit manualepisodes.csv when no series has episodes', () {
      final now = DateTime.utc(2026, 11, 28);
      final bytes = ExportEnvelope(
        version: 1,
        exportedAt: now,
        manualMedia: [
          ManualMediaModel(
            localId: -1,
            kind: ManualMediaKind.movie,
            title: 'A Film',
            createdAt: now,
            updatedAt: now,
          ),
        ],
      ).toZipBytes();

      final archive = ZipDecoder().decodeBytes(bytes);
      expect(archive.findFile('manualmedia.csv'), isNotNull);
      expect(archive.findFile('manualepisodes.csv'), isNull);
    });
  });

  group('ExportEnvelope manualEpisodes validation', () {
    List<int> zipText(Map<String, String> files) {
      final archive = Archive();
      files.forEach(
        (name, data) =>
            archive.addFile(ArchiveFile(name, data.length, utf8.encode(data))),
      );
      return ZipEncoder().encode(archive);
    }

    List<int> archiveWith({required String mediaCsv, String? episodesCsv}) {
      return zipText({
        'meta.csv': 'version,exportedAt,source\n1,2026-01-01T00:00:00Z,\n',
        'manualmedia.csv': mediaCsv,
        if (episodesCsv != null) 'manualepisodes.csv': episodesCsv,
      });
    }

    const mediaCsv =
        'localId,kind,title,originalTitle,overview,releaseDate,runtime,'
        'seasons,posterPath,genres,originCountries,sourceUrl,sourceProvider,'
        'createdAt,updatedAt\n'
        '-1,videoSeries,Playlist,,,,,,{},,,https://example.com/playlist,,'
        '2026-01-01T00:00:00Z,2026-01-01T00:00:00Z\n';

    test('should attach episode rows to their series sorted by number', () {
      final env = ExportEnvelope.fromZipBytes(
        archiveWith(
          mediaCsv: mediaCsv,
          episodesCsv:
              'localId,episodeNumber,title,sourceUrl,runtime,releaseDate,'
              'thumbnailUrl\n'
              '-1,2,Second,https://a.b/2,10,,https://a.b/t2.jpg\n'
              '-1,1,First,https://a.b/1,8,2024-01-01,https://a.b/t1.jpg\n',
        ),
      );

      expect(env.warnings, isEmpty);
      final episodes = env.manualMedia.single.episodes!;
      expect(episodes.map((e) => e.episodeNumber), [1, 2]);
      expect(episodes.first.title, 'First');
      expect(episodes.first.sourceUrl, 'https://a.b/1');
      expect(episodes.first.runtime, 8);
      expect(episodes.first.releaseDate, '2024-01-01');
      expect(episodes.first.thumbnailUrl, 'https://a.b/t1.jpg');
      expect(episodes.last.title, 'Second');
    });

    test(
      'should skip orphan rows and invalid episode numbers with a warning',
      () {
        final env = ExportEnvelope.fromZipBytes(
          archiveWith(
            mediaCsv: mediaCsv,
            episodesCsv:
                'localId,episodeNumber,title,sourceUrl,runtime,releaseDate,'
                'thumbnailUrl\n'
                '-1,1,First,https://a.b/1,,,, \n'
                '-99,1,Orphan,https://a.b/orphan,,,\n'
                '-1,0,Zero,https://a.b/0,,,\n'
                '-1,,No Number,https://a.b/none,,,\n',
          ),
        );

        final episodes = env.manualMedia.single.episodes!;
        expect(episodes, hasLength(1));
        expect(episodes.single.title, 'First');
        expect(env.warnings, hasLength(3));
        expect(
          env.warnings.first,
          contains('no manual media with localId -99'),
        );
      },
    );

    test('should not create a series row for episodes alone', () {
      final env = ExportEnvelope.fromZipBytes(
        archiveWith(
          mediaCsv:
              'localId,kind,title,originalTitle,overview,releaseDate,runtime,'
              'seasons,posterPath,genres,originCountries,sourceUrl,'
              'sourceProvider,createdAt,updatedAt\n',
          episodesCsv:
              'localId,episodeNumber,title,sourceUrl,runtime,releaseDate,'
              'thumbnailUrl\n'
              '-1,1,Orphan,https://a.b/1,,,\n',
        ),
      );

      expect(env.manualMedia, isEmpty);
      expect(env.warnings.single, contains('no manual media with localId -1'));
    });
  });

  group('ExportEnvelope manualMedia legacy import', () {
    test(
      'should import v1.4.x archive without manualmedia.csv without errors',
      () {
        final legacy = ExportEnvelope(
          version: 1,
          exportedAt: DateTime.utc(2025),
          seen: [
            SeenItemModel(
              tmdbId: 550,
              type: 'movie',
              title: 'Fight Club',
              seenDate: DateTime.utc(2025),
            ),
          ],
        );
        final decoded = ExportEnvelope.fromZipBytes(legacy.toZipBytes());
        expect(decoded.warnings, isEmpty);
        expect(decoded.manualMedia, isEmpty);
        expect(decoded.seen.single.tmdbId, 550);
      },
    );
  });

  group('ImportExportService manualMedia ID reassignment', () {
    const dirPath = 'test/tmp_export_manual';
    late Isar isar;
    late ManualMediaLocalDataSource manualDs;
    late MediaListLocalDataSource localDs;
    late ImportExportService service;
    late _MockRemote remote;

    setUpAll(() async {
      await Isar.initializeIsarCore(download: true);
    });

    setUp(() async {
      final dir = Directory(dirPath);
      if (dir.existsSync()) dir.deleteSync(recursive: true);
      dir.createSync(recursive: true);
      isar = await Isar.open([
        UserListSchema,
        MediaListItemSchema,
        SeenItemModelSchema,
        LikedItemSchema,
        NotifiedItemModelSchema,
        QuickAddItemModelSchema,
        QuickAddOptOutModelSchema,
        SwipeDecisionModelSchema,
        CachedMediaSchema,
        CachedActorProfileSchema,
        CachedSeasonSchema,
        AchievementModelSchema,
        ManualMediaModelSchema,
      ], directory: dirPath);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      manualDs = ManualMediaLocalDataSource(isar, prefs);
      localDs = MediaListLocalDataSource(isar);
      remote = _MockRemote();
      final cache = MediaCache(isar);
      final details = MediaDetailsService(
        remoteDataSource: remote,
        cache: cache,
        manualMediaDataSource: manualDs,
      );
      service = ImportExportService(
        localDataSource: localDs,
        details: details,
        manualMediaDataSource: manualDs,
      );
    });

    tearDown(() async {
      await isar.close(deleteFromDisk: true);
      final dir = Directory(dirPath);
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    test(
      'should reassign colliding negative IDs on append import and update references',
      () async {
        final existing = await manualDs.createManualMedia(
          kind: ManualMediaKind.movie,
          title: 'Existing Local',
        );
        expect(existing.localId, -1);

        final now = DateTime.utc(2026, 11, 28);
        final archiveBytes = ExportEnvelope(
          version: 1,
          exportedAt: now,
          manualMedia: [
            ManualMediaModel(
              localId: -1,
              kind: ManualMediaKind.video,
              title: 'Imported Video',
              createdAt: now,
              updatedAt: now,
            ),
          ],
          seen: [
            SeenItemModel(
              tmdbId: -1,
              type: 'movie',
              title: 'Imported Video',
              seenDate: now,
            ),
          ],
          likes: [
            LikedItem(tmdbId: -1, type: 'movie', title: 'Imported Video'),
          ],
          lists: {
            'watchlist': [
              MediaListItem(id: -1, type: 'movie', title: 'Imported Video'),
            ],
          },
        ).toZipBytes();

        await service.importAllData(archiveBytes);

        final allManual = await manualDs.getAll();
        expect(allManual.length, 2);
        final imported = allManual.firstWhere(
          (m) => m.title == 'Imported Video',
        );
        expect(imported.localId, -2);

        final seen = await localDs.getAllSeenItems();
        expect(seen.single.tmdbId, -2);

        final likes = await localDs.getLikedItems();
        expect(likes.single.tmdbId, -2);

        final watchlist = await localDs.getListItems('watchlist');
        expect(watchlist.single.id, -2);

        verifyZeroInteractions(remote);
      },
    );

    test(
      'should not give a remapped item the id of a file row kept as is',
      () async {
        // Local [-1] (counter -2); file [-2, -1]: -2 is kept, -1 collides and
        // must not be remapped onto -2.
        await manualDs.createManualMedia(
          kind: ManualMediaKind.movie,
          title: 'Existing Local',
        );
        final now = DateTime.utc(2026, 11, 28);
        final archiveBytes = ExportEnvelope(
          version: 1,
          exportedAt: now,
          manualMedia: [
            ManualMediaModel(
              localId: -2,
              kind: ManualMediaKind.movie,
              title: 'File Two',
              createdAt: now,
              updatedAt: now,
            ),
            ManualMediaModel(
              localId: -1,
              kind: ManualMediaKind.movie,
              title: 'File One',
              createdAt: now,
              updatedAt: now,
            ),
          ],
          seen: [
            SeenItemModel(
              tmdbId: -1,
              type: 'movie',
              title: 'File One',
              seenDate: now,
            ),
          ],
        ).toZipBytes();

        await service.importAllData(archiveBytes);

        final all = await manualDs.getAll();
        expect(all.map((m) => m.title).toSet(), {
          'Existing Local',
          'File Two',
          'File One',
        });
        expect(all.map((m) => m.localId).toSet().length, 3);
        final fileOne = all.firstWhere((m) => m.title == 'File One');
        final fileTwo = all.firstWhere((m) => m.title == 'File Two');
        expect(fileTwo.localId, -2);
        expect(fileOne.localId, isNot(anyOf(-1, -2)));
        final seen = await localDs.getAllSeenItems();
        expect(seen.single.tmdbId, fileOne.localId);
      },
    );

    test('should keep episodes when remapping a colliding localId on append '
        'import', () async {
      await manualDs.createManualMedia(
        kind: ManualMediaKind.movie,
        title: 'Existing Local',
      );
      final now = DateTime.utc(2026, 11, 28);
      final archiveBytes = ExportEnvelope(
        version: 1,
        exportedAt: now,
        manualMedia: [
          ManualMediaModel(
            localId: -1,
            kind: ManualMediaKind.videoSeries,
            title: 'Imported Playlist',
            seasons: const [2],
            createdAt: now,
            updatedAt: now,
            episodes: [
              ManualEpisodeModel(
                episodeNumber: 1,
                title: 'First',
                sourceUrl: 'https://a.b/1',
              ),
              ManualEpisodeModel(episodeNumber: 2, sourceUrl: 'https://a.b/2'),
            ],
          ),
        ],
      ).toZipBytes();

      await service.importAllData(archiveBytes);

      final imported = (await manualDs.getAll()).firstWhere(
        (m) => m.title == 'Imported Playlist',
      );
      expect(imported.localId, isNot(-1));
      expect(imported.kind, ManualMediaKind.videoSeries);
      expect(imported.episodes, hasLength(2));
      expect(imported.episodes![0].episodeNumber, 1);
      expect(imported.episodes![0].title, 'First');
      expect(imported.episodes![0].sourceUrl, 'https://a.b/1');
      expect(imported.episodes![1].sourceUrl, 'https://a.b/2');
      verifyZeroInteractions(remote);
    });

    test(
      'should not duplicate manual media when re-importing its own export',
      () async {
        final created = await manualDs.createManualMedia(
          kind: ManualMediaKind.videoSeries,
          title: 'Mine',
          seasons: const [2],
          episodes: const [
            ManualEpisode(episodeNumber: 1, sourceUrl: 'https://a.b/1'),
          ],
        );
        await localDs.markAsSeen(
          SeenItemModel(
            tmdbId: created.localId,
            type: 'movie',
            title: 'Mine',
            seenDate: DateTime.utc(2026, 11, 29),
          ),
        );
        final bytes = await service.exportAllData();

        await service.importAllData(bytes, mode: ImportMode.merge);
        final merged = (await manualDs.getAll()).single;
        expect(merged.localId, created.localId);
        expect(merged.episodes?.single.sourceUrl, 'https://a.b/1');
        expect(
          (await localDs.getAllSeenItems()).single.tmdbId,
          created.localId,
        );

        // Append keeps the item single too (seen rows are appended, as for
        // TMDB titles).
        await service.importAllData(bytes);
        expect((await manualDs.getAll()).single.localId, created.localId);
        final seen = await localDs.getAllSeenItems();
        expect(seen.map((s) => s.tmdbId), everyElement(created.localId));
      },
    );

    test('should not duplicate a manual media item already present when '
        're-importing its own backup in append mode (#616)', () async {
      final created = await manualDs.createManualMedia(
        kind: ManualMediaKind.movie,
        title: 'Mine',
      );
      await localDs.markAsSeen(
        SeenItemModel(
          tmdbId: created.localId,
          type: 'movie',
          title: 'Mine',
          seenDate: DateTime.utc(2026, 11, 29),
        ),
      );
      final bytes = await service.exportAllData();

      // Append is the default mode; the already-present manual row (same
      // localId, same createdAt) must not be written twice.
      await service.importAllData(bytes);

      // The already-present row (same localId, same createdAt) is not
      // written again: no duplicate, and its seen reference is appended.
      final all = await manualDs.getAll();
      expect(all.map((m) => m.localId), [created.localId]);
      final seen = await localDs.getAllSeenItems();
      expect(seen.map((s) => s.tmdbId), everyElement(created.localId));
    });
  });
}

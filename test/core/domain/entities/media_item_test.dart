import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';

void main() {
  group('MediaItem.fromJson', () {
    test('should parse runtime from episode_run_time for TV series', () {
      final item = MediaItem.fromJson({
        'id': 1,
        'name': 'Breaking Bad',
        'media_type': 'tv',
        'overview': '',
        'first_air_date': '2008-01-20',
        'episode_run_time': [47, 50],
      });

      expect(item.mediaType, MediaType.tv);
      expect(item.runtime, 47);
    });

    test('should prefer movie runtime over episode_run_time', () {
      final item = MediaItem.fromJson({
        'id': 2,
        'title': 'Inception',
        'media_type': 'movie',
        'overview': '',
        'release_date': '2010-07-16',
        'runtime': 148,
        'episode_run_time': [60],
      });

      expect(item.runtime, 148);
    });

    test('should leave runtime null when neither field is present', () {
      final item = MediaItem.fromJson({
        'id': 3,
        'title': 'Some Movie',
        'media_type': 'movie',
        'overview': '',
        'release_date': '2010-07-16',
      });

      expect(item.runtime, isNull);
    });

    test('should leave runtime null for an empty episode_run_time list', () {
      final item = MediaItem.fromJson({
        'id': 4,
        'name': 'Some Show',
        'media_type': 'tv',
        'overview': '',
        'first_air_date': '2010-07-16',
        'episode_run_time': <int>[],
      });

      expect(item.runtime, isNull);
    });

    test('should parse origin_country when non-empty', () {
      final item = MediaItem.fromJson({
        'id': 5,
        'title': 'Test Movie',
        'media_type': 'movie',
        'origin_country': ['US', 'CA'],
      });

      expect(item.originCountries, ['US', 'CA']);
    });

    test(
      'should fallback to production_countries when origin_country is empty',
      () {
        final item = MediaItem.fromJson({
          'id': 6,
          'title': 'French Movie',
          'media_type': 'movie',
          'origin_country': <dynamic>[],
          'production_countries': [
            {'iso_3166_1': 'FR', 'name': 'France'},
            {'iso_3166_1': 'BE', 'name': 'Belgium'},
          ],
        });

        expect(item.originCountries, ['FR', 'BE']);
      },
    );

    test(
      'should return empty list when both origin_country and production_countries are empty',
      () {
        final item = MediaItem.fromJson({
          'id': 7,
          'title': 'No Country Movie',
          'media_type': 'movie',
          'origin_country': <dynamic>[],
          'production_countries': <dynamic>[],
        });

        expect(item.originCountries, isEmpty);
        expect(item.originCountries, isNotNull);
      },
    );

    test('should return null when country fields are absent (pre-v1.3.0)', () {
      final item = MediaItem.fromJson({
        'id': 8,
        'title': 'Old Cached Movie',
        'media_type': 'movie',
      });

      expect(item.originCountries, isNull);
    });
  });

  group('MediaItem.isComplete', () {
    test('should return true when all metadata fields are present', () {
      const completeItem = MediaItem(
        id: 1,
        title: 'Complete',
        overview: '',
        releaseDate: '2023-01-01',
        originCountries: ['FR'],
        voteCount: 42,
        originalLanguage: 'fr',
      );

      expect(completeItem.isComplete, isTrue);
    });

    test(
      'should return true when originCountries is empty list and voteCount is 0',
      () {
        const completeItem = MediaItem(
          id: 1,
          title: 'Complete with zero/empty',
          overview: '',
          releaseDate: '2023-01-01',
          originCountries: [],
          voteCount: 0,
          originalLanguage: 'xx',
        );

        expect(completeItem.isComplete, isTrue);
      },
    );

    test('should return false if originCountries is null', () {
      const item = MediaItem(
        id: 1,
        title: 'Missing origin',
        overview: '',
        releaseDate: '2023-01-01',
        voteCount: 10,
        originalLanguage: 'en',
      );

      expect(item.isComplete, isFalse);
    });

    test('should return false if voteCount is null', () {
      const item = MediaItem(
        id: 1,
        title: 'Missing votes',
        overview: '',
        releaseDate: '2023-01-01',
        originCountries: ['US'],
        originalLanguage: 'en',
      );

      expect(item.isComplete, isFalse);
    });

    test('should return false if originalLanguage is null', () {
      const item = MediaItem(
        id: 1,
        title: 'Missing language',
        overview: '',
        releaseDate: '2023-01-01',
        originCountries: ['US'],
        voteCount: 10,
      );

      expect(item.isComplete, isFalse);
    });
  });

  group('MediaItem.hasFullDetails', () {
    test('should be true when status is set (a details payload)', () {
      const item = MediaItem(
        id: 1,
        title: 'Show',
        overview: '',
        releaseDate: '2020-01-01',
        mediaType: MediaType.tv,
        status: 'Ended',
      );

      expect(item.hasFullDetails, isTrue);
    });

    test('should be false without status, even when isComplete is true', () {
      // A real TMDB list row (/similar, /search, /trending) carries these
      // fields yet has no seasons: it must not count as "full".
      const row = MediaItem(
        id: 1,
        title: 'Show',
        overview: '',
        releaseDate: '2020-01-01',
        mediaType: MediaType.tv,
        originCountries: ['US'],
        voteCount: 100,
        originalLanguage: 'en',
      );

      expect(row.hasFullDetails, isFalse);
      expect(row.isComplete, isTrue);
    });

    test('should be false when status is null', () {
      const item = MediaItem(
        id: 1,
        title: 'Film',
        overview: '',
        releaseDate: '',
      );

      expect(item.hasFullDetails, isFalse);
    });
  });

  group('MediaItem.withMissingFieldsFrom', () {
    const full = MediaItem(
      id: 1,
      title: 'Show',
      originalTitle: 'Original',
      posterPath: '/p.jpg',
      overview: 'Full synopsis.',
      releaseDate: '2020-01-01',
      mediaType: MediaType.tv,
      numberOfSeasons: 2,
      numberOfEpisodes: 20,
      status: 'Ended',
      genres: ['Drama'],
      genreIds: [18],
      voteAverage: 8.1,
      voteCount: 800,
      originCountries: ['US'],
      originalLanguage: 'en',
      runtime: 45,
      seasons: [TVSeason(id: 1, seasonNumber: 1, episodeCount: 10)],
      nextEpisodeAirDate: '2026-01-01',
      nextEpisodeNumber: 1,
      nextSeasonNumber: 3,
      lastEpisodeAirDate: '2025-12-01',
      lastEpisodeNumber: 10,
      lastSeasonNumber: 2,
      collectionId: 5,
      collectionName: 'Saga',
    );

    const partialLeft = MediaItem(
      id: 1,
      title: 'Show',
      overview: '',
      releaseDate: '',
      mediaType: MediaType.tv,
      voteAverage: 8.5,
    );

    test('should fill every missing field from the older item', () {
      final merged = partialLeft.withMissingFieldsFrom(full);

      expect(merged.originalTitle, 'Original');
      expect(merged.posterPath, '/p.jpg');
      expect(merged.overview, 'Full synopsis.');
      expect(merged.releaseDate, '2020-01-01');
      expect(merged.numberOfSeasons, 2);
      expect(merged.numberOfEpisodes, 20);
      expect(merged.status, 'Ended');
      expect(merged.genres, ['Drama']);
      expect(merged.genreIds, [18]);
      expect(merged.voteCount, 800);
      expect(merged.originCountries, ['US']);
      expect(merged.originalLanguage, 'en');
      expect(merged.runtime, 45);
      expect(merged.seasons, [
        const TVSeason(id: 1, seasonNumber: 1, episodeCount: 10),
      ]);
      expect(merged.nextEpisodeAirDate, '2026-01-01');
      expect(merged.nextEpisodeNumber, 1);
      expect(merged.nextSeasonNumber, 3);
      expect(merged.lastEpisodeAirDate, '2025-12-01');
      expect(merged.lastEpisodeNumber, 10);
      expect(merged.lastSeasonNumber, 2);
      expect(merged.collectionId, 5);
      expect(merged.collectionName, 'Saga');
      // The caller's own non-null fields win.
      expect(merged.voteAverage, 8.5);
      expect(merged.id, 1);
      expect(merged.title, 'Show');
      expect(merged.mediaType, MediaType.tv);
    });

    test('should keep non-null fields of this over the older item', () {
      const newer = MediaItem(
        id: 1,
        title: 'Show',
        overview: 'Newer synopsis.',
        releaseDate: '2021-01-01',
        mediaType: MediaType.tv,
        status: 'Returning Series',
        numberOfEpisodes: 22,
        seasons: [TVSeason(id: 2, seasonNumber: 2, episodeCount: 12)],
      );

      final merged = newer.withMissingFieldsFrom(full);

      expect(merged.overview, 'Newer synopsis.');
      expect(merged.releaseDate, '2021-01-01');
      expect(merged.status, 'Returning Series');
      expect(merged.numberOfEpisodes, 22);
      expect(merged.seasons, [
        const TVSeason(id: 2, seasonNumber: 2, episodeCount: 12),
      ]);
      // Fields the newer item leaves null still come from the older one.
      expect(merged.originalTitle, 'Original');
      expect(merged.numberOfSeasons, 2);
      expect(merged.collectionId, 5);
    });

    test('should require the same id and media type', () {
      const base = MediaItem(
        id: 1,
        title: 'Show',
        overview: '',
        releaseDate: '',
        mediaType: MediaType.tv,
      );

      expect(
        () => base.withMissingFieldsFrom(
          const MediaItem(
            id: 2,
            title: 'Show',
            overview: '',
            releaseDate: '',
            mediaType: MediaType.tv,
          ),
        ),
        throwsAssertionError,
      );
      expect(
        () => base.withMissingFieldsFrom(
          const MediaItem(
            id: 1,
            title: 'Show',
            overview: '',
            releaseDate: '',
            // Defaults to MediaType.movie, unlike [base]'s tv.
          ),
        ),
        throwsAssertionError,
      );
    });
  });

  group('originalTitle', () {
    test('should read original_title for a movie', () {
      final item = MediaItem.fromJson({
        'id': 1,
        'title': 'Spirited Away',
        'original_title': '千と千尋の神隠し',
        'media_type': 'movie',
      });

      expect(item.originalTitle, '千と千尋の神隠し');
    });

    test('should read original_name for a series', () {
      final item = MediaItem.fromJson({
        'id': 2,
        'name': 'Money Heist',
        'original_name': 'La casa de papel',
        'media_type': 'tv',
      });

      expect(item.originalTitle, 'La casa de papel');
    });

    test('should survive a toJson / fromJson round trip', () {
      const item = MediaItem(
        id: 3,
        title: 'Dark',
        originalTitle: 'Dunkel',
        overview: '',
        releaseDate: '2017-12-01',
        mediaType: MediaType.tv,
      );

      final restored = MediaItem.fromJson(item.toJson());

      expect(restored.originalTitle, 'Dunkel');
      expect(restored, item);
    });

    test('should stay null when TMDB does not report it', () {
      final item = MediaItem.fromJson({'id': 4, 'title': 'Untitled'});

      expect(item.originalTitle, isNull);
      expect(MediaItem.fromJson(item.toJson()).originalTitle, isNull);
    });
  });

  group('belongs_to_collection', () {
    test('should parse belongs_to_collection from json', () {
      final item = MediaItem.fromJson({
        'id': 124198,
        'title': 'Mad Max: Fury Road',
        'media_type': 'movie',
        'overview': '',
        'release_date': '2015-05-15',
        'belongs_to_collection': {'id': 8945, 'name': 'Mad Max Collection'},
      });

      expect(item.collectionId, 8945);
      expect(item.collectionName, 'Mad Max Collection');
    });

    test('should survive a toJson / fromJson round trip for collection', () {
      const item = MediaItem(
        id: 124198,
        title: 'Mad Max: Fury Road',
        overview: '',
        releaseDate: '2015-05-15',
        collectionId: 8945,
        collectionName: 'Mad Max Collection',
      );

      final json = item.toJson();
      expect(json['belongs_to_collection'], {
        'id': 8945,
        'name': 'Mad Max Collection',
      });

      final restored = MediaItem.fromJson(json);
      expect(restored.collectionId, 8945);
      expect(restored.collectionName, 'Mad Max Collection');
      expect(restored, item);
    });

    test(
      'should serialize null belongs_to_collection when item has no collection',
      () {
        const item = MediaItem(
          id: 1,
          title: 'Standalone Film',
          overview: '',
          releaseDate: '2020-01-01',
        );

        final json = item.toJson();
        expect(json['belongs_to_collection'], isNull);

        final restored = MediaItem.fromJson(json);
        expect(restored.collectionId, isNull);
        expect(restored.collectionName, isNull);
      },
    );
  });
}

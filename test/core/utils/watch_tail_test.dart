import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/utils/watch_tail.dart';
import 'package:mediavore/features/media_details/data/models/seen_item_model.dart';

SeenItemModel seen(int season, int episode, {DateTime? date, int tmdbId = 1}) {
  return SeenItemModel(
    tmdbId: tmdbId,
    type: 'tv',
    title: 'Show',
    seenDate: date ?? DateTime(2024),
    seasonNumber: season,
    episodeNumber: episode,
  );
}

EpisodeRef ep(int season, int episode, {DateTime? airDate, int? runtime}) {
  return EpisodeRef(
    seasonNumber: season,
    episodeNumber: episode,
    airDate: airDate,
    runtime: runtime,
  );
}

void main() {
  group('findLatestTail', () {
    test('should return null when there are no episode entries', () {
      expect(findLatestTail(const []), isNull);
    });

    test('should scope tail to seenSince when provided', () {
      final items = [
        seen(1, 1, date: DateTime(2024)),
        seen(1, 2, date: DateTime(2024, 1, 2)),
      ];
      final rewatchStart = DateTime(2025);
      expect(findLatestTail(items, seenSince: rewatchStart), isNull);

      final rewatchedItems = [...items, seen(1, 1, date: DateTime(2025, 1, 2))];
      final tail = findLatestTail(rewatchedItems, seenSince: rewatchStart);
      expect(tail, isNotNull);
      expect(tail!.seasonNumber, 1);
      expect(tail.episodeNumber, 1);
    });

    test('should ignore entries without season/episode info', () {
      final items = [
        SeenItemModel(
          tmdbId: 1,
          type: 'tv',
          title: 'Show',
          seenDate: DateTime(2024, 5),
        ),
      ];

      expect(findLatestTail(items), isNull);
    });

    test('should pick the entry with the greatest seenDate', () {
      final items = [
        seen(1, 1, date: DateTime(2024)),
        seen(3, 4, date: DateTime(2024, 6)),
        seen(2, 1, date: DateTime(2024, 3)),
      ];

      final tail = findLatestTail(items);

      expect(tail, isNotNull);
      expect(tail!.seasonNumber, 3);
      expect(tail.episodeNumber, 4);
    });

    test('should break ties by higher season then higher episode', () {
      final date = DateTime(2024, 2, 2);
      final items = [
        seen(2, 3, date: date),
        seen(3, 1, date: date),
        seen(2, 4, date: date),
      ];

      final tail = findLatestTail(items);

      expect(tail!.seasonNumber, 3);
      expect(tail.episodeNumber, 1);
    });

    test('should follow the furthest position, not the latest date', () {
      // Marking an older episode later (a rewatch) must not pull the tail back.
      final items = [
        seen(1, 1, date: DateTime(2024, 6)),
        seen(2, 1, date: DateTime(2024)),
      ];

      final tail = findLatestTail(items);

      expect(tail!.seasonNumber, 2);
      expect(tail.episodeNumber, 1);
    });

    test('should keep the most recent rewatch for the same episode', () {
      final items = [
        seen(2, 3, date: DateTime(2024)),
        seen(2, 3, date: DateTime(2024, 5)),
      ];

      final tail = findLatestTail(items);

      expect(tail!.seasonNumber, 2);
      expect(tail.episodeNumber, 3);
      expect(tail.seenDate, DateTime(2024, 5));
    });
  });

  group('findNextEpisodeAfterTail', () {
    final tail = WatchTail(
      seasonNumber: 4,
      episodeNumber: 5,
      seenDate: DateTime(2024, 6),
    );

    test('should return the next episode in the same season', () {
      final next = findNextEpisodeAfterTail(
        tail: tail,
        episodes: [
          ep(4, 5, airDate: DateTime(2024, 5)),
          ep(4, 6, airDate: DateTime(2024, 6, 8), runtime: 42),
        ],
        seenEpisodeKeys: const {},
      );

      expect(next, isNotNull);
      expect(next!.seasonNumber, 4);
      expect(next.episodeNumber, 6);
      expect(next.runtime, 42);
    });

    test('should anchor to the tail streak, not an earlier unseen gap', () {
      // Bug scenario: user watched S1E1 then jumped to S4E5. Releases must point
      // at S4E6, never back at S1E2.
      final next = findNextEpisodeAfterTail(
        tail: tail,
        episodes: [
          ep(1, 1, airDate: DateTime(2015)),
          ep(1, 2, airDate: DateTime(2015, 1, 8)),
          ep(4, 6, airDate: DateTime(2024, 6, 8)),
        ],
        seenEpisodeKeys: const {},
      );

      expect(next!.seasonNumber, 4);
      expect(next.episodeNumber, 6);
    });

    test('should move to the next season when the current one is finished', () {
      final next = findNextEpisodeAfterTail(
        tail: tail,
        episodes: [
          ep(4, 5, airDate: DateTime(2024, 5)),
          ep(5, 1, airDate: DateTime(2024, 9)),
        ],
        seenEpisodeKeys: const {},
      );

      expect(next!.seasonNumber, 5);
      expect(next.episodeNumber, 1);
    });

    test('should skip season 0 specials', () {
      final next = findNextEpisodeAfterTail(
        tail: tail,
        episodes: [
          ep(0, 1, airDate: DateTime(2024, 6, 2)),
          ep(4, 6, airDate: DateTime(2024, 6, 8)),
        ],
        seenEpisodeKeys: const {},
      );

      expect(next!.seasonNumber, 4);
      expect(next.episodeNumber, 6);
    });

    test('should skip episodes already seen', () {
      final next = findNextEpisodeAfterTail(
        tail: tail,
        episodes: [
          ep(4, 6, airDate: DateTime(2024, 6, 8)),
          ep(4, 7, airDate: DateTime(2024, 6, 15)),
        ],
        seenEpisodeKeys: {episodeKey(4, 6)},
      );

      expect(next!.episodeNumber, 7);
    });

    test('should return an undated episode so it shows as date TBA', () {
      final next = findNextEpisodeAfterTail(
        tail: tail,
        episodes: [ep(5, 1)],
        seenEpisodeKeys: const {},
      );

      expect(next, isNotNull);
      expect(next!.seasonNumber, 5);
      expect(next.airDate, isNull);
    });

    test('should return null when nothing remains after the tail', () {
      final next = findNextEpisodeAfterTail(
        tail: tail,
        episodes: [
          ep(4, 1, airDate: DateTime(2024)),
          ep(4, 5, airDate: DateTime(2024, 5)),
        ],
        seenEpisodeKeys: const {},
      );

      expect(next, isNull);
    });

    test('should skip episodes rejected by where', () {
      final next = findNextEpisodeAfterTail(
        tail: tail,
        episodes: [
          ep(4, 6),
          ep(4, 7, airDate: DateTime(2024, 6)),
        ],
        seenEpisodeKeys: const {},
        where: (e) => e.airDate != null,
      );

      expect(next?.episodeNumber, 7);
    });
  });

  group('seenEpisodeKeys', () {
    test('should collect episode keys and ignore show-level entries', () {
      final keys = seenEpisodeKeys([
        seen(1, 1),
        seen(1, 1, date: DateTime(2024, 2)),
        seen(2, 3),
        SeenItemModel(
          tmdbId: 1,
          type: 'tv',
          title: 'Show',
          seenDate: DateTime(2024),
        ),
      ]);

      expect(keys, {episodeKey(1, 1), episodeKey(2, 3)});
    });

    test('should keep only entries seen at or after seenSince', () {
      final since = DateTime(2024, 3);
      final keys = seenEpisodeKeys([
        seen(1, 1, date: DateTime(2024, 2, 28)),
        seen(1, 2, date: since),
        seen(1, 3, date: DateTime(2024, 3, 2)),
      ], seenSince: since);

      expect(keys, {episodeKey(1, 2), episodeKey(1, 3)});
    });
  });

  group('isAired', () {
    final now = DateTime(2024, 6);

    test('should be true for an air date at or before now', () {
      expect(isAired(ep(1, 1, airDate: now), now), isTrue);
      expect(isAired(ep(1, 1, airDate: DateTime(2024, 5)), now), isTrue);
    });

    test('should be false for a future or unknown air date', () {
      expect(isAired(ep(1, 1, airDate: DateTime(2024, 6, 2)), now), isFalse);
      expect(isAired(ep(1, 1), now), isFalse);
    });
  });

  group('isAvailable', () {
    final now = DateTime(2024, 6, 10);
    EpisodeRef episode(DateTime airDate) => ep(1, 1, airDate: airDate);

    test('should match the aired rule with a zero lead', () {
      expect(isAvailable(episode(now), now), isTrue);
      expect(isAvailable(episode(DateTime(2024, 6, 10, 23)), now), isTrue);
      expect(isAvailable(episode(DateTime(2024, 6, 11)), now), isFalse);
    });

    test('should count an episode airing within the lead', () {
      // Lead of 7 days: airing on the 17th counts on the 10th.
      expect(
        isAvailable(episode(DateTime(2024, 6, 17)), now, leadDays: 7),
        isTrue,
      );
      expect(
        isAvailable(episode(DateTime(2024, 6, 17, 23)), now, leadDays: 7),
        isTrue,
      );
    });

    test('should not count an episode airing after the lead window', () {
      expect(
        isAvailable(episode(DateTime(2024, 6, 18)), now, leadDays: 7),
        isFalse,
      );
    });

    test('should never count an episode without an air date', () {
      expect(isAvailable(ep(1, 1), now, leadDays: 7), isFalse);
    });

    test('should compare calendar days, independent of the time of day', () {
      // Air date falls later the same local day: still available.
      expect(
        isAvailable(
          ep(1, 1, airDate: DateTime(2024, 6, 17, 8)),
          DateTime(2024, 6, 17, 6),
          leadDays: 7,
        ),
        isTrue,
      );
    });
  });

  /// Adds the new helpers that back the notification anchor.
  group('aired-unseen anchor helpers', () {
    test('should return the earliest aired unseen episode after the tail', () {
      final now = DateTime(2024, 6, 10);
      final tail = WatchTail(
        seasonNumber: 2,
        episodeNumber: 1,
        seenDate: DateTime(2024, 5),
      );

      final next = findFirstAiredUnseenAfterTail(
        tail: tail,
        episodes: [
          ep(2, 1, airDate: DateTime(2024, 5)),
          ep(2, 2, airDate: DateTime(2024, 5, 8)),
          ep(2, 3, airDate: DateTime(2024, 5, 15)),
        ],
        seenEpisodeKeys: const {},
        now: now,
      );

      expect(next!.seasonNumber, 2);
      expect(next.episodeNumber, 2);
    });

    test('should skip not-yet-aired and undated episodes', () {
      final now = DateTime(2024, 6, 10);
      final tail = WatchTail(
        seasonNumber: 1,
        episodeNumber: 0,
        seenDate: DateTime(2024),
      );

      final next = findFirstAiredUnseenAfterTail(
        tail: tail,
        episodes: [
          ep(1, 1, airDate: DateTime(2024, 6, 20)),
          ep(1, 2),
          ep(1, 3, airDate: DateTime(2024, 6, 10)),
        ],
        seenEpisodeKeys: const {},
        now: now,
      );

      expect(next!.episodeNumber, 3);
    });

    test('should skip seen episodes and season 0 specials', () {
      final now = DateTime(2024, 6, 10);
      final tail = WatchTail(
        seasonNumber: 1,
        episodeNumber: 1,
        seenDate: DateTime(2024),
      );

      final next = findFirstAiredUnseenAfterTail(
        tail: tail,
        episodes: [
          ep(0, 1, airDate: DateTime(2024, 2)),
          ep(1, 2, airDate: DateTime(2024, 2)),
          ep(1, 3, airDate: DateTime(2024, 3)),
        ],
        seenEpisodeKeys: {episodeKey(1, 2)},
        now: now,
      );

      expect(next!.episodeNumber, 3);
    });

    test('should return null when everything aired is seen', () {
      final now = DateTime(2024, 6, 10);
      final tail = WatchTail(
        seasonNumber: 1,
        episodeNumber: 1,
        seenDate: DateTime(2024),
      );

      final next = findFirstAiredUnseenAfterTail(
        tail: tail,
        episodes: [
          ep(1, 2, airDate: DateTime(2024, 2)),
          ep(1, 3, airDate: DateTime(2024, 7)),
        ],
        seenEpisodeKeys: {episodeKey(1, 2)},
        now: now,
      );

      expect(next, isNull);
    });

    test('should skip aired episodes rejected by where', () {
      final now = DateTime(2024, 6, 10);
      final tail = WatchTail(
        seasonNumber: 1,
        episodeNumber: 1,
        seenDate: DateTime(2024),
      );

      final next = findFirstAiredUnseenAfterTail(
        tail: tail,
        episodes: [
          ep(1, 2, airDate: DateTime(2024, 2)),
          ep(1, 3, airDate: DateTime(2024, 3)),
        ],
        seenEpisodeKeys: const {},
        now: now,
        where: (e) => e.episodeNumber != 2,
      );

      expect(next?.episodeNumber, 3);
    });

    test('should count episodes within the early-release lead', () {
      final now = DateTime(2024, 6, 10);
      final tail = WatchTail(
        seasonNumber: 1,
        episodeNumber: 1,
        seenDate: DateTime(2024),
      );

      final next = findFirstAiredUnseenAfterTail(
        tail: tail,
        episodes: [ep(1, 2, airDate: DateTime(2024, 6, 15))],
        seenEpisodeKeys: const {},
        now: now,
        leadDays: 7,
      );

      expect(next?.episodeNumber, 2);
    });

    test('should ignore episodes outside the early-release lead', () {
      final now = DateTime(2024, 6, 10);
      final tail = WatchTail(
        seasonNumber: 1,
        episodeNumber: 1,
        seenDate: DateTime(2024),
      );

      final next = findFirstAiredUnseenAfterTail(
        tail: tail,
        episodes: [ep(1, 2, airDate: DateTime(2024, 6, 18))],
        seenEpisodeKeys: const {},
        now: now,
        leadDays: 7,
      );

      expect(next, isNull);
    });

    test('seriesStartTail should sit before the first episode', () {
      final tail = seriesStartTail();

      expect(isEpisodeAfterTail(ep(1, 1), tail), isTrue);
      expect(
        isEpisodeAfterTail(
          const EpisodeRef(seasonNumber: 0, episodeNumber: 1),
          tail,
        ),
        isTrue,
      );
    });
  });
}

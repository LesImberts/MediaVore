import 'package:mediavore/features/media_details/data/models/seen_item_model.dart';

/// A TV episode used to find the next release to surface.
class EpisodeRef {
  final int seasonNumber;
  final int episodeNumber;
  final DateTime? airDate;
  final int? runtime;

  const EpisodeRef({
    required this.seasonNumber,
    required this.episodeNumber,
    this.airDate,
    this.runtime,
  });

  @override
  String toString() => 'EpisodeRef(S$seasonNumber E$episodeNumber)';
}

/// Canonical key for an episode, used in seen-episode lookup sets.
String episodeKey(int seasonNumber, int episodeNumber) =>
    '$seasonNumber:$episodeNumber';

/// Keys ([episodeKey]) of the episodes present in [seen].
///
/// When [seenSince] is set, only entries seen at or after that instant count,
/// which scopes the set to the viewing streak starting at [seenSince].
/// Entries without a season/episode are ignored.
Set<String> seenEpisodeKeys(
  Iterable<SeenItemModel> seen, {
  DateTime? seenSince,
}) => {
  for (final s in seen)
    if (s.seasonNumber != null &&
        s.episodeNumber != null &&
        (seenSince == null || !s.seenDate.isBefore(seenSince)))
      episodeKey(s.seasonNumber!, s.episodeNumber!),
};

/// Whether [episode] has a known air date that is not after [now].
///
/// Delegates to [isAvailable] with no early release: a known date at or before
/// [now] counts as aired.
bool isAired(EpisodeRef episode, DateTime now) => isAvailable(episode, now);

/// Whether [episode] counts as available to watch on [now]'s local calendar
/// day, given [leadDays] days of early release before the TMDB air date.
///
/// The comparison is on calendar days in local time (like `isReleased` in
/// `release_status.dart`): an episode airing today counts as available whatever
/// the time of day, and an episode airing on or before today plus [leadDays]
/// counts as available. An episode without a known air date is never available.
/// With [leadDays] 0 this is the evergreen "has aired" rule.
bool isAvailable(EpisodeRef episode, DateTime now, {int leadDays = 0}) {
  final airDate = episode.airDate;
  if (airDate == null) return false;
  final local = now.toLocal();
  final limit = DateTime(local.year, local.month, local.day + leadDays);
  final day = DateTime(airDate.year, airDate.month, airDate.day);
  return !day.isAfter(limit);
}

/// The furthest-along watched episode of a series — the "tail" of the viewing
/// progress.
///
/// Position (season, then episode) determines the tail; [seenDate] only breaks
/// ties between entries for the same episode, so marking an older episode later
/// (a rewatch) never moves the tail backwards.
class WatchTail {
  final int seasonNumber;
  final int episodeNumber;
  final DateTime seenDate;

  const WatchTail({
    required this.seasonNumber,
    required this.episodeNumber,
    required this.seenDate,
  });

  @override
  String toString() => 'WatchTail(S$seasonNumber E$episodeNumber @ $seenDate)';
}

/// Returns the furthest-along watched episode from [seenTvItems], or `null` when
/// there is no episode-level seen entry.
///
/// When [seenSince] is provided, only entries seen at or after that instant
/// are considered, scoping the tail to a viewing cycle starting at [seenSince].
///
/// The highest position (season, then episode) wins regardless of the order the
/// entries were created; [SeenItemModel.seenDate] only decides between entries
/// for the same episode. This keeps the tail on the furthest progress rather
/// than on whichever episode was marked most recently.
///
/// Entries without a season/episode (e.g. a generic "show" mark) are ignored.
WatchTail? findLatestTail(
  Iterable<SeenItemModel> seenTvItems, {
  DateTime? seenSince,
}) {
  WatchTail? tail;
  for (final item in seenTvItems) {
    if (seenSince != null && item.seenDate.isBefore(seenSince)) continue;
    final season = item.seasonNumber;
    final episode = item.episodeNumber;
    if (season == null || episode == null) continue;

    if (tail == null) {
      tail = WatchTail(
        seasonNumber: season,
        episodeNumber: episode,
        seenDate: item.seenDate,
      );
      continue;
    }

    final isFurthest =
        season > tail.seasonNumber ||
        (season == tail.seasonNumber && episode > tail.episodeNumber);
    final isSameEpisode =
        season == tail.seasonNumber &&
        episode == tail.episodeNumber &&
        item.seenDate.isAfter(tail.seenDate);

    if (isFurthest || isSameEpisode) {
      tail = WatchTail(
        seasonNumber: season,
        episodeNumber: episode,
        seenDate: item.seenDate,
      );
    }
  }
  return tail;
}

/// Sentinel tail that sits before every episode of a series.
///
/// Used when the viewer has no episode-level history at all: every aired
/// episode then counts as unwatched, so the next episode to surface is the
/// first aired one of the show.
WatchTail seriesStartTail() => WatchTail(
  seasonNumber: 0,
  episodeNumber: 0,
  seenDate: DateTime.fromMillisecondsSinceEpoch(0),
);

/// Returns the first episode after [tail] that the viewer has not seen yet.
///
/// [episodes] must be in viewing order (ascending season, then episode); season
/// 0 (specials) is ignored. Episodes at or before the tail's position are
/// skipped so the result always follows the latest watching streak rather than
/// an older gap the user already moved past. Episodes present in
/// [seenEpisodeKeys] (from [episodeKey]) are skipped too, since the viewer has
/// already watched them. When [where] is given, episodes it rejects are
/// skipped as well.
///
/// The returned episode may have a `null` [EpisodeRef.airDate] — TMDB often
/// lists an announced episode before it has an air date, which surfaces in the
/// UI as "Episode — date TBA".
EpisodeRef? findNextEpisodeAfterTail({
  required WatchTail tail,
  required Iterable<EpisodeRef> episodes,
  required Set<String> seenEpisodeKeys,
  bool Function(EpisodeRef episode)? where,
}) {
  for (final episode in episodes) {
    if (episode.seasonNumber == 0) continue;
    if (!isEpisodeAfterTail(episode, tail)) continue;
    if (where != null && !where(episode)) continue;
    if (seenEpisodeKeys.contains(
      episodeKey(episode.seasonNumber, episode.episodeNumber),
    )) {
      continue;
    }
    return episode;
  }
  return null;
}

/// Whether [episode] comes after [tail] in viewing order.
bool isEpisodeAfterTail(EpisodeRef episode, WatchTail tail) {
  if (episode.seasonNumber != tail.seasonNumber) {
    return episode.seasonNumber > tail.seasonNumber;
  }
  return episode.episodeNumber > tail.episodeNumber;
}

/// Returns the first episode after [tail] that is already available and has not
/// been seen, or `null` when the viewer is caught up on everything available.
///
/// Same ordering rules as [findNextEpisodeAfterTail] (viewing order, season 0
/// ignored, nothing at or before the tail qualifies), with two extra filters:
/// the episode must be absent from [seenEpisodeKeys] and its
/// [EpisodeRef.airDate] must be known and within [leadDays] days after [now]
/// (0 means "already aired", see [isAvailable]). Use this to anchor a
/// release to available-but-unwatched episodes so an announced upcoming episode
/// can never shadow them. When [where] is given, episodes it rejects are
/// skipped as well.
EpisodeRef? findFirstAiredUnseenAfterTail({
  required WatchTail tail,
  required Iterable<EpisodeRef> episodes,
  required Set<String> seenEpisodeKeys,
  required DateTime now,
  int leadDays = 0,
  bool Function(EpisodeRef episode)? where,
}) => findNextEpisodeAfterTail(
  tail: tail,
  episodes: episodes,
  seenEpisodeKeys: seenEpisodeKeys,
  where: (episode) =>
      isAvailable(episode, now, leadDays: leadDays) &&
      (where == null || where(episode)),
);

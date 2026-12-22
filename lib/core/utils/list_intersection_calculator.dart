import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/utils/list_share_codec.dart';

/// Result of an intersection between two lists.
class ListIntersectionResult {
  /// All items present in both lists.
  final List<SharedMediaEntry> commonEntries;

  /// Subset of [commonEntries] that are not in the user's seen history.
  final List<SharedMediaEntry> unseenCommonEntries;

  /// Number of common entries that the user has already seen.
  final int seenCount;

  const ListIntersectionResult({
    required this.commonEntries,
    required this.unseenCommonEntries,
    required this.seenCount,
  });

  bool get isEmpty => commonEntries.isEmpty;
  int get totalCount => commonEntries.length;
}

/// Pure utility that computes the intersection of two lists without a backend.
class ListIntersectionCalculator {
  /// Computes the intersection of [listA] and [listB] based on `(mediaType, tmdbId)`.
  ///
  /// Preserves the order of [listA].
  /// Differentiates between movies and TV shows having the same numeric TMDB ID.
  /// Categorizes matches as seen or unseen based on [seenKeys].
  static ListIntersectionResult intersect({
    required List<SharedMediaEntry> listA,
    required List<SharedMediaEntry> listB,
    Set<(int id, MediaType type)> seenKeys = const {},
  }) {
    final setB = {for (final e in listB) (e.id, e.type)};
    final common = <SharedMediaEntry>[];
    final seen = <SharedMediaEntry>[];
    final unseen = <SharedMediaEntry>[];
    final seenSoFar = <(int id, MediaType type)>{};

    for (final item in listA) {
      final key = (item.id, item.type);
      if (setB.contains(key) && seenSoFar.add(key)) {
        common.add(item);
        if (seenKeys.contains(key)) {
          seen.add(item);
        } else {
          unseen.add(item);
        }
      }
    }

    return ListIntersectionResult(
      commonEntries: common,
      unseenCommonEntries: unseen,
      seenCount: seen.length,
    );
  }

  /// Computes the intersection of N lists for a Together session.
  ///
  /// - [commonEntries]: items present in ALL N lists.
  /// - [almostEntries]: items present in N-1 lists (present only when N >= 3).
  /// - [participantInitials]: initials of the participants who hold each item,
  ///   one entry per participant, in participant order; duplicates possible.
  static MultiIntersectionResult multiIntersect({
    required List<
      ({String name, String initials, List<SharedMediaEntry> entries})
    >
    lists,
    MediaType? typeFilter,
    bool hideSeen = false,
    Set<(int id, MediaType type)> seenKeys = const {},
  }) {
    if (lists.isEmpty) {
      return const MultiIntersectionResult(
        commonEntries: [],
        almostEntries: [],
        participantInitials: {},
      );
    }

    final totalParticipants = lists.length;
    final Map<SharedMediaEntry, List<int>> entryToParticipants = {};

    for (var i = 0; i < lists.length; i++) {
      final participant = lists[i];
      final seenForParticipant = <SharedMediaEntry>{};
      for (final entry in participant.entries) {
        if (typeFilter != null && entry.type != typeFilter) continue;
        if (hideSeen && seenKeys.contains((entry.id, entry.type))) continue;
        if (seenForParticipant.add(entry)) {
          entryToParticipants.putIfAbsent(entry, () => <int>[]).add(i);
        }
      }
    }

    final common = <SharedMediaEntry>[];
    final almost = <SharedMediaEntry>[];
    final initialsMap = <String, List<String>>{};

    for (final entry in entryToParticipants.entries) {
      final key = '${entry.key.id}:${entry.key.type.name}';
      initialsMap[key] = [for (final i in entry.value) lists[i].initials];

      final count = entry.value.length;
      if (count == totalParticipants) {
        common.add(entry.key);
      } else if (totalParticipants >= 3 && count == totalParticipants - 1) {
        almost.add(entry.key);
      }
    }

    return MultiIntersectionResult(
      commonEntries: common,
      almostEntries: almost,
      participantInitials: initialsMap,
    );
  }

  /// Computes the intersection of N book lists for a Together session,
  /// keyed by Open Library work id (e.g. `OL893415W`).
  ///
  /// A work id identifies a work, not an edition: different editions of the
  /// same book on two phones map to the same key, so they count as common.
  /// Books without a work id are filtered out before this call — it only
  /// receives ids.
  ///
  /// - [commonWorkIds]: work ids present in ALL N lists.
  /// - [almostWorkIds]: work ids present in N-1 lists (N >= 3 only).
  /// - [participantInitials]: initials of the participants who hold each work,
  ///   one entry per participant, in participant order; duplicates possible.
  ///   Keyed by the work id.
  static BookMultiIntersectionResult multiIntersectBooks({
    required List<({String name, String initials, List<String> bookWorkIds})>
    lists,
  }) {
    if (lists.isEmpty) {
      return const BookMultiIntersectionResult(
        commonWorkIds: [],
        almostWorkIds: [],
        participantInitials: {},
      );
    }

    final totalParticipants = lists.length;
    final Map<String, List<int>> workIdToParticipants = {};

    for (var i = 0; i < lists.length; i++) {
      final participant = lists[i];
      final seenForParticipant = <String>{};
      for (final workId in participant.bookWorkIds) {
        if (seenForParticipant.add(workId)) {
          workIdToParticipants.putIfAbsent(workId, () => <int>[]).add(i);
        }
      }
    }

    final common = <String>[];
    final almost = <String>[];
    final initialsMap = <String, List<String>>{};

    for (final entry in workIdToParticipants.entries) {
      initialsMap[entry.key] = [for (final i in entry.value) lists[i].initials];
      final count = entry.value.length;
      if (count == totalParticipants) {
        common.add(entry.key);
      } else if (totalParticipants >= 3 && count == totalParticipants - 1) {
        almost.add(entry.key);
      }
    }

    return BookMultiIntersectionResult(
      commonWorkIds: common,
      almostWorkIds: almost,
      participantInitials: initialsMap,
    );
  }
}

/// Result of multi-participant intersection.
class MultiIntersectionResult {
  /// Titles present in ALL lists (N out of N).
  final List<SharedMediaEntry> commonEntries;

  /// Titles present in N-1 lists (for N >= 3). Empty if N < 3.
  final List<SharedMediaEntry> almostEntries;

  /// Initials of participants who have each title: one entry per participant,
  /// in participant order; duplicates possible. Keyed by `"$id:${type.name}"`.
  final Map<String, List<String>> participantInitials;

  const MultiIntersectionResult({
    required this.commonEntries,
    required this.almostEntries,
    required this.participantInitials,
  });

  bool get isEmpty => commonEntries.isEmpty;
  int get totalCommon => commonEntries.length;
}

/// Result of multi-participant book intersection, keyed by Open Library
/// work id.
class BookMultiIntersectionResult {
  /// Work ids present in ALL lists (N out of N).
  final List<String> commonWorkIds;

  /// Work ids present in N-1 lists (N >= 3 only). Empty if N < 3.
  final List<String> almostWorkIds;

  /// Initials of participants who have each work: one entry per participant,
  /// in participant order; duplicates possible. Keyed by the work id.
  final Map<String, List<String>> participantInitials;

  const BookMultiIntersectionResult({
    required this.commonWorkIds,
    required this.almostWorkIds,
    required this.participantInitials,
  });

  bool get isEmpty => commonWorkIds.isEmpty;
  int get totalCommon => commonWorkIds.length;
}

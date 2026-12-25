import 'package:flutter/foundation.dart';
import 'package:mediavore/core/constants/storage_keys.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/utils/list_share_codec.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What a Together session is about.
enum TogetherSessionType {
  /// Movies and series, any type.
  any,

  /// Movies only.
  movie,

  /// Series only.
  tv,

  /// Books: each participant's list is their « À lire » books, shared by
  /// Open Library work id.
  book,
}

/// Someone taking part in a "Together" session, with the list they shared.
@immutable
class TogetherParticipant {
  const TogetherParticipant({
    required this.name,
    this.entries = const [],
    this.bookWorkIds = const [],
    this.totalParts = 1,
    this.scannedParts = const {1},
    this.partEntries = const {},
    this.bookPartEntries = const {},
    String? sharedName,
  }) : sharedName = sharedName ?? name;

  /// Name shown in the session, unique within it (also the vote key).
  final String name;

  /// Name carried by the scanned QR code; several participants can share it
  /// (each friend's app labels its own QR the same way).
  final String sharedName;

  /// Shared titles.
  final List<SharedMediaEntry> entries;

  /// Open Library work ids (e.g. `OL893415W`) shared by a book session.
  final List<String> bookWorkIds;

  /// Multi-part QR code progress.
  final int totalParts;
  final Set<int> scannedParts;

  /// Titles of each scanned QR part, by part number; tells a rescan of a
  /// part from another friend's code.
  final Map<int, Set<SharedMediaEntry>> partEntries;

  /// Book work ids of each scanned QR part, by part number. Empty for the
  /// movie/series sessions that never carry books.
  final Map<int, Set<String>> bookPartEntries;

  bool get isComplete => scannedParts.length >= totalParts;

  String get initials {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    final parts = trimmed.split(' ');
    if (parts.length > 1 && parts[1].isNotEmpty) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return trimmed.length >= 2
        ? trimmed.substring(0, 2).toUpperCase()
        : trimmed[0].toUpperCase();
  }
}

/// Contents of a Together session, taken before an action that ends it so
/// that its « Annuler » can bring it back with [TogetherSessionProvider.restore].
///
/// Holds the participants and the session options, but never the votes: a
/// restored session must not resume an in-flight vote.
@immutable
class TogetherSessionSnapshot {
  const TogetherSessionSnapshot({
    required this.participants,
    required this.sessionType,
    required this.selectedListName,
    required this.hideSeen,
  });

  /// Participants of the session, read-only copy.
  final List<TogetherParticipant> participants;

  final TogetherSessionType sessionType;

  final String selectedListName;

  final bool hideSeen;
}

/// State of the "Together" session: participants, votes and whether a vote
/// is running.
///
/// Provided at app level, not held by the screen, so that it survives a
/// change of tab. Nothing is persisted: the session lives in memory until
/// [reset]. The shell hides the tab bar while [isVoting].
class TogetherSessionProvider extends ChangeNotifier {
  final List<TogetherParticipant> _participants = [];
  final Map<String, Set<String>> _votes = {};
  bool _isVoting = false;
  TogetherSessionType _sessionType = TogetherSessionType.any;
  String _selectedListName = 'watchlist';
  bool _hideSeen = false;

  List<TogetherParticipant> get participants =>
      List.unmodifiable(_participants);

  /// Titles each participant voted for, by participant name.
  Map<String, Set<String>> get votes => {
    for (final entry in _votes.entries)
      entry.key: Set.unmodifiable(entry.value),
  };

  bool get isVoting => _isVoting;

  bool get hasSession => _participants.isNotEmpty;

  TogetherSessionType get sessionType => _sessionType;

  /// Whether the session is about books (« Un livre »).
  bool get isBookSession => _sessionType == TogetherSessionType.book;

  /// Media type the session focuses on; `null` when the type is « Any » or a
  /// book session (books have no media type).
  MediaType? get selectedType => switch (_sessionType) {
    TogetherSessionType.any || TogetherSessionType.book => null,
    TogetherSessionType.movie => MediaType.movie,
    TogetherSessionType.tv => MediaType.tv,
  };

  String get selectedListName => _selectedListName;

  bool get hideSeen => _hideSeen;

  void setSessionType(TogetherSessionType type) {
    if (_sessionType == type) return;
    _sessionType = type;
    notifyListeners();
  }

  void setSelectedListName(String listName) {
    if (_selectedListName == listName) return;
    _selectedListName = listName;
    notifyListeners();
  }

  void setHideSeen(bool hide) {
    if (_hideSeen == hide) return;
    _hideSeen = hide;
    notifyListeners();
  }

  void addParticipant(TogetherParticipant participant) {
    _participants.removeWhere((p) => p.name == participant.name);
    _participants.add(participant);
    notifyListeners();
  }

  /// Adds part [part] of [totalParts] of a list shared under [name]; returns
  /// the name the participant got in the session.
  ///
  /// A QR name identifies nobody: two friends' QR codes can carry the same
  /// one, and the host's own label ([reservedNames]) can show up too. A part
  /// joins the first participant of that name still waiting for it; a part
  /// already scanned with exactly the same titles is a rescan and changes nothing;
  /// anything else is a new participant, named `name 2`, `name 3`…
  String addParticipantChunk({
    required String name,
    required int part,
    required int totalParts,
    required List<SharedMediaEntry> entries,
    List<String> bookWorkIds = const [],
    Set<String> reservedNames = const {},
  }) {
    final chunk = entries.toSet();
    final bookChunk = bookWorkIds.toSet();
    for (final p in _participants) {
      if (p.sharedName == name &&
          p.totalParts == totalParts &&
          setEquals(p.partEntries[part], chunk) &&
          setEquals(p.bookPartEntries[part], bookChunk)) {
        return p.name;
      }
    }
    final existingIndex = _participants.indexWhere(
      (p) =>
          p.sharedName == name &&
          !p.isComplete &&
          p.totalParts == totalParts &&
          !p.scannedParts.contains(part),
    );
    if (existingIndex >= 0) {
      final existing = _participants[existingIndex];
      _participants[existingIndex] = TogetherParticipant(
        name: existing.name,
        sharedName: name,
        entries: {...existing.entries, ...entries}.toList(),
        bookWorkIds: {...existing.bookWorkIds, ...bookWorkIds}.toList(),
        totalParts: totalParts,
        scannedParts: {...existing.scannedParts, part},
        partEntries: {...existing.partEntries, part: chunk},
        bookPartEntries: {...existing.bookPartEntries, part: bookChunk},
      );
      notifyListeners();
      return existing.name;
    }
    final unique = _uniqueName(name, reservedNames);
    _participants.add(
      TogetherParticipant(
        name: unique,
        sharedName: name,
        entries: entries,
        bookWorkIds: bookWorkIds,
        totalParts: totalParts,
        scannedParts: {part},
        partEntries: {part: chunk},
        bookPartEntries: {part: bookChunk},
      ),
    );
    notifyListeners();
    return unique;
  }

  /// [name], or `name 2`, `name 3`… when taken by a participant or reserved.
  String _uniqueName(String name, Set<String> reservedNames) {
    final taken = {...reservedNames, for (final p in _participants) p.name};
    if (!taken.contains(name)) return name;
    var n = 2;
    while (taken.contains('$name $n')) {
      n++;
    }
    return '$name $n';
  }

  void removeParticipant(String name) {
    final before = _participants.length;
    _participants.removeWhere((p) => p.name == name);
    final hadVotes = _votes.remove(name) != null;
    if (before != _participants.length || hadVotes) notifyListeners();
  }

  void startVote() {
    if (_isVoting) return;
    _isVoting = true;
    notifyListeners();
  }

  void castVote(String participant, String mediaKey, {bool approve = true}) {
    final votes = _votes.putIfAbsent(participant, () => <String>{});
    final changed = approve ? votes.add(mediaKey) : votes.remove(mediaKey);
    if (changed) notifyListeners();
  }

  /// Leaves the vote. Participants stay in the session; votes are dropped
  /// unless [keepVotes].
  void endVote({bool keepVotes = false}) {
    if (!_isVoting && (keepVotes || _votes.isEmpty)) return;
    _isVoting = false;
    if (!keepVotes) _votes.clear();
    notifyListeners();
  }

  /// Copies everything needed to bring this session back later: the
  /// participants, the session type, the selected list and « hide seen ».
  ///
  /// Votes and the in-vote state are deliberately not copied: an « Annuler »
  /// restores the session around the vote, it never resumes it.
  TogetherSessionSnapshot snapshot() {
    return TogetherSessionSnapshot(
      participants: List.unmodifiable(_participants),
      sessionType: _sessionType,
      selectedListName: _selectedListName,
      hideSeen: _hideSeen,
    );
  }

  /// Restores a session taken with [snapshot], keeping [isVoting] off and
  /// votes cleared.
  ///
  /// A no-op when participants joined since the snapshot was taken: the live
  /// session wins and is never clobbered by [s].
  void restore(TogetherSessionSnapshot s) {
    if (_participants.isNotEmpty) return;
    _participants
      ..clear()
      ..addAll(s.participants);
    _sessionType = s.sessionType;
    _selectedListName = s.selectedListName;
    _hideSeen = s.hideSeen;
    _isVoting = false;
    _votes.clear();
    notifyListeners();
  }

  /// Ends the session: participants and votes are forgotten.
  void reset() {
    _participants.clear();
    _votes.clear();
    _isVoting = false;
    _sessionType = TogetherSessionType.any;
    _selectedListName = 'watchlist';
    _hideSeen = false;
    notifyListeners();
  }

  static const String togetherChoicesKey = StorageKeys.togetherChoicesKey;

  /// Increments the local counter of choices made together.
  Future<int> incrementTogetherChoicesCount({SharedPreferences? prefs}) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    final count = (p.getInt(togetherChoicesKey) ?? 0) + 1;
    await p.setInt(togetherChoicesKey, count);
    return count;
  }

  /// Retrieves the current local count of choices made together.
  Future<int> getTogetherChoicesCount({SharedPreferences? prefs}) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    return p.getInt(togetherChoicesKey) ?? 0;
  }
}

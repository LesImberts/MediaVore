import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/utils/list_share_codec.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';

/// List names, entries and poster previews read by the lists overview,
/// offered by [LibraryProvider] and, as a facade over it, by `SearchProvider`.
abstract interface class ListPreviewSource {
  List<String> get listNames;
  List<MediaItemPreview> getPreviewsForList(String name);
  List<String> getListEntriesOfType(String listName, MediaType? type);
  Future<List<MediaItemPreview>> loadListPreviewsOfType(
    String listName,
    MediaType type, {
    int limit,
  });
}

/// Provider dedicated to custom lists, likes and watchlist management.
class LibraryProvider with ChangeNotifier implements ListPreviewSource {
  LibraryProvider(this.repository) {
    unawaited(init());
  }

  final MediaRepository repository;

  List<String> _listNames = ['watchlist'];
  final Map<String, List<String>> _listEntries = {}; // listName -> ["id:type"]
  final Map<String, List<MediaItemPreview>> _listPreviews = {};
  List<String> _likedIds = [];
  final bool _isLoading = false;

  @override
  List<String> get listNames => _listNames;
  Map<String, List<String>> get listEntries => Map.unmodifiable(_listEntries);

  /// TMDB ids of the watchlist, in list order. Id-only: a film and a series
  /// sharing the same id both appear; use [isInWatchlist] for a typed test.
  List<String> get watchlistIds => (_listEntries['watchlist'] ?? const [])
      .map((e) => e.split(':').first)
      .where((id) => id.isNotEmpty)
      .toList();
  List<String> get likedIds => _likedIds;
  bool get isLoading => _isLoading;

  String get firstListName =>
      _listNames.isEmpty ? 'watchlist' : _listNames.first;
  String get tonightListName => firstListName;

  Future<void> init() async {
    await Future.wait([
      // Entries are read once the names are known: `loadAllListEntries`
      // filters on `_listNames`.
      loadListNames().then((_) => loadAllListEntries()),
      loadWatchlist(),
      loadLikedStatus(),
    ]);
  }

  Future<void> loadListNames() async {
    _listNames = await repository.getAllListNames();
    notifyListeners();
  }

  Future<void> loadLists() async {
    await loadListNames();
    await loadAllListEntries();
  }

  Future<void> loadAllListEntries() async {
    // Lists deleted meanwhile (e.g. by an import that replaces them).
    _listEntries.removeWhere((name, _) => !_listNames.contains(name));
    _listPreviews.removeWhere((name, _) => !_listNames.contains(name));
    for (final name in _listNames) {
      _listEntries[name] = await repository.getListEntries(name);
      _listPreviews[name] = await repository.getListPreviews(name);
    }
    notifyListeners();
  }

  Future<void> loadWatchlist() async {
    _listEntries['watchlist'] = await repository.getWatchlistEntries();
    _listPreviews['watchlist'] = await repository.getListPreviews('watchlist');
    notifyListeners();
  }

  Future<void> loadLikedStatus() async {
    _likedIds = await repository.getLikedEntries();
    notifyListeners();
  }

  bool isLiked(MediaItem item) {
    return _likedIds.contains('${item.id}:${item.mediaType.name}');
  }

  Future<void> toggleLike(MediaItem item) async {
    await repository.toggleLike(item);
    await loadLikedStatus();
  }

  bool isItemInList(MediaItem item, String listName) {
    final entry = '${item.id}:${item.mediaType.name}';
    return _listEntries[listName]?.contains(entry) ?? false;
  }

  /// Whether the entry `tmdbId:type` is in the watchlist: a film and a series
  /// with the same TMDB id are two different entries.
  bool isInWatchlist(int tmdbId, MediaType type) {
    return _listEntries['watchlist']?.contains('$tmdbId:${type.name}') ?? false;
  }

  bool isWatchlist(MediaItem item) => isInWatchlist(item.id, item.mediaType);

  Future<void> toggleWatchlist(MediaItem item) async {
    await toggleInList(item, 'watchlist');
  }

  Future<void> toggleInList(MediaItem item, String listName) async {
    final entry = '${item.id}:${item.mediaType.name}';
    final currentEntries =
        _listEntries[listName] ?? await repository.getListEntries(listName);
    final wasInList = currentEntries.contains(entry);

    // Optimistically update memory state and notify listeners immediately.
    if (wasInList) {
      _listEntries[listName] = currentEntries.where((e) => e != entry).toList();
    } else {
      _listEntries[listName] = [...currentEntries, entry];
    }
    notifyListeners();

    try {
      if (wasInList) {
        await repository.removeFromList(item.id, item.mediaType, listName);
      } else {
        await repository.addToList(item, listName);
        if (listName == 'watchlist' && item.canBeNotified) {
          unawaited(repository.toggleNotification(item, autoNotify: true));
        }
      }
      _listPreviews[listName] = await repository.getListPreviews(listName);
      notifyListeners();
    } catch (e) {
      // Rollback on failure
      if (wasInList) {
        _listEntries[listName] = [...currentEntries];
      } else {
        _listEntries[listName] = currentEntries
            .where((e) => e != entry)
            .toList();
      }
      notifyListeners();
      rethrow;
    }
  }

  Future<void> addToList(MediaItem item, String listName) async {
    final entry = '${item.id}:${item.mediaType.name}';
    final currentEntries =
        _listEntries[listName] ?? await repository.getListEntries(listName);
    if (!currentEntries.contains(entry)) {
      _listEntries[listName] = [...currentEntries, entry];
    }
    notifyListeners();

    try {
      await repository.addToList(item, listName);
      if (listName == 'watchlist' && item.canBeNotified) {
        unawaited(repository.toggleNotification(item, autoNotify: true));
      }
      _listPreviews[listName] = await repository.getListPreviews(listName);
      notifyListeners();
    } catch (e) {
      _listEntries[listName] = currentEntries.where((e) => e != entry).toList();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> addAllToList(List<MediaItem> items, String listName) async {
    if (items.isEmpty) return;
    final currentEntries =
        _listEntries[listName] ?? await repository.getListEntries(listName);
    final newEntries = items
        .map((item) => '${item.id}:${item.mediaType.name}')
        .toList();
    _listEntries[listName] = [
      ...currentEntries,
      ...newEntries.where((e) => !currentEntries.contains(e)),
    ];
    notifyListeners();

    try {
      await repository.addAllToList(items, listName);
      if (listName == 'watchlist') {
        for (final item in items) {
          if (item.canBeNotified) {
            unawaited(repository.toggleNotification(item, autoNotify: true));
          }
        }
      }
      _listPreviews[listName] = await repository.getListPreviews(listName);
      notifyListeners();
    } catch (e) {
      _listEntries[listName] = [...currentEntries];
      notifyListeners();
      rethrow;
    }
  }

  Future<void> removeFromList(MediaItem item, String listName) async {
    final entry = '${item.id}:${item.mediaType.name}';
    final currentEntries =
        _listEntries[listName] ?? await repository.getListEntries(listName);

    _listEntries[listName] = currentEntries.where((e) => e != entry).toList();
    notifyListeners();

    try {
      await repository.removeFromList(item.id, item.mediaType, listName);
      _listPreviews[listName] = await repository.getListPreviews(listName);
      notifyListeners();
    } catch (e) {
      _listEntries[listName] = [...currentEntries];
      notifyListeners();
      rethrow;
    }
  }

  /// Moves (or copies when [keepSource] is true) [items] from [fromList] to
  /// [toList], preserving their order and skipping duplicates in [toList].
  Future<void> moveItems(
    List<MediaItem> items,
    String fromList,
    String toList, {
    bool keepSource = false,
  }) async {
    if (items.isEmpty || fromList == toList) return;

    final currentTo =
        _listEntries[toList] ?? await repository.getListEntries(toList);
    final currentFrom = keepSource
        ? const <String>[]
        : (_listEntries[fromList] ?? await repository.getListEntries(fromList));

    final itemEntries = items
        .map((item) => '${item.id}:${item.mediaType.name}')
        .toList();
    final itemEntrySet = itemEntries.toSet();
    final addedItems = <MediaItem>[
      for (var i = 0; i < items.length; i++)
        if (!currentTo.contains(itemEntries[i])) items[i],
    ];

    final addedEntries = addedItems
        .map((item) => '${item.id}:${item.mediaType.name}')
        .toSet();
    final removedWithIndices = <(int, String)>[
      if (!keepSource)
        for (var i = 0; i < currentFrom.length; i++)
          if (itemEntrySet.contains(currentFrom[i])) (i, currentFrom[i]),
    ];

    _listEntries[toList] = [
      ...currentTo,
      ...itemEntries.where((e) => !currentTo.contains(e)),
    ];
    if (!keepSource) {
      _listEntries[fromList] = currentFrom
          .where((e) => !itemEntrySet.contains(e))
          .toList();
    }
    notifyListeners();

    try {
      if (keepSource) {
        await repository.addAllToList(items, toList);
      } else {
        await repository.moveItems(items, fromList, toList);
      }
      if (toList == 'watchlist') {
        for (final item in addedItems) {
          if (item.canBeNotified) {
            unawaited(repository.toggleNotification(item, autoNotify: true));
          }
        }
      }
      _listPreviews[toList] = await repository.getListPreviews(toList);
      if (!keepSource) {
        _listPreviews[fromList] = await repository.getListPreviews(fromList);
      }
      notifyListeners();
    } catch (e) {
      _listEntries[toList] = (_listEntries[toList] ?? const <String>[])
          .where((entry) => !addedEntries.contains(entry))
          .toList();
      if (!keepSource) {
        final restoredFrom = List<String>.from(
          _listEntries[fromList] ?? const <String>[],
        );
        for (final (index, entry) in removedWithIndices) {
          if (!restoredFrom.contains(entry)) {
            restoredFrom.insert(index.clamp(0, restoredFrom.length), entry);
          }
        }
        _listEntries[fromList] = restoredFrom;
      }
      notifyListeners();
      rethrow;
    }
  }

  Future<void> createList(String name) async {
    await repository.createList(name);
    await loadListNames();
    _listEntries[name] = await repository.getListEntries(name);
    _listPreviews[name] = await repository.getListPreviews(name);
    notifyListeners();
  }

  Future<void> deleteList(String name) async {
    await repository.deleteList(name);
    await loadListNames();
    _listEntries.remove(name);
    _listPreviews.remove(name);
    notifyListeners();
  }

  Future<void> updateListOrder(
    String listName,
    List<String> orderedEntries,
  ) async {
    await repository.updateListOrder(listName, orderedEntries);
    _listEntries[listName] = orderedEntries;
    _listPreviews[listName] = await repository.getListPreviews(listName);
    notifyListeners();
  }

  String getShareLinkForList(String listName) {
    final entries = _listEntries[listName] ?? [];
    if (entries.isEmpty) return '';
    final sharedEntries = ListShareCodec.parseEntries(entries);
    return ListShareCodec.createShareUrl(
      listName: listName,
      entries: sharedEntries,
    );
  }

  /// Number of entries in [listName] that are not shared: manually added
  /// media (`id <= 0`) are local-only and dropped from the share link (#567).
  int manualEntryCountForList(String listName) {
    final entries = _listEntries[listName] ?? [];
    return ListShareCodec.countUnshareable(
      ListShareCodec.parseEntries(entries),
    );
  }

  String getCustomSchemeShareLinkForList(String listName) {
    final entries = _listEntries[listName] ?? [];
    if (entries.isEmpty) return '';
    final sharedEntries = ListShareCodec.parseEntries(entries);
    return ListShareCodec.createShareUrl(
      listName: listName,
      entries: sharedEntries,
      customScheme: true,
    );
  }

  /// Creates (or completes) the list [name] with [entries].
  ///
  /// Titles already known locally are added with their cached metadata: a
  /// placeholder would overwrite their cached title and poster.
  Future<void> importSharedEntries(
    String name,
    List<SharedMediaEntry> entries,
  ) async {
    final cached = entries.isEmpty
        ? const <MediaItem?>[]
        : await repository.getCachedMediaItems([
            for (final e in entries) (e.id, e.type),
          ]);
    final items = [
      for (var i = 0; i < entries.length; i++)
        cached[i] ??
            MediaItem(
              id: entries[i].id,
              title: '',
              overview: '',
              releaseDate: '',
              mediaType: entries[i].type,
            ),
    ];
    await repository.createList(name);
    await repository.addAllToList(items, name);
    _listNames = await repository.getAllListNames();
    if (name == 'watchlist') {
      await loadWatchlist();
    }
    // Notifies once, with the names, entries and previews in place.
    await loadAllListEntries();
  }

  /// [importSharedEntries] from raw `id:type` entries.
  Future<void> importList(String name, List<String> entries) =>
      importSharedEntries(name, ListShareCodec.parseEntries(entries));

  List<String> getListEntriesCached(String listName) {
    return _listEntries[listName] ?? [];
  }

  @override
  List<MediaItemPreview> getPreviewsForList(String name) {
    return _listPreviews[name] ?? [];
  }

  int getListItemCount(String name) {
    return _listEntries[name]?.length ?? 0;
  }

  static MediaType listEntryType(String entry) =>
      entry.endsWith(':tv') ? MediaType.tv : MediaType.movie;

  @override
  List<String> getListEntriesOfType(String listName, MediaType? type) {
    final entries = _listEntries[listName] ?? const <String>[];
    if (type == null) return entries;
    return entries.where((entry) => listEntryType(entry) == type).toList();
  }

  int countListEntries(MediaType? type) {
    var count = 0;
    for (final name in _listNames) {
      count += getListEntriesOfType(name, type).length;
    }
    return count;
  }

  @override
  Future<List<MediaItemPreview>> loadListPreviewsOfType(
    String listName,
    MediaType type, {
    int limit = 3,
  }) async {
    final entries = _listEntries[listName] ?? const <String>[];
    var found = 0;
    var depth = 0;
    for (var i = 0; i < entries.length && found < limit; i++) {
      if (listEntryType(entries[i]) == type) {
        found++;
        depth = i + 1;
      }
    }
    if (depth == 0) return const [];
    final previews = await repository.getListPreviews(listName, limit: depth);
    return previews
        .where((preview) => preview.type == type.name)
        .take(limit)
        .toList();
  }
}

import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/navigation/app_tab.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/utils/release_status.dart';
import 'package:mediavore/core/utils/safe_file_name.dart';
import 'package:mediavore/core/widgets/app_dialog.dart';
import 'package:mediavore/core/widgets/app_message.dart';
import 'package:mediavore/core/widgets/app_tap_target.dart';
import 'package:mediavore/core/widgets/empty_state.dart';
import 'package:mediavore/core/widgets/media_poster_card.dart';
import 'package:mediavore/features/library/presentation/utils/list_entry.dart';
import 'package:mediavore/features/library/presentation/widgets/list_display_mode_sheet.dart';
import 'package:mediavore/features/library/presentation/widgets/list_media_grid_item.dart';
import 'package:mediavore/features/library/presentation/widgets/list_media_tile.dart';
import 'package:mediavore/features/library/presentation/widgets/list_move_copy_sheet.dart';
import 'package:mediavore/features/library/presentation/widgets/list_saga_grid_item.dart';
import 'package:mediavore/features/library/presentation/widgets/list_saga_tile.dart';
import 'package:mediavore/features/library/presentation/widgets/list_share_sheet.dart';
import 'package:mediavore/features/library/presentation/widgets/list_sort_sheet.dart';
import 'package:mediavore/features/library/presentation/widgets/lists_overview.dart';
import 'package:mediavore/features/media_details/presentation/pages/media_detail_page.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mediavore/features/settings/presentation/providers/settings_provider.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:reorderable_grid_view/reorderable_grid_view.dart';
import 'package:share_plus/share_plus.dart';

/// Page of a single list (design v1.5): sort, display mode (grid 2/3/4 or list),
/// selection, reordering, sharing and deletion.
class ListPage extends StatefulWidget {
  const ListPage({
    super.key,
    this.initialList = kWatchlistName,
    this.typeFilter,
    this.scrollController,
    this.onSearch,
  });

  /// The list to display. Defaults to the watchlist.
  final String initialList;

  /// Restricts the display to one media type (from the Library tab).
  final MediaType? typeFilter;

  /// Optional external scroll controller.
  final ScrollController? scrollController;

  /// Optional search callback (for legacy compatibility).
  final VoidCallback? onSearch;

  @override
  State<ListPage> createState() => ListPageState();
}

/// Backwards compatibility alias for [ListPage].
typedef SavedMediaPage = ListPage;

/// Backwards compatibility alias for [ListPageState].
typedef SavedMediaPageState = ListPageState;

class ListPageState extends State<ListPage> {
  static const double _gridPadding = 16.0;

  late String _selectedList;
  ListSortMethod _sortMethod = ListSortMethod.manual;
  bool _isReversed = false;
  int _shuffleSeed = 42;

  bool _isEditMode = false;
  final Set<String> _selectedItems = <String>{};
  final Set<int> _expandedSagaIds = <int>{};

  List<MediaItem> _currentItems = [];
  String? _currentItemsList;
  Future<List<MediaItem>>? _savedMediaFuture;

  late final ScrollController _scrollController;
  final GlobalKey _qrKey = GlobalKey();
  double _gridDragDistance = 0;

  @override
  void initState() {
    super.initState();
    _selectedList = widget.initialList;
    _scrollController = widget.scrollController ?? ScrollController();
    loadSavedMedia();
  }

  @override
  void didUpdateWidget(ListPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialList != widget.initialList) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
      setState(() {
        _selectedList = widget.initialList;
        _currentItems.clear();
        _currentItemsList = null;
        _sortMethod = ListSortMethod.manual;
        _isReversed = false;
        _isEditMode = false;
        _selectedItems.clear();
        _expandedSagaIds.clear();
      });
      loadSavedMedia();
    }
  }

  @override
  void dispose() {
    if (widget.scrollController == null) {
      _scrollController.dispose();
    }
    super.dispose();
  }

  Future<void> _pullToRefresh() async {
    await loadSavedMedia(forceRefresh: true);
    try {
      await _savedMediaFuture;
    } catch (_) {}
  }

  Future<void> loadSavedMedia({bool forceRefresh = false}) async {
    if (!mounted) return;

    if (forceRefresh) {
      context.read<SearchProvider>().setOffline(false);
    }

    setState(() {
      _savedMediaFuture = _fetchSavedMedia();
    });
  }

  Future<List<MediaItem>> _fetchSavedMedia() async {
    final requestedList = _selectedList;
    final provider = context.read<SearchProvider>();
    final repository = provider.repository;

    final entries = await repository.getListEntries(requestedList);
    final localItems = await repository.getListPreviews(
      requestedList,
      limit: 1000,
    );

    // Read after the awaits: list page mounts during initState, where
    // depending on inherited widgets is forbidden.
    if (!mounted) return const [];
    final l10n = context.l10n;

    List<MediaItem> items;
    if (provider.isOffline) {
      items = entries.map((entry) {
        final parts = entry.split(':');
        final id = int.parse(parts[0]);
        final typeStr = parts.length > 1 ? parts[1] : 'movie';
        final type = typeStr == 'tv' ? MediaType.tv : MediaType.movie;

        final local = localItems.firstWhere(
          (l) => l.id == id && l.type == type.name,
          orElse: () => MediaItemPreview(
            id: id,
            title: l10n.commonUnknown,
            type: typeStr,
          ),
        );

        return MediaItem(
          id: local.id,
          title: local.title,
          overview: '',
          releaseDate: '',
          mediaType: type,
          posterPath: local.posterPath,
        );
      }).toList();
    } else {
      final itemFutures = entries.map((entry) async {
        try {
          final parts = entry.split(':');
          final id = int.parse(parts[0]);
          final typeStr = parts.length > 1 ? parts[1] : 'movie';
          final type = typeStr == 'tv' ? MediaType.tv : MediaType.movie;

          try {
            final details = await provider.getMediaDetails(id, type);
            return details.item;
          } catch (_) {
            final local = localItems.firstWhere(
              (l) => l.id == id && l.type == typeStr,
              orElse: () => MediaItemPreview(
                id: id,
                title: l10n.commonUnknown,
                type: typeStr,
              ),
            );
            return MediaItem(
              id: local.id,
              title: local.title,
              overview: '',
              releaseDate: '',
              mediaType: type,
              posterPath: local.posterPath,
            );
          }
        } catch (_) {
          return const MediaItem(
            id: 0,
            title: 'Error',
            overview: '',
            releaseDate: '',
          );
        }
      });
      items = (await Future.wait(
        itemFutures,
      )).where((item) => item.id != 0).toList();
    }

    if (mounted) {
      unawaited(provider.loadAllSeenStatus());
    }

    if (requestedList == _selectedList) {
      _currentItems = items;
      _currentItemsList = requestedList;
    }
    return items;
  }

  List<MediaItem> _getFilteredAndSortedItems(
    List<MediaItem> items,
    SettingsProvider settings,
  ) {
    List<MediaItem> result = List.from(items);

    final typeFilter = widget.typeFilter;
    if (typeFilter != null) {
      result = result.where((item) => item.mediaType == typeFilter).toList();
    }

    if (settings.hideNonReleased) {
      final now = DateTime.now();
      result = result.where((item) => isReleased(item, now)).toList();
    }

    switch (_sortMethod) {
      case ListSortMethod.releaseDate:
        result.sort((a, b) => a.releaseDate.compareTo(b.releaseDate));
        break;
      case ListSortMethod.shuffle:
        // Stable shuffle: uses fixed _shuffleSeed so rebuilding the widget does
        // not reshuffle the list.
        final random = Random(_shuffleSeed);
        result.shuffle(random);
        break;
      case ListSortMethod.manual:
        break;
    }

    if (_isReversed) {
      result = result.reversed.toList();
    }

    return result;
  }

  Future<void> _removeSelectedItems() async {
    final provider = context.read<SearchProvider>();
    final l10n = context.l10n;

    final selectedKeys = Set<String>.from(_selectedItems);
    final count = selectedKeys.length;
    if (count == 0) return;

    // Capture items with their positions in _currentItems to allow exact Undo
    final removedWithIndices = <(int, MediaItem)>[];
    for (var i = 0; i < _currentItems.length; i++) {
      final item = _currentItems[i];
      if (selectedKeys.contains('${item.id}:${item.mediaType.name}')) {
        removedWithIndices.add((i, item));
      }
    }

    setState(() {
      _currentItems.removeWhere(
        (item) => selectedKeys.contains('${item.id}:${item.mediaType.name}'),
      );
      _isEditMode = false;
      _selectedItems.clear();
    });

    for (final (_, item) in removedWithIndices) {
      await provider.removeFromList(item, _selectedList);
    }

    unawaited(loadSavedMedia());

    // Unified action feedback with Undo (#302 / #312 amendment)
    showAppMessage(
      l10n.listsRemovedNotification(count),
      actionLabel: l10n.commonUndo,
      onAction: () async {
        final restored = List<MediaItem>.from(_currentItems);
        for (final (index, item) in removedWithIndices) {
          final insertAt = index.clamp(0, restored.length);
          restored.insert(insertAt, item);
          await provider.toggleInList(item, _selectedList);
        }
        final ordered = restored
            .map((e) => '${e.id}:${e.mediaType.name}')
            .toList();
        await provider.updateListOrder(_selectedList, ordered);
        if (mounted) {
          unawaited(loadSavedMedia());
        }
      },
    );
  }

  Future<void> _moveOrCopySelectedItems() async {
    final provider = context.read<SearchProvider>();
    final l10n = context.l10n;
    final sourceList = _selectedList;

    final selectedKeys = Set<String>.from(_selectedItems);
    if (selectedKeys.isEmpty) return;

    final result = await showListMoveCopySheet(
      context,
      currentList: sourceList,
      listNames: provider.listNames,
    );
    if (result == null || !mounted) return;

    final selectedItems = <MediaItem>[
      for (final item in _currentItems)
        if (selectedKeys.contains('${item.id}:${item.mediaType.name}')) item,
    ];
    if (selectedItems.isEmpty) return;

    final targetList = result.targetList;
    final keepSource = result.keepSource;
    final targetDisplayName = listDisplayName(l10n, targetList);
    final previousSourceOrder = _currentItems
        .map((e) => '${e.id}:${e.mediaType.name}')
        .toList();
    final previousTargetEntries = Set<String>.from(
      provider.getListEntriesCached(targetList),
    );
    final newlyAddedItems = selectedItems
        .where(
          (item) => !previousTargetEntries.contains(
            '${item.id}:${item.mediaType.name}',
          ),
        )
        .toList();

    setState(() {
      if (!keepSource) {
        _currentItems.removeWhere(
          (item) => selectedKeys.contains('${item.id}:${item.mediaType.name}'),
        );
      }
      _isEditMode = false;
      _selectedItems.clear();
    });

    await provider.moveItems(
      selectedItems,
      sourceList,
      targetList,
      keepSource: keepSource,
    );
    if (!mounted) return;
    unawaited(loadSavedMedia());

    final count = selectedItems.length;
    final message = keepSource
        ? l10n.listsCopiedNotification(count, targetDisplayName)
        : l10n.listsMovedNotification(count, targetDisplayName);

    showAppMessage(
      message,
      actionLabel: l10n.commonUndo,
      onAction: () async {
        for (final item in newlyAddedItems) {
          await provider.removeFromList(item, targetList);
        }
        if (!keepSource) {
          await provider.addAllToList(selectedItems, sourceList);
          await provider.updateListOrder(sourceList, previousSourceOrder);
        }
        if (mounted) {
          unawaited(loadSavedMedia());
        }
      },
    );
  }

  void _toggleSelectAll(List<MediaItem> visibleItems) {
    final visibleKeys = visibleItems
        .map((item) => '${item.id}:${item.mediaType.name}')
        .toSet();

    setState(() {
      if (_selectedItems.containsAll(visibleKeys)) {
        _selectedItems.removeAll(visibleKeys);
      } else {
        _selectedItems.addAll(visibleKeys);
      }
    });
  }

  void _toggleItemSelection(MediaItem item) {
    final key = '${item.id}:${item.mediaType.name}';
    setState(() {
      if (_selectedItems.contains(key)) {
        _selectedItems.remove(key);
      } else {
        _selectedItems.add(key);
      }
    });
  }

  void _toggleSagaExpanded(int collectionId) {
    // Expanding the first saga (or collapsing the last one) in manual sort
    // swaps the reorderable grid for a sliver grid: the new scrollable starts
    // at 0, so carry the offset over.
    final offset = _scrollController.hasClients
        ? _scrollController.offset
        : null;
    setState(() {
      if (!_expandedSagaIds.remove(collectionId)) {
        _expandedSagaIds.add(collectionId);
      }
    });
    if (offset == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final position = _scrollController.position;
      _scrollController.jumpTo(
        offset.clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    });
  }

  void _toggleEntrySelection(ListEntry entry) {
    switch (entry) {
      case SingleListEntry(:final item):
        _toggleItemSelection(item);
      case SagaListEntry(:final movies):
        final keys = movies
            .map((m) => '${m.id}:${m.mediaType.name}')
            .toList(growable: false);
        setState(() {
          if (_selectedItems.containsAll(keys)) {
            _selectedItems.removeAll(keys);
          } else {
            _selectedItems.addAll(keys);
          }
        });
    }
  }

  void _enterEditModeWithEntry(ListEntry entry) {
    setState(() {
      _isEditMode = true;
      for (final item in entry.items) {
        _selectedItems.add('${item.id}:${item.mediaType.name}');
      }
    });
  }

  Future<void> _openMediaDetail(MediaItem item) async {
    await MediaDetailPage.show(context, item);
    unawaited(loadSavedMedia());
  }

  Future<void> _onReorderEntries(
    List<ListEntry> entries,
    SearchProvider provider,
    int oldIndex,
    int newIndex,
  ) async {
    setState(() {
      _currentItems = reorderCurrentItemsByEntry(
        allItems: _currentItems,
        visibleEntries: entries,
        oldIndex: oldIndex,
        newIndex: newIndex,
      );
    });

    final orderedEntries = _currentItems
        .map((e) => '${e.id}:${e.mediaType.name}')
        .toList();
    await provider.updateListOrder(_selectedList, orderedEntries);
  }

  String _getOrderText(AppLocalizations l10n) {
    final base = switch (_sortMethod) {
      ListSortMethod.manual => l10n.listsSortOrderManual,
      ListSortMethod.releaseDate => l10n.listsSortOrderReleaseDate,
      ListSortMethod.shuffle => l10n.listsSortOrderShuffle,
    };
    return _isReversed ? l10n.listsSortOrderReversed(base) : base;
  }

  Future<void> _shareQRCodeImage() async {
    final l10n = context.l10n;
    try {
      final boundary =
          _qrKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;

      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final buffer = byteData.buffer.asUint8List();
      final tempDir = await getTemporaryDirectory();
      final file = await File(
        '${tempDir.path}/mediavore_qr_${safeFileNamePart(_selectedList)}.png',
      ).create();
      await file.writeAsBytes(buffer);

      final message = l10n.listsQrShareMessage(_selectedList);
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], text: message),
      );
    } catch (e) {
      if (mounted) {
        showAppMessage(l10n.listsQrShareError('$e'));
      }
    }
  }

  void _shareWebLink() {
    final provider = context.read<SearchProvider>();
    final link = provider.getShareLinkForList(_selectedList);
    SharePlus.instance.share(
      ShareParams(
        text: context.l10n.listsShareLinkMessage(_selectedList, link),
      ),
    );
  }

  Future<void> _showDeleteListConfirm() async {
    final l10n = context.l10n;
    final provider = context.read<SearchProvider>();

    final confirmed = await showAppDialog<bool>(
      context: context,
      title: l10n.listsDeleteList,
      message: l10n.listsDeleteListMessage(_selectedList),
      actions: [
        AppDialogAction(label: l10n.commonCancel, value: false),
        AppDialogAction(label: l10n.commonDelete, value: true, danger: true),
      ],
    );

    if (confirmed == true && mounted) {
      final toDelete = _selectedList;
      await provider.deleteList(toDelete);
      if (mounted) {
        Navigator.pop(context); // pop list page back to library
      }
    }
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    int itemCount,
    List<MediaItem> visibleItems,
  ) {
    final l10n = context.l10n;
    final colors = context.appColors;

    if (_isEditMode) {
      final allSelected =
          visibleItems.isNotEmpty &&
          visibleItems.every(
            (item) =>
                _selectedItems.contains('${item.id}:${item.mediaType.name}'),
          );

      return AppBar(
        leading: AppTapTarget(
          tooltip: l10n.commonCancel,
          onTap: () {
            setState(() {
              _isEditMode = false;
              _selectedItems.clear();
            });
          },
          child: const Center(child: Icon(Icons.close)),
        ),
        title: Text(
          l10n.listsSelectedCount(_selectedItems.length),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          AppTapTarget(
            tooltip: allSelected ? l10n.listsDeselectAll : l10n.listsSelectAll,
            onTap: () => _toggleSelectAll(visibleItems),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12.0),
                child: Text(
                  allSelected ? l10n.listsDeselectAll : l10n.listsSelectAll,
                  style: TextStyle(
                    color: colors.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
          AppTapTarget(
            tooltip: l10n.listsMoveOrCopy,
            onTap: _selectedItems.isEmpty ? null : _moveOrCopySelectedItems,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: Icon(
                  Icons.drive_file_move,
                  size: 22,
                  color: _selectedItems.isEmpty
                      ? colors.text2.withValues(alpha: 0.5)
                      : colors.primary,
                ),
              ),
            ),
          ),
          AppTapTarget(
            tooltip: l10n.listsRemove,
            onTap: _selectedItems.isEmpty ? null : _removeSelectedItems,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12.0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.delete,
                      size: 20,
                      color: _selectedItems.isEmpty
                          ? colors.text2.withValues(alpha: 0.5)
                          : colors.danger,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      l10n.listsRemove,
                      style: TextStyle(
                        color: _selectedItems.isEmpty
                            ? colors.text2.withValues(alpha: 0.5)
                            : colors.danger,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }

    final displayName = listDisplayName(l10n, _selectedList);
    final orderText = _getOrderText(l10n);
    final subtitle = l10n.listsHeaderSubtitle(itemCount, orderText);

    return AppBar(
      leading: AppTapTarget(
        tooltip: l10n.commonCancel,
        onTap: () => Navigator.maybePop(context),
        child: const Center(child: Icon(Icons.arrow_back)),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.normal,
              color: colors.text2,
            ),
          ),
        ],
      ),
      actions: [
        // Sort button (44 dp visible, 48 dp touch target)
        AppTapTarget(
          tooltip: l10n.listsSortOptions,
          onTap: () {
            showListSortSheet(
              context,
              currentMethod: _sortMethod,
              isReversed: _isReversed,
              onMethodChanged: (method) {
                setState(() {
                  _sortMethod = method;
                  if (method == ListSortMethod.shuffle) {
                    _shuffleSeed = DateTime.now().millisecondsSinceEpoch;
                  }
                });
              },
              onReversedChanged: (reversed) {
                setState(() => _isReversed = reversed);
              },
            );
          },
          child: const SizedBox(
            width: 44,
            height: 44,
            child: Center(child: Icon(Icons.swap_vert)),
          ),
        ),
        // Display mode button (44 dp visible, 48 dp touch target)
        Consumer<SettingsProvider>(
          builder: (context, settings, _) {
            final isList = settings.displayMode == DisplayMode.list;
            return AppTapTarget(
              tooltip: l10n.listsDisplayOptions,
              onTap: () {
                showListDisplayModeSheet(
                  context,
                  currentMode: settings.displayMode,
                  currentGridSize: settings.gridSize.round(),
                  stackSagas: settings.stackSagas,
                  onChanged: (mode, size) {
                    settings.setDisplayMode(mode);
                    settings.setGridSize(size.toDouble());
                  },
                  onStackSagasChanged: settings.setStackSagas,
                );
              },
              child: SizedBox(
                width: 44,
                height: 44,
                child: Center(
                  child: Icon(isList ? Icons.view_list : Icons.grid_view),
                ),
              ),
            );
          },
        ),
        // More menu (44 dp visible, 48 dp touch target)
        PopupMenuButton<String>(
          key: const Key('lists_more_actions'),
          tooltip: l10n.listsMoreActions,
          icon: const SizedBox(
            width: 44,
            height: 44,
            child: Center(child: Icon(Icons.more_vert)),
          ),
          onSelected: (value) {
            switch (value) {
              case 'share':
                final provider = context.read<SearchProvider>();
                showListShareSheet(
                  context,
                  listName: displayName,
                  shareLink: provider.getShareLinkForList(_selectedList),
                  manualCount: provider.manualEntryCountForList(_selectedList),
                  qrKey: _qrKey,
                  onShareQrImage: _shareQRCodeImage,
                  onShareWebLink: _shareWebLink,
                );
                break;
              case 'select':
                setState(() {
                  _isEditMode = true;
                });
                break;
              case 'delete':
                _showDeleteListConfirm();
                break;
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'share',
              child: ListTile(
                leading: const Icon(Icons.share),
                title: Text(l10n.listsActionShare),
                contentPadding: EdgeInsets.zero,
              ),
            ),
            PopupMenuItem(
              value: 'select',
              child: ListTile(
                leading: const Icon(Icons.checklist),
                title: Text(l10n.listsActionSelect),
                contentPadding: EdgeInsets.zero,
              ),
            ),
            if (_selectedList != kWatchlistName)
              PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  leading: Icon(Icons.delete, color: colors.danger),
                  title: Text(
                    l10n.listsDeleteList,
                    style: TextStyle(color: colors.danger),
                  ),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final l10n = context.l10n;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: EmptyState(
          icon: Icons.movie_outlined,
          title: l10n.listsEmpty,
          actionLabel: l10n.listsFillBySwiping,
          actionIcon: Icons.explore,
          onAction: () {
            context.read<SearchProvider>().setSelectedTab(AppTab.discover);
            Navigator.maybePop(context);
          },
        ),
      ),
    );
  }

  /// Builds one grid cell. In a [ReorderableGridView] ([reorderable]) the
  /// long press belongs to the grid (drag, or edit mode on a short drag), so
  /// the cell must not claim it.
  Widget _buildGridEntry(
    ListEntry entry,
    SearchProvider provider, {
    bool reorderable = false,
  }) {
    switch (entry) {
      case SingleListEntry(:final item):
        final isSelected = _selectedItems.contains(
          '${item.id}:${item.mediaType.name}',
        );
        return ListMediaGridItem(
          key: ValueKey(entry.key),
          item: item,
          provider: provider,
          isSelected: isSelected,
          isEditMode: _isEditMode,
          onTap: () {
            if (_isEditMode) {
              _toggleItemSelection(item);
            } else {
              unawaited(_openMediaDetail(item));
            }
          },
          onLongPress: _isEditMode || reorderable
              ? null
              : () => _enterEditModeWithEntry(entry),
        );
      case SagaListEntry():
        final allSelected = entry.movies.every(
          (m) => _selectedItems.contains('${m.id}:${m.mediaType.name}'),
        );
        return ListSagaGridItem(
          key: ValueKey(entry.key),
          entry: entry,
          provider: provider,
          isSelected: allSelected,
          isEditMode: _isEditMode,
          onTap: () {
            if (_isEditMode) {
              _toggleEntrySelection(entry);
            } else {
              _toggleSagaExpanded(entry.collectionId);
            }
          },
          onLongPress: _isEditMode || reorderable
              ? null
              : () => _enterEditModeWithEntry(entry),
        );
    }
  }

  Widget _buildGridView(
    List<ListEntry> entries,
    SearchProvider provider,
    SettingsProvider settings,
  ) {
    final columns = settings.gridSize.round().clamp(2, 4);

    return LayoutBuilder(
      builder: (context, constraints) {
        final gridDelegate = MediaPosterCard.gridDelegate(
          context: context,
          width: constraints.maxWidth - 2 * _gridPadding,
          crossAxisCount: columns,
        );

        final canReorder =
            _sortMethod == ListSortMethod.manual &&
            !_isReversed &&
            !entries.any(
              (e) =>
                  e is SagaListEntry &&
                  _expandedSagaIds.contains(e.collectionId),
            );

        if (!canReorder) {
          final slivers = <Widget>[];
          final collapsedBatch = <ListEntry>[];

          void flushCollapsedBatch() {
            if (collapsedBatch.isEmpty) return;
            final batch = List<ListEntry>.from(collapsedBatch);
            collapsedBatch.clear();
            slivers.add(
              SliverGrid(
                gridDelegate: gridDelegate,
                delegate: SliverChildBuilderDelegate(
                  (context, index) => _buildGridEntry(batch[index], provider),
                  childCount: batch.length,
                ),
              ),
            );
          }

          for (final entry in entries) {
            if (entry is SagaListEntry &&
                _expandedSagaIds.contains(entry.collectionId)) {
              flushCollapsedBatch();
              slivers.add(
                SliverToBoxAdapter(
                  child: ListSagaGridHeader(
                    key: ValueKey('${entry.key}_header'),
                    entry: entry,
                    provider: provider,
                    isEditMode: _isEditMode,
                    selectedItems: _selectedItems,
                    onCollapse: () => _toggleSagaExpanded(entry.collectionId),
                    onToggleSelectEntry: () => _toggleEntrySelection(entry),
                  ),
                ),
              );
              slivers.add(
                SliverGrid(
                  gridDelegate: gridDelegate,
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final movie = entry.movies[index];
                    final isSelected = _selectedItems.contains(
                      '${movie.id}:${movie.mediaType.name}',
                    );
                    return ListMediaGridItem(
                      key: ValueKey(
                        '${entry.key}_${movie.id}_${movie.mediaType.name}',
                      ),
                      item: movie,
                      provider: provider,
                      isSelected: isSelected,
                      isEditMode: _isEditMode,
                      onTap: () {
                        if (_isEditMode) {
                          _toggleItemSelection(movie);
                        } else {
                          unawaited(_openMediaDetail(movie));
                        }
                      },
                      onLongPress: _isEditMode
                          ? null
                          : () =>
                                _enterEditModeWithEntry(SingleListEntry(movie)),
                    );
                  }, childCount: entry.movies.length),
                ),
              );
            } else {
              collapsedBatch.add(entry);
            }
          }
          flushCollapsedBatch();

          return CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            clipBehavior: Clip.none,
            slivers: [
              for (final sliver in slivers)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: _gridPadding,
                    vertical: 6,
                  ),
                  sliver: sliver,
                ),
              const SliverToBoxAdapter(child: SizedBox(height: _gridPadding)),
            ],
          );
        }

        return ReorderableGridView.builder(
          // An explicit controller makes the view non-primary: keep it
          // scrollable when short so pull-to-refresh still works.
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(_gridPadding),
          clipBehavior: Clip.none,
          dragEnabled: !_isEditMode,
          scrollSpeedController: (elapsed, overSize, itemSize) =>
              _gridDragDistance < 12 ? 0 : 5,
          gridDelegate: gridDelegate,
          itemCount: entries.length,
          onDragStart: (_) => _gridDragDistance = 0,
          onDragUpdate: (_, _, delta) => _gridDragDistance += delta.distance,
          onReorder: (oldIndex, newIndex) async {
            if (_gridDragDistance < 12) {
              _enterEditModeWithEntry(entries[oldIndex]);
              return;
            }
            await _onReorderEntries(entries, provider, oldIndex, newIndex);
          },
          itemBuilder: (context, index) =>
              _buildGridEntry(entries[index], provider, reorderable: true),
        );
      },
    );
  }

  Widget _buildListEntry(
    ListEntry entry,
    int index,
    SearchProvider provider, {
    required bool isManualSort,
  }) {
    switch (entry) {
      case SingleListEntry(:final item):
        final isSelected = _selectedItems.contains(
          '${item.id}:${item.mediaType.name}',
        );
        return ListMediaTile(
          key: ValueKey(entry.key),
          index: index,
          item: item,
          provider: provider,
          isEditMode: _isEditMode,
          isSelected: isSelected,
          isManualSort: isManualSort,
          onTap: () {
            if (_isEditMode) {
              _toggleItemSelection(item);
            } else {
              unawaited(_openMediaDetail(item));
            }
          },
          onLongPress: _isEditMode
              ? null
              : () => _enterEditModeWithEntry(entry),
        );
      case SagaListEntry():
        return ListSagaTile(
          key: ValueKey(entry.key),
          index: index,
          entry: entry,
          provider: provider,
          isExpanded: _expandedSagaIds.contains(entry.collectionId),
          isEditMode: _isEditMode,
          selectedItems: _selectedItems,
          isManualSort: isManualSort,
          onToggleExpand: () => _toggleSagaExpanded(entry.collectionId),
          onToggleSelectEntry: () => _toggleEntrySelection(entry),
          onToggleSelectItem: _toggleItemSelection,
          onTapMovie: _openMediaDetail,
          onLongPress: _isEditMode
              ? null
              : () => _enterEditModeWithEntry(entry),
        );
    }
  }

  Widget _buildListView(List<ListEntry> entries, SearchProvider provider) {
    if (_sortMethod != ListSortMethod.manual || _isReversed || _isEditMode) {
      return ListView.builder(
        controller: _scrollController,
        itemCount: entries.length,
        itemBuilder: (context, index) => _buildListEntry(
          entries[index],
          index,
          provider,
          isManualSort: false,
        ),
      );
    }

    return ReorderableListView.builder(
      scrollController: _scrollController,
      itemCount: entries.length,
      clipBehavior: Clip.none,
      buildDefaultDragHandles: false,
      onReorderItem: (oldIndex, newIndex) =>
          _onReorderEntries(entries, provider, oldIndex, newIndex),
      itemBuilder: (context, index) =>
          _buildListEntry(entries[index], index, provider, isManualSort: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SearchProvider>();
    final settings = context.watch<SettingsProvider>();

    return FutureBuilder<List<MediaItem>>(
      future: _savedMediaFuture,
      builder: (context, snapshot) {
        final List<MediaItem> itemsToDisplay;
        if (_currentItemsList == _selectedList && _currentItems.isNotEmpty) {
          itemsToDisplay = _currentItems;
        } else if (snapshot.hasData) {
          itemsToDisplay = snapshot.data!;
        } else {
          itemsToDisplay = _currentItems;
        }

        final filteredItems = _getFilteredAndSortedItems(
          itemsToDisplay,
          settings,
        );
        final entries = groupMoviesBySaga(
          filteredItems,
          enabled: settings.stackSagas,
        );

        return Scaffold(
          appBar: _buildAppBar(context, itemsToDisplay.length, filteredItems),
          body: RefreshIndicator(
            onRefresh: _pullToRefresh,
            child: filteredItems.isEmpty
                ? (snapshot.connectionState == ConnectionState.waiting &&
                          itemsToDisplay.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : LayoutBuilder(
                          builder: (context, constraints) =>
                              SingleChildScrollView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minHeight: constraints.maxHeight,
                                  ),
                                  child: _buildEmptyState(context),
                                ),
                              ),
                        ))
                : (settings.displayMode == DisplayMode.list
                      ? _buildListView(entries, provider)
                      : _buildGridView(entries, provider, settings)),
          ),
        );
      },
    );
  }
}

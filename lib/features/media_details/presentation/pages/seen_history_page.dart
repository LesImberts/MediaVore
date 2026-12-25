import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/domain/entities/seen_item.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/navigation/app_tab.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/utils/formatters.dart';
import 'package:mediavore/core/utils/history_grouping.dart';
import 'package:mediavore/core/utils/tmdb_image_utils.dart';
import 'package:mediavore/core/widgets/app_dialog.dart';
import 'package:mediavore/core/widgets/app_message.dart';
import 'package:mediavore/core/widgets/app_segmented.dart';
import 'package:mediavore/core/widgets/empty_state.dart';
import 'package:mediavore/core/widgets/media_kind.dart';
import 'package:mediavore/core/widgets/media_poster_card.dart';
import 'package:mediavore/core/widgets/scrollable_fill.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/presentation/pages/book_detail_page.dart';
import 'package:mediavore/features/books/presentation/providers/book_library_provider.dart';
import 'package:mediavore/features/media_details/presentation/history_entry.dart';
import 'package:mediavore/features/media_details/presentation/pages/media_detail_page.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:provider/provider.dart';

enum SeenSort { dateDesc, dateAsc, nameAsc, nameDesc }

enum SeenViewMode { history, library }

class SeenHistoryPage extends StatefulWidget {
  const SeenHistoryPage({
    super.key,
    this.kindFilter,
    this.externalTypeFilter = false,
  });

  /// Kind imposed by the host (the Library tab); `null` shows all.
  /// Only read when [externalTypeFilter] is set.
  final MediaKind? kindFilter;

  /// The host owns the type filter: the page follows [kindFilter] and hides
  /// its own type selector.
  final bool externalTypeFilter;

  @override
  State<SeenHistoryPage> createState() => SeenHistoryPageState();
}

class SeenHistoryPageState extends State<SeenHistoryPage> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  SeenSort _currentSort = SeenSort.dateDesc;
  SeenViewMode _viewMode = SeenViewMode.history;
  MediaKind? get _filterKind =>
      widget.externalTypeFilter ? widget.kindFilter : null;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      final query = _searchController.text.trim().toLowerCase();
      if (query != _searchQuery) {
        setState(() => _searchQuery = query);
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void scrollToTop() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );
    }
  }

  bool _matches(String title, MediaKind kind) =>
      (_searchQuery.isEmpty || title.toLowerCase().contains(_searchQuery)) &&
      (_filterKind == null || kind == _filterKind);

  /// Sorts [items] in place by [dateOf] or [titleOf], per [_currentSort].
  void _sort<T>(
    List<T> items, {
    required DateTime Function(T item) dateOf,
    required String Function(T item) titleOf,
  }) {
    switch (_currentSort) {
      case SeenSort.dateDesc:
        items.sort((a, b) => dateOf(b).compareTo(dateOf(a)));
      case SeenSort.dateAsc:
        items.sort((a, b) => dateOf(a).compareTo(dateOf(b)));
      case SeenSort.nameAsc:
        items.sort(
          (a, b) =>
              titleOf(a).toLowerCase().compareTo(titleOf(b).toLowerCase()),
        );
      case SeenSort.nameDesc:
        items.sort(
          (a, b) =>
              titleOf(b).toLowerCase().compareTo(titleOf(a).toLowerCase()),
        );
    }
  }

  List<HistoryEntry> _filterAndSortHistory(List<HistoryEntry> entries) {
    final filtered = [
      for (final entry in entries)
        if (_matches(entry.title, entry.kind)) entry,
    ];
    _sort(filtered, dateOf: (e) => e.date, titleOf: (e) => e.title);
    return filtered;
  }

  List<_LibraryRow> _filterAndSortLibrary(
    List<SeenItem> items,
    List<LibraryBook> books,
  ) {
    final rows = <_LibraryRow>[
      for (final entry in aggregateHistoryLibraryEntries(items))
        if (_matches(
          entry.latestItem.title,
          MediaKind.fromMediaType(entry.latestItem.type),
        ))
          _MediaLibraryRow(entry),
      for (final book in books)
        if (book.reads.isNotEmpty && _matches(book.title, MediaKind.book))
          _BookLibraryRow(book),
    ];
    _sort(rows, dateOf: (r) => r.date, titleOf: (r) => r.title);
    return rows;
  }

  Future<void> _confirmAndDelete(BuildContext context, SeenItem item) async {
    final l10n = context.l10n;
    final confirmed = await showAppDialog<bool>(
      context: context,
      title: l10n.seenRemoveLogTitle,
      message: l10n.seenRemoveLogMessage,
      actions: [
        AppDialogAction(label: l10n.commonCancel, value: false),
        AppDialogAction(label: l10n.commonRemove, value: true, danger: true),
      ],
    );

    if (confirmed == true && item.id != null && context.mounted) {
      await context.read<SearchProvider>().deleteSeenEntry(item.id!);
    }
  }

  Widget _buildLeading(SeenItem item, AppThemeExtension colors) {
    final isTv = item.type == MediaType.tv;
    final hasPoster = item.posterPath != null && item.posterPath!.isNotEmpty;

    if (hasPoster && !Platform.environment.containsKey('FLUTTER_TEST')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: CachedNetworkImage(
          imageUrl: TmdbImageUtils.buildUrl(
            item.posterPath,
            size: TmdbImageSize.w92,
          )!,
          width: 44,
          height: 64,
          fit: BoxFit.cover,
          placeholder: (context, url) => Container(
            width: 44,
            height: 64,
            color: colors.surface2,
            child: const Center(
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
          errorWidget: (context, url, error) => Container(
            width: 44,
            height: 64,
            color: colors.surface2,
            child: Center(
              child: Icon(isTv ? Icons.tv : Icons.movie, color: colors.text2),
            ),
          ),
        ),
      );
    }

    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: colors.surface2,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(
        child: Icon(
          isTv ? Icons.tv : Icons.movie,
          color: colors.primary,
          size: 24,
        ),
      ),
    );
  }

  Widget _buildHistoryEntryRow(
    BuildContext context,
    HistoryEntry entry,
    SearchProvider provider,
    AppThemeExtension colors,
  ) => switch (entry) {
    SeenHistoryEntry(:final item) => _buildHistoryItemRow(
      context,
      item,
      provider,
      colors,
    ),
    BookReadHistoryEntry() => _buildBookReadRow(context, entry, colors),
  };

  String _formatDate(DateTime date) => Formatters.formatSeenDate(
    date,
    Localizations.localeOf(context).toLanguageTag(),
  );

  Widget _bookLeading(LibraryBook book) => SizedBox(
    width: 44,
    child: MediaPosterCard(
      compact: true,
      showType: false,
      data: MediaPosterData(
        title: book.title,
        kind: MediaKind.book,
        imageUrl: book.coverUrl,
      ),
    ),
  );

  Widget _bookTitle(LibraryBook book) => Text(
    book.title,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(fontWeight: FontWeight.w600),
  );

  Future<void> _confirmAndDeleteRead(BookReadHistoryEntry entry) async {
    final l10n = context.l10n;
    final confirmed = await showAppDialog<bool>(
      context: context,
      title: l10n.bookDeleteRead,
      message: l10n.bookDeleteReadMessage(_formatDate(entry.read.finishedAt)),
      actions: [
        AppDialogAction(label: l10n.commonCancel, value: false),
        AppDialogAction(label: l10n.commonRemove, value: true, danger: true),
      ],
    );
    if (confirmed != true || !mounted) return;
    try {
      await context.read<BookLibraryProvider>().deleteRead(entry.read.id);
      if (mounted) showAppMessage(l10n.bookReadDeleted);
    } catch (e) {
      debugPrint('SeenHistoryPage: delete read failed: $e');
    }
  }

  /// « Livre terminé · 512 pages · 2e lecture »: the ordinal only shows for
  /// a book read more than once.
  Widget _buildBookReadRow(
    BuildContext context,
    BookReadHistoryEntry entry,
    AppThemeExtension colors,
  ) {
    final l10n = context.l10n;
    final book = entry.book;
    final pages = book.pageCount;
    final parts = [
      l10n.historyBookFinished,
      if (pages != null && pages > 0) l10n.bookPageCount(pages),
      if (book.readCount > 1) l10n.bookReadOrdinal('${entry.ordinal}'),
      if (_currentSort == SeenSort.nameAsc || _currentSort == SeenSort.nameDesc)
        DateFormat.yMd().format(entry.date),
    ];
    return ListTile(
      key: ValueKey('history_book_read_${entry.read.id}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: _bookLeading(book),
      title: _bookTitle(book),
      subtitle: Text(
        parts.join(' · '),
        style: TextStyle(color: colors.text2, fontSize: 13),
      ),
      trailing: PopupMenuButton<String>(
        key: Key('history_book_menu_${entry.read.id}'),
        tooltip: l10n.listsMoreActions,
        icon: const SizedBox(
          width: 44,
          height: 44,
          child: Center(child: Icon(Icons.more_vert)),
        ),
        onSelected: (action) {
          if (action == 'open') {
            BookDetailPage.showLibraryBook(context, book);
          } else if (action == 'delete') {
            _confirmAndDeleteRead(entry);
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value: 'open',
            child: ListTile(
              leading: const Icon(Icons.open_in_new),
              title: Text(l10n.historyActionOpenDetail),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          PopupMenuItem(
            value: 'delete',
            child: ListTile(
              leading: Icon(Icons.delete, color: colors.danger),
              title: Text(
                l10n.bookDeleteRead,
                style: TextStyle(color: colors.danger),
              ),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
      onTap: () => BookDetailPage.showLibraryBook(context, book),
    );
  }

  /// « Lu n fois · dernière fin le … ».
  Widget _buildBookLibraryRow(
    BuildContext context,
    LibraryBook book,
    AppThemeExtension colors,
  ) {
    final l10n = context.l10n;
    final last = book.lastFinishedAt!;
    return ListTile(
      key: ValueKey('history_book_${book.id}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: _bookLeading(book),
      title: _bookTitle(book),
      subtitle: Text(
        [
          l10n.historyTimesRead(book.readCount),
          l10n.historyLastFinishedOn(_formatDate(last)),
        ].join(' · '),
        style: TextStyle(color: colors.text2, fontSize: 13),
      ),
      onTap: () => BookDetailPage.showLibraryBook(context, book),
    );
  }

  Widget _buildHistoryItemRow(
    BuildContext context,
    SeenItem item,
    SearchProvider provider,
    AppThemeExtension colors,
  ) {
    final l10n = context.l10n;
    final isLiked = provider.likedIds.contains(
      '${item.tmdbId}:${item.type.name}',
    );
    final isTv = item.type == MediaType.tv;

    // Subtitle formatting
    String subtitle = '';
    if (isTv && item.seasonNumber != null && item.episodeNumber != null) {
      subtitle = l10n.historyEpisodeSubtitle(
        item.seasonNumber!,
        item.episodeNumber!,
      );
      if (item.runtime != null && item.runtime! > 0) {
        subtitle += ' · ${formatHistoryDuration(item.runtime)}';
      }
    } else if (item.runtime != null && item.runtime! > 0) {
      subtitle = formatHistoryDuration(item.runtime);
    }

    if (_currentSort == SeenSort.nameAsc || _currentSort == SeenSort.nameDesc) {
      final dateStr = DateFormat.yMd().format(item.seenDate);
      subtitle = subtitle.isNotEmpty ? '$subtitle · $dateStr' : dateStr;
    }

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: _buildLeading(item, colors),
      title: Row(
        children: [
          Expanded(
            child: Text(
              titleOrUnknown(item.title, l10n),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          if (isLiked)
            Padding(
              padding: const EdgeInsets.only(left: 6.0),
              child: Icon(Icons.favorite, size: 16, color: colors.likeHeart),
            ),
        ],
      ),
      subtitle: subtitle.isNotEmpty
          ? Text(subtitle, style: TextStyle(color: colors.text2, fontSize: 13))
          : null,
      trailing: PopupMenuButton<String>(
        key: Key('history_item_menu_${item.id}'),
        tooltip: l10n.listsMoreActions,
        icon: const SizedBox(
          width: 44,
          height: 44,
          child: Center(child: Icon(Icons.more_vert)),
        ),
        onSelected: (action) {
          if (action == 'open') {
            MediaDetailPage.show(
              context,
              MediaItem(
                id: item.tmdbId,
                title: item.title,
                overview: '',
                releaseDate: '',
                mediaType: item.type,
                posterPath: item.posterPath,
              ),
            );
          } else if (action == 'delete') {
            _confirmAndDelete(context, item);
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value: 'open',
            child: ListTile(
              leading: const Icon(Icons.open_in_new),
              title: Text(l10n.historyActionOpenDetail),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          PopupMenuItem(
            value: 'delete',
            child: ListTile(
              leading: Icon(Icons.delete, color: colors.danger),
              title: Text(
                l10n.historyActionDeleteViewing,
                style: TextStyle(color: colors.danger),
              ),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
      onTap: () {
        MediaDetailPage.show(
          context,
          MediaItem(
            id: item.tmdbId,
            title: item.title,
            overview: '',
            releaseDate: '',
            mediaType: item.type,
            posterPath: item.posterPath,
          ),
        );
      },
    );
  }

  Widget _buildLibraryItemRow(
    BuildContext context,
    HistoryLibraryEntry entry,
    SearchProvider provider,
    AppThemeExtension colors,
  ) {
    final l10n = context.l10n;
    final item = entry.latestItem;
    final isLiked = provider.likedIds.contains(
      '${item.tmdbId}:${item.type.name}',
    );
    final isTv = item.type == MediaType.tv;

    String subtitle = '';
    if (isTv) {
      subtitle = l10n.historyTvLibrarySubtitle(
        entry.uniqueEpisodesCount,
        entry.totalEntries,
      );
    } else {
      subtitle = l10n.historyTimesSeen(entry.totalEntries);
    }

    if (_currentSort == SeenSort.nameAsc || _currentSort == SeenSort.nameDesc) {
      final dateStr = DateFormat.yMd().format(item.seenDate);
      subtitle += ' · $dateStr';
    }

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: _buildLeading(item, colors),
      title: Row(
        children: [
          Expanded(
            child: Text(
              titleOrUnknown(item.title, l10n),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          if (isLiked)
            Padding(
              padding: const EdgeInsets.only(left: 6.0),
              child: Icon(Icons.favorite, size: 16, color: colors.likeHeart),
            ),
        ],
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(color: colors.text2, fontSize: 13),
      ),
      trailing: PopupMenuButton<String>(
        key: Key('history_item_menu_${item.id}'),
        tooltip: l10n.listsMoreActions,
        icon: const SizedBox(
          width: 44,
          height: 44,
          child: Center(child: Icon(Icons.more_vert)),
        ),
        onSelected: (action) {
          if (action == 'open') {
            MediaDetailPage.show(
              context,
              MediaItem(
                id: item.tmdbId,
                title: item.title,
                overview: '',
                releaseDate: '',
                mediaType: item.type,
                posterPath: item.posterPath,
              ),
            );
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value: 'open',
            child: ListTile(
              leading: const Icon(Icons.open_in_new),
              title: Text(l10n.historyActionOpenDetail),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
      onTap: () {
        MediaDetailPage.show(
          context,
          MediaItem(
            id: item.tmdbId,
            title: item.title,
            overview: '',
            releaseDate: '',
            mediaType: item.type,
            posterPath: item.posterPath,
          ),
        );
      },
    );
  }

  Widget _buildDayHeader(
    BuildContext context,
    HistoryDayGroup<HistoryEntry> group,
    AppThemeExtension colors,
  ) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).languageCode;
    final dayTitle = formatHistoryDayTitle(
      group.date,
      DateTime.now(),
      locale: locale,
      todayLabel: l10n.historyToday,
      yesterdayLabel: l10n.historyYesterday,
    );

    final countStr = l10n.historyDayHeaderSubtitle(group.itemCount);
    final durationStr = group.hasAnyKnownRuntime
        ? ' · ${formatHistoryDuration(group.totalRuntimeMinutes)}'
        : '';
    final fullHeader = '$dayTitle · $countStr$durationStr';

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      color: colors.surface2.withValues(alpha: 0.5),
      child: Text(
        fullHeader,
        style: TextStyle(
          color: colors.primary,
          fontWeight: FontWeight.bold,
          fontSize: 14,
        ),
      ),
    );
  }

  Widget _buildHeaderControls(
    BuildContext context,
    AppThemeExtension colors,
    AppLocalizations l10n,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Search TextField
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: l10n.seenSearchHint,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(30),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            ),
          ),
          const SizedBox(height: 12),
          // Segment: Historique | Bibliothèque + Sort button
          Row(
            children: [
              Expanded(
                child: AppSegmented<SeenViewMode>(
                  segments: [
                    AppSegment(
                      value: SeenViewMode.history,
                      label: l10n.historySegmentHistory,
                    ),
                    AppSegment(
                      value: SeenViewMode.library,
                      label: l10n.historySegmentLibrary,
                    ),
                  ],
                  selected: _viewMode,
                  onChanged: (mode) => setState(() => _viewMode = mode),
                ),
              ),
              const SizedBox(width: 8),
              // Sort menu button (44 dp visible, 48 dp touch target)
              PopupMenuButton<SeenSort>(
                key: const Key('history_sort_button'),
                tooltip: l10n.seenSortBy,
                icon: const SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(child: Icon(Icons.swap_vert)),
                ),
                onSelected: (sort) => setState(() => _currentSort = sort),
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: SeenSort.dateDesc,
                    child: ListTile(
                      title: Text(l10n.historySortRecent),
                      trailing: _currentSort == SeenSort.dateDesc
                          ? Icon(Icons.check, color: colors.primary)
                          : null,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: SeenSort.dateAsc,
                    child: ListTile(
                      title: Text(l10n.historySortOldest),
                      trailing: _currentSort == SeenSort.dateAsc
                          ? Icon(Icons.check, color: colors.primary)
                          : null,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: SeenSort.nameAsc,
                    child: ListTile(
                      title: Text(l10n.historySortTitleAsc),
                      trailing: _currentSort == SeenSort.nameAsc
                          ? Icon(Icons.check, color: colors.primary)
                          : null,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: SeenSort.nameDesc,
                    child: ListTile(
                      title: Text(l10n.historySortTitleDesc),
                      trailing: _currentSort == SeenSort.nameDesc
                          ? Icon(Icons.check, color: colors.primary)
                          : null,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          // Mode reminder line
          Text(
            _viewMode == SeenViewMode.history
                ? l10n.historyModeChronologicalHint
                : l10n.historyModeLibraryHint,
            style: TextStyle(
              color: colors.text2,
              fontSize: 12,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SearchProvider>();
    final allSeenItems = provider.seenItems;
    final books =
        context.watch<BookLibraryProvider?>()?.books ?? const <LibraryBook>[];
    final allEntries = historyEntries(allSeenItems, books);
    final l10n = context.l10n;
    final colors = context.appColors;

    final isHistoryMode = _viewMode == SeenViewMode.history;
    final isDateSort =
        _currentSort == SeenSort.dateDesc || _currentSort == SeenSort.dateAsc;

    final historyFiltered = isHistoryMode
        ? _filterAndSortHistory(allEntries)
        : null;
    final libraryFiltered = !isHistoryMode
        ? _filterAndSortLibrary(allSeenItems, books)
        : null;
    final hasNoMatches = isHistoryMode
        ? historyFiltered!.isEmpty
        : libraryFiltered!.isEmpty;

    final List<HistoryDayGroup<HistoryEntry>> dayGroups =
        (isHistoryMode && isDateSort && historyFiltered != null)
        ? groupHistoryByDay(
            historyFiltered,
            dateOf: (entry) => entry.date,
            runtimeOf: (entry) => entry.runtime,
          )
        : const [];

    return Scaffold(
      appBar: AppBar(title: Text(l10n.seenTitle)),
      body: RefreshIndicator(
        onRefresh: provider.loadAllSeenStatus,
        child: Column(
          children: [
            _buildHeaderControls(context, colors, l10n),
            Expanded(
              child: allEntries.isEmpty
                  ? ScrollableFill(
                      child: EmptyState(
                        icon: Icons.history,
                        title: l10n.seenEmpty,
                        message: l10n.seenEmptyHint,
                        actionLabel: l10n.emptyStateSearchAction,
                        actionIcon: Icons.search,
                        onAction: () => context
                            .read<SearchProvider>()
                            .setSelectedTab(AppTab.discover),
                      ),
                    )
                  : hasNoMatches
                  ? ScrollableFill(
                      child: EmptyState(
                        icon: Icons.search_off,
                        title: l10n.seenNoMatches,
                      ),
                    )
                  : isHistoryMode
                  ? (isDateSort
                        ? ListView.builder(
                            controller: _scrollController,
                            physics: const AlwaysScrollableScrollPhysics(),
                            itemCount: dayGroups.length,
                            itemBuilder: (context, groupIndex) {
                              final group = dayGroups[groupIndex];
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildDayHeader(context, group, colors),
                                  for (final entry in group.items)
                                    _buildHistoryEntryRow(
                                      context,
                                      entry,
                                      provider,
                                      colors,
                                    ),
                                ],
                              );
                            },
                          )
                        : ListView.builder(
                            controller: _scrollController,
                            physics: const AlwaysScrollableScrollPhysics(),
                            itemCount: historyFiltered!.length,
                            itemBuilder: (context, index) {
                              return _buildHistoryEntryRow(
                                context,
                                historyFiltered[index],
                                provider,
                                colors,
                              );
                            },
                          ))
                  : ListView.builder(
                      controller: _scrollController,
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemCount: libraryFiltered!.length,
                      itemBuilder: (context, index) {
                        return switch (libraryFiltered[index]) {
                          _MediaLibraryRow(:final entry) =>
                            _buildLibraryItemRow(
                              context,
                              entry,
                              provider,
                              colors,
                            ),
                          _BookLibraryRow(:final book) => _buildBookLibraryRow(
                            context,
                            book,
                            colors,
                          ),
                        };
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One row of the « Bibliothèque » mode: a TMDB title or a book read at
/// least once.
sealed class _LibraryRow {
  const _LibraryRow();

  DateTime get date;
  String get title;
}

final class _MediaLibraryRow extends _LibraryRow {
  const _MediaLibraryRow(this.entry);

  final HistoryLibraryEntry entry;

  @override
  DateTime get date => entry.latestItem.seenDate;

  @override
  String get title => entry.latestItem.title;
}

final class _BookLibraryRow extends _LibraryRow {
  const _BookLibraryRow(this.book);

  final LibraryBook book;

  @override
  DateTime get date => book.lastFinishedAt!;

  @override
  String get title => book.title;
}

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:mediavore/core/di/injection.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/widgets/app_segmented.dart';
import 'package:mediavore/core/widgets/empty_state.dart';
import 'package:mediavore/core/widgets/media_kind.dart';
import 'package:mediavore/features/books/domain/repositories/book_library_repository.dart';
import 'package:mediavore/features/books/domain/repositories/book_repository.dart';
import 'package:mediavore/features/discovery/presentation/providers/swipe_session_provider.dart';
import 'package:mediavore/features/discovery/presentation/services/swipe_image_prefetcher.dart';
import 'package:mediavore/features/discovery/presentation/widgets/swipe_card.dart';
import 'package:mediavore/features/media_details/presentation/widgets/seen_manager.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mediavore/features/search/presentation/providers/swiper_provider.dart';
import 'package:mediavore/features/search/presentation/widgets/active_filter_chips.dart';
import 'package:mediavore/features/search/presentation/widgets/search_filter_sheet.dart';
import 'package:mediavore/features/settings/presentation/providers/settings_provider.dart';
import 'package:provider/provider.dart';

class SwiperPage extends StatefulWidget {
  final SwiperProvider? customSwiperProvider;

  /// Test seam replacing `precacheImage` in the cover preloader.
  @visibleForTesting
  final Future<void> Function(BuildContext context, String url)? imagePreloader;

  const SwiperPage({super.key, this.customSwiperProvider, this.imagePreloader});

  @override
  State<SwiperPage> createState() => _SwiperPageState();
}

class _SwiperPageState extends State<SwiperPage> {
  late final SwiperProvider _swiper;
  late final bool _ownsSwiper;
  late final SwipeImagePrefetcher _coverPrefetcher;

  @override
  void initState() {
    super.initState();
    if (widget.customSwiperProvider != null) {
      _swiper = widget.customSwiperProvider!;
      _ownsSwiper = false;
      final search = context.read<SearchProvider?>();
      _swiper.libraryProvider ??=
          context.read<LibraryProvider?>() ?? search?.libraryProvider;
      _swiper.searchProvider ??= search;
      _swiper.bookRepository ??= _bookRepository();
      _swiper.bookLibraryRepository ??= _bookLibraryRepository();
    } else {
      _ownsSwiper = true;
      final search = context.read<SearchProvider>();
      final repo = locator.isRegistered<MediaRepository>()
          ? locator<MediaRepository>()
          : search.repository;
      final library =
          context.read<LibraryProvider?>() ?? search.libraryProvider;
      _swiper = SwiperProvider(
        repo,
        libraryProvider: library,
        searchProvider: search,
        bookRepository: _bookRepository(),
        bookLibraryRepository: _bookLibraryRepository(),
      );
    }

    _coverPrefetcher = SwipeImagePrefetcher(load: _preloadCover);
    _swiper.addListener(_onSwiperDeckChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initSwiper();
      _onSwiperDeckChanged();
    });
  }

  /// Loads a cover image into the Flutter image cache, or asks the injected
  /// [SwiperPage.imagePreloader] in tests. Errors keep the placeholder.
  ///
  /// `precacheImage` completes normally even when the image fails, so the
  /// failure is rethrown: the prefetcher then forgets the URL and retries it.
  Future<void> _preloadCover(String url) async {
    final preloader = widget.imagePreloader;
    if (preloader != null) return preloader(context, url);
    Object? failure;
    await precacheImage(
      CachedNetworkImageProvider(url),
      context,
      onError: (error, _) => failure = error,
    );
    if (failure != null) throw failure!;
  }

  /// Prefetches the covers of the current and upcoming candidates, without
  /// blocking the swipe, undo or the build.
  void _onSwiperDeckChanged() {
    if (!mounted) return;
    _coverPrefetcher.prefetch(_swiper.candidates);
  }

  @override
  void dispose() {
    _swiper.removeListener(_onSwiperDeckChanged);
    if (_ownsSwiper) {
      _swiper.dispose();
    }
    super.dispose();
  }

  void _initSwiper() {
    final searchProvider = context.read<SearchProvider>();
    final settingsProvider = context.read<SettingsProvider>();
    // List entries are already stored as "id:type" keys; a type-less legacy
    // entry reads back as "id:movie".
    final existingListKeys = searchProvider.listEntries.values
        .expand((list) => list)
        .toSet();

    final seenKeys = searchProvider.seenItems
        .map((s) => '${s.tmdbId}:${s.type.name}')
        .toSet();

    _swiper.init(
      existingListKeys: existingListKeys,
      seenKeys: seenKeys,
      filters: settingsProvider.swiperFilters,
      filter: context.read<SwipeSessionProvider?>()?.filter,
    );
  }

  BookRepository? _bookRepository() =>
      locator.isRegistered<BookRepository>() ? locator<BookRepository>() : null;

  BookLibraryRepository? _bookLibraryRepository() =>
      locator.isRegistered<BookLibraryRepository>()
      ? locator<BookLibraryRepository>()
      : null;

  void _setKind(MediaKind? kind) {
    context.read<SwipeSessionProvider?>()?.setFilter(kind);
    unawaited(_swiper.setFilter(kind));
  }

  void _applyFilters(SearchFilters newFilters) {
    unawaited(context.read<SettingsProvider>().setSwiperFilters(newFilters));
    unawaited(_swiper.setFilters(newFilters));
  }

  Future<void> _openFilterSheet() async {
    await SearchFilterSheet.show(
      context,
      initialFilters: _swiper.filters,
      showTypeFilter: false,
      showHideSeen: false,
      showExcludedGenres: true,
      showLanguageFilter: true,
      showHideUnreleased: true,
      moviesOnly: true,
      onApply: _applyFilters,
    );
  }

  void _handleSwipeRight(
    SwipeCardCandidate candidate,
    String targetList,
  ) async {
    await _swiper.swipeRight(targetList);
  }

  void _handleSwipeLeft(SwipeCardCandidate candidate) async {
    await _swiper.swipeLeft();
  }

  Future<void> _handleSwipeSeen(
    SwipeCardCandidate candidate,
    bool advanced,
  ) async {
    if (advanced) {
      final result = await showSeenDateTimePickerDialog(
        context,
        item: candidate.item,
        initialDate: DateTime.now(),
      );
      if (!mounted || result == null) return;
      await _swiper.swipeSeen(seenDate: result.date);
    } else {
      await _swiper.swipeSeen();
    }
  }

  void _handleUndo() async {
    await _swiper.undoLastDecision();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<SwiperProvider>.value(
      value: _swiper,
      child: Consumer2<SwiperProvider, SettingsProvider>(
        builder: (context, swiper, settings, _) {
          final theme = Theme.of(context);
          final primary = theme.colorScheme.primary;
          final error = theme.colorScheme.error;
          final searchProvider = context.watch<SearchProvider>();

          final myLists = searchProvider.listNames.isNotEmpty
              ? searchProvider.listNames
              : ['watchlist'];

          final targetList = myLists.contains(settings.swipeTargetList)
              ? settings.swipeTargetList
              : myLists.first;

          final candidate = swiper.currentCandidate;

          return Scaffold(
            appBar: AppBar(
              title: Text(context.l10n.swiperTitle),
              actions: [
                if (swiper.sessionAddedCount > 0 ||
                    swiper.sessionSeenCount > 0 ||
                    swiper.sessionDiscardedCount > 0)
                  Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * 0.52,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(
                              context.l10n.swiperSessionStats(
                                swiper.sessionAddedCount,
                                swiper.sessionSeenCount,
                                swiper.sessionDiscardedCount,
                              ),
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                IconButton(
                  key: const Key('swiper_filter_button'),
                  icon: Badge(
                    isLabelVisible: swiper.filters.activeCount > 0,
                    label: Text('${swiper.filters.activeCount}'),
                    child: const Icon(Icons.tune),
                  ),
                  tooltip: context.l10n.discoveryFiltersTitle,
                  onPressed: _openFilterSheet,
                ),
              ],
            ),
            body: Column(
              children: [
                // All / Movies / Series / Books deck filter.
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: AppSegmented<MediaKind?>(
                    key: const Key('swiper_kind_filter'),
                    segments: [
                      AppSegment(
                        value: null,
                        label: context.l10n.discoverTypeAll,
                        icon: Icons.apps,
                      ),
                      AppSegment(
                        value: MediaKind.movie,
                        label: context.l10n.discoverTypeFilms,
                        icon: MediaKind.movie.icon,
                      ),
                      AppSegment(
                        value: MediaKind.series,
                        label: context.l10n.discoverTypeSeries,
                        icon: MediaKind.series.icon,
                      ),
                      AppSegment(
                        value: MediaKind.book,
                        label: context.l10n.discoverTypeBooks,
                        icon: MediaKind.book.icon,
                      ),
                    ],
                    selected: swiper.filter,
                    onChanged: _setKind,
                  ),
                ),

                // Target list selector header (books always go to "To read").
                if (swiper.filter != MediaKind.book)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.4),
                      border: Border(
                        bottom: BorderSide(color: theme.dividerColor),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.playlist_add, color: primary, size: 20),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '${context.l10n.swiperAddTo} : ',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              key: const Key('swiper_target_list_dropdown'),
                              value: targetList,
                              isExpanded: true,
                              items: myLists.map((name) {
                                final label = name == 'watchlist'
                                    ? context.l10n.listsWatchlist
                                    : name;
                                return DropdownMenuItem<String>(
                                  value: name,
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              }).toList(),
                              onChanged: (newVal) {
                                if (newVal != null && newVal != targetList) {
                                  settings.setSwipeTargetList(newVal);
                                }
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Active Filter Chips
                ActiveFilterChips(
                  filters: swiper.filters,
                  onFilterChanged: _applyFilters,
                  onClearAll: () => _applyFilters(const SearchFilters()),
                ),

                // Card Area
                Expanded(
                  child: swiper.isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : candidate == null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24.0),
                            // The default "Released only" filter is not a user
                            // choice: an exhausted deck with only that filter
                            // shows the plain empty state.
                            child:
                                swiper.filters
                                    .copyWith(hideUnreleased: false)
                                    .hasActiveFilters
                                ? EmptyState(
                                    icon: Icons.filter_alt_off_outlined,
                                    title:
                                        context.l10n.swiperFilteredEmptyTitle,
                                    message:
                                        context.l10n.swiperFilteredEmptyMessage,
                                    actionLabel:
                                        context.l10n.swiperWidenFilters,
                                    actionIcon: Icons.tune,
                                    onAction: _openFilterSheet,
                                  )
                                : EmptyState(
                                    icon: Icons.movie_filter_outlined,
                                    title: context.l10n.swiperEmptyTitle,
                                    message: context.l10n.swiperEmptyMessage,
                                  ),
                          ),
                        )
                      : Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                          child: SwipeCard(
                            key: ValueKey(
                              candidate.isBook
                                  ? 'book_${candidate.book!.openLibraryKey}'
                                  : candidate.isSaga
                                  ? 'saga_${candidate.collectionId}'
                                  : '${candidate.item.mediaType.name}_${candidate.item.id}',
                            ),
                            candidate: candidate,
                            onSwipeRight: () =>
                                _handleSwipeRight(candidate, targetList),
                            onSwipeLeft: () => _handleSwipeLeft(candidate),
                            onSwipeUp: candidate.isBook
                                ? null
                                : () => _handleSwipeSeen(
                                    candidate,
                                    settings.advancedTracking,
                                  ),
                          ),
                        ),
                ),

                // Action Buttons Bar
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        // Discard button (left)
                        IconButton.filledTonal(
                          key: const Key('swiper_discard_button'),
                          icon: const Icon(Icons.close),
                          iconSize: 28,
                          style: IconButton.styleFrom(
                            minimumSize: const Size(56, 56),
                            backgroundColor: error.withValues(alpha: 0.15),
                            foregroundColor: error,
                          ),
                          tooltip: context.l10n.swiperDiscard,
                          onPressed: candidate != null
                              ? () => _handleSwipeLeft(candidate)
                              : null,
                        ),

                        // Undo button
                        IconButton.outlined(
                          key: const Key('swiper_undo_button'),
                          icon: const Icon(Icons.undo),
                          iconSize: 24,
                          style: IconButton.styleFrom(
                            minimumSize: const Size(48, 48),
                          ),
                          tooltip: context.l10n.swiperUndo,
                          onPressed: swiper.canUndo ? _handleUndo : null,
                        ),

                        // Mark as seen button (books have no seen state)
                        if (candidate?.isBook != true)
                          IconButton.filledTonal(
                            key: const Key('swiper_seen_button'),
                            icon: const Icon(Icons.visibility_outlined),
                            iconSize: 24,
                            style: IconButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              backgroundColor: context.appColors.success
                                  .withValues(alpha: 0.15),
                              foregroundColor: context.appColors.success,
                            ),
                            tooltip: settings.advancedTracking
                                ? context.l10n.commonMarkAsSeenWithDots
                                : context.l10n.commonMarkAsSeen,
                            onPressed: candidate != null
                                ? () => _handleSwipeSeen(
                                    candidate,
                                    settings.advancedTracking,
                                  )
                                : null,
                          ),

                        // Add button (right)
                        IconButton.filled(
                          key: const Key('swiper_add_button'),
                          icon: const Icon(Icons.check),
                          iconSize: 28,
                          style: IconButton.styleFrom(
                            minimumSize: const Size(56, 56),
                            backgroundColor: primary,
                            foregroundColor: theme.colorScheme.onPrimary,
                          ),
                          tooltip: context.l10n.swiperAdd,
                          onPressed: candidate != null
                              ? () => _handleSwipeRight(candidate, targetList)
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

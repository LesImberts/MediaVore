import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mediavore/core/domain/entities/manual_media.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/navigation/app_tab.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/widgets/app_message.dart';
import 'package:mediavore/core/widgets/app_segmented.dart';
import 'package:mediavore/core/widgets/app_tap_target.dart';
import 'package:mediavore/core/widgets/filter_chip_row.dart';
import 'package:mediavore/core/widgets/media_poster_card.dart';
import 'package:mediavore/core/widgets/offline_banner.dart';
import 'package:mediavore/core/widgets/section_header.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_sources.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/domain/services/book_search_rules.dart';
import 'package:mediavore/features/books/presentation/pages/book_detail_page.dart';
import 'package:mediavore/features/books/presentation/pages/manual_book_form_page.dart';
import 'package:mediavore/features/books/presentation/providers/book_search_provider.dart';
import 'package:mediavore/features/books/presentation/widgets/book_poster.dart';
import 'package:mediavore/features/discovery/presentation/pages/swiper_page.dart';
import 'package:mediavore/features/discovery/presentation/providers/discovery_provider.dart';
import 'package:mediavore/features/discovery/presentation/widgets/because_you_row.dart';
import 'package:mediavore/features/discovery/presentation/widgets/trending_books_row.dart';
import 'package:mediavore/features/media_details/presentation/pages/manual_media_form_page.dart';
import 'package:mediavore/features/media_details/presentation/pages/media_detail_page.dart';
import 'package:mediavore/features/media_details/presentation/widgets/watchlist_icon_button.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mediavore/features/search/presentation/widgets/active_filter_chips.dart';
import 'package:mediavore/features/search/presentation/widgets/media_item_poster.dart';
import 'package:mediavore/features/search/presentation/widgets/search_filter_sheet.dart';
import 'package:mediavore/features/search/presentation/widgets/search_people_row.dart';
import 'package:mediavore/features/settings/presentation/pages/tmdb_credential_page.dart';
import 'package:mediavore/features/settings/presentation/providers/settings_provider.dart';
import 'package:provider/provider.dart';

/// Discover tab: Explore (permanent search, type chips, trends of the week or
/// results in a 3-column grid) or Swipe.
class DiscoveryPage extends StatefulWidget {
  const DiscoveryPage({super.key});

  /// Columns of the grid.
  static const int columns = 3;

  @override
  State<DiscoveryPage> createState() => _DiscoveryPageState();
}

class _DiscoveryPageState extends State<DiscoveryPage> {
  static const double _gutter = 16;

  late final TextEditingController _controller;
  final FocusNode _searchFocusNode = FocusNode();
  Timer? _debounce;
  final ScrollController _scrollController = ScrollController();
  StreamSubscription<AppTab>? _reselectSubscription;
  late final SettingsProvider _settings;
  late String _credential;
  bool _showScrollToTop = false;
  double _lastScrollPixels = 0;

  @override
  void initState() {
    super.initState();
    // The query survives a rebuild of the tab.
    _controller = TextEditingController(
      text: context.read<SearchProvider>().currentQuery,
    );
    _scrollController.addListener(_onScroll);
    _reselectSubscription = context
        .read<SearchProvider>()
        .onTabReselected
        .listen((tab) {
          if (tab == AppTab.discover) _onDiscoverReselected();
        });
    // Reload whenever the TMDB credential is saved or removed (first-launch
    // screen or Settings), so the grid always reflects the current key.
    _settings = context.read<SettingsProvider>();
    _credential = _settings.tmdbApiKey;
    _settings.addListener(_onSettingsChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshDiscovery();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _reselectSubscription?.cancel();
    _controller.dispose();
    _searchFocusNode.dispose();
    _scrollController.dispose();
    _settings.removeListener(_onSettingsChanged);
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final pixels = position.pixels;
    final viewport = position.viewportDimension;

    if (pixels >= position.maxScrollExtent - 200) {
      context.read<SearchProvider>().fetchNextPage();
    }

    final pastThreshold = viewport > 0 && pixels > 2 * viewport;
    final delta = pixels - _lastScrollPixels;
    _lastScrollPixels = pixels;

    final bool nextVisible;
    if (!pastThreshold) {
      nextVisible = false;
    } else if (delta < -0.5) {
      nextVisible = true;
    } else if (delta > 0.5) {
      nextVisible = false;
    } else {
      nextVisible = _showScrollToTop;
    }

    if (nextVisible != _showScrollToTop) {
      setState(() => _showScrollToTop = nextVisible);
    }
  }

  void _scrollToTop() {
    if (!_scrollController.hasClients) return;
    unawaited(
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  void _onDiscoverReselected() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.offset > 0) {
      _scrollToTop();
    } else {
      _searchFocusNode.requestFocus();
    }
  }

  void _onSettingsChanged() {
    final credential = _settings.tmdbApiKey;
    if (credential == _credential) return;
    _credential = credential;
    // A removed key reloads too: the results of the old key must give way
    // to the "connect TMDB" invitation.
    if (mounted) _refreshDiscovery();
  }

  /// Book search, when the app provides it (absent in some widget tests).
  BookSearchProvider? _bookSearch({bool listen = false}) =>
      Provider.of<BookSearchProvider?>(context, listen: listen);

  /// The « Livres » chip is selected (a Films or Series type wins over it).
  bool _isBooksOnly(SearchProvider provider) =>
      context.read<DiscoveryProvider>().booksOnly &&
      provider.filterType == null;

  void _refreshDiscovery([String? query, bool force = false]) {
    final provider = context.read<SearchProvider>();
    final q = query ?? _controller.text;
    final booksOnly = _isBooksOnly(provider);
    if (!booksOnly) {
      provider.searchMedia(q);
      if (q.isEmpty) {
        provider.loadBecauseYouRecommendations(forceRefresh: true);
      }
    }
    final books = _bookSearch();
    if (books != null &&
        (booksOnly || BookSearchRules.allowsBooks(provider.filters))) {
      // An empty query shows the week's trending books instead of results.
      if (q.isEmpty) unawaited(books.loadTrending(force: force));
      // Kept even for an empty query: it resets the query and the results.
      unawaited(books.search(q, force: force));
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      _refreshDiscovery(value);
    });
  }

  void _openFilterDialog() async {
    final provider = context.read<SearchProvider>();
    final discovery = context.read<DiscoveryProvider>();
    await SearchFilterSheet.show(
      context,
      initialFilters: provider.filters,
      onApply: (newFilters) {
        // A Films or Series type picked in the sheet ends « Livres ».
        if (newFilters.type != null) {
          discovery.setBooksOnly(false);
        }
        provider.setFilters(filters: newFilters);
        _refreshDiscovery();
      },
    );
  }

  void _selectType(MediaType? type) {
    final provider = context.read<SearchProvider>();
    final discovery = context.read<DiscoveryProvider>();
    if (provider.filterType == type && !discovery.booksOnly) return;
    discovery.setBooksOnly(false);
    provider.setFilters(filters: provider.filters.copyWith(type: () => type));
    _refreshDiscovery();
  }

  void _selectBooks() {
    final provider = context.read<SearchProvider>();
    final discovery = context.read<DiscoveryProvider>();
    if (_isBooksOnly(provider)) return;
    discovery.setBooksOnly(true);
    if (provider.filterType != null) {
      provider.setFilters(filters: provider.filters.copyWith(type: () => null));
    }
    _refreshDiscovery();
  }

  void _clearQuery() {
    _debounce?.cancel();
    _controller.clear();
    _refreshDiscovery('');
  }

  Future<void> _openManualAdd([String? initialTitle]) async {
    if (_isBooksOnly(context.read<SearchProvider>())) {
      return _openManualBookAdd(initialTitle);
    }
    final created = await Navigator.of(context).push<ManualMedia>(
      MaterialPageRoute<ManualMedia>(
        builder: (context) => ManualMediaFormPage(initialTitle: initialTitle),
      ),
    );
    if (created != null && mounted) {
      await MediaDetailPage.show(context, created.toMediaItem());
    }
  }

  Future<void> _openManualBookAdd([String? initialTitle]) async {
    final created = await Navigator.of(context).push<LibraryBook>(
      MaterialPageRoute<LibraryBook>(
        builder: (context) => ManualBookFormPage(initialTitle: initialTitle),
      ),
    );
    if (created != null && mounted) {
      await BookDetailPage.showLibraryBook(context, created);
    }
  }

  /// State shown instead of the grid when the first page failed to load.
  Widget _buildErrorState(SearchProvider provider) {
    final errorType = provider.errorType!;
    final needsApiKey =
        errorType == SearchErrorType.missingApiKey ||
        errorType == SearchErrorType.invalidApiKey;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(switch (errorType) {
            SearchErrorType.missingApiKey ||
            SearchErrorType.invalidApiKey => Icons.key_off,
            SearchErrorType.offline => Icons.wifi_off,
            SearchErrorType.server ||
            SearchErrorType.unknown => Icons.cloud_off,
          }, size: 48),
          const SizedBox(height: 16),
          Text(
            searchErrorMessage(errorType, context.l10n),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          if (needsApiKey)
            FilledButton.icon(
              key: const Key('discovery_connect_tmdb'),
              icon: const Icon(Icons.link),
              label: Text(context.l10n.discoverConnectTmdb),
              // Saving a key reloads via _onSettingsChanged.
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (context) => const TmdbCredentialPage(),
                ),
              ),
            )
          else
            FilledButton.icon(
              key: const Key('discovery_retry'),
              icon: const Icon(Icons.refresh),
              label: Text(context.l10n.commonRetry),
              onPressed: _refreshDiscovery,
            ),
        ],
      ),
    );
  }

  /// Trailing grid cell: spinner while loading the next page, or a retry
  /// button when that load failed.
  Widget _buildListFooter(SearchProvider provider) {
    if (provider.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    return Center(
      child: TextButton.icon(
        key: const Key('discovery_retry_next_page'),
        icon: const Icon(Icons.refresh),
        label: Text(context.l10n.commonRetry),
        onPressed: provider.retryNextPage,
      ),
    );
  }

  Widget _buildSearchRow(AppLocalizations l10n) {
    final colors = context.appColors;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: colors.border),
    );

    return Row(
      children: [
        Expanded(
          child: Semantics(
            label: l10n.discoverSearchLabel,
            child: TextField(
              key: const Key('discovery_search_field'),
              controller: _controller,
              focusNode: _searchFocusNode,
              textInputAction: TextInputAction.search,
              onChanged: _onSearchChanged,
              onSubmitted: (value) {
                _debounce?.cancel();
                _refreshDiscovery(value);
              },
              decoration: InputDecoration(
                hintText: l10n.discoverSearchHintWithBooks,
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _controller,
                  builder: (context, value, _) => value.text.isEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                          key: const Key('discovery_search_clear'),
                          icon: const Icon(Icons.close, size: 20),
                          tooltip: l10n.discoverSearchClear,
                          onPressed: _clearQuery,
                        ),
                ),
                filled: true,
                fillColor: colors.surface,
                isDense: true,
                constraints: const BoxConstraints(minHeight: kMinTapTarget),
                border: border,
                enabledBorder: border,
                focusedBorder: border.copyWith(
                  borderSide: BorderSide(color: colors.stateOutline, width: 2),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Consumer<SearchProvider>(
          builder: (context, provider, _) {
            final count = provider.filters.activeCount;
            return IconButton.outlined(
              key: const Key('discovery_filters'),
              constraints: const BoxConstraints(
                minWidth: kMinTapTarget,
                minHeight: kMinTapTarget,
              ),
              style: IconButton.styleFrom(
                backgroundColor: colors.surface,
                side: BorderSide(color: colors.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: Badge(
                isLabelVisible: count > 0,
                label: Text('$count'),
                child: const Icon(Icons.tune, size: 20),
              ),
              tooltip: l10n.discoveryFiltersTitle,
              onPressed: _openFilterDialog,
            );
          },
        ),
        const SizedBox(width: 8),
        IconButton.outlined(
          key: const Key('discovery_add_manual'),
          constraints: const BoxConstraints(
            minWidth: kMinTapTarget,
            minHeight: kMinTapTarget,
          ),
          style: IconButton.styleFrom(
            backgroundColor: colors.surface,
            side: BorderSide(color: colors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          icon: const Icon(Icons.add, size: 20),
          tooltip: l10n.manualMediaAddTitle,
          onPressed: _openManualAdd,
        ),
      ],
    );
  }

  Widget _buildTypeChips(
    AppLocalizations l10n,
    MediaType? selected, {
    required bool booksOnly,
    required bool booksAvailable,
  }) {
    return FilterChipRow(
      chips: [
        AppFilterChip(
          label: l10n.discoverTypeAll,
          selected: selected == null && !booksOnly,
          onTap: () => _selectType(null),
        ),
        AppFilterChip(
          label: l10n.discoverTypeFilms,
          selected: selected == MediaType.movie,
          onTap: () => _selectType(MediaType.movie),
        ),
        AppFilterChip(
          label: l10n.discoverTypeSeries,
          selected: selected == MediaType.tv,
          onTap: () => _selectType(MediaType.tv),
        ),
        if (booksAvailable)
          AppFilterChip(
            label: l10n.discoverTypeBooks,
            selected: booksOnly,
            onTap: _selectBooks,
          ),
      ],
    );
  }

  String _resultsTitle(
    AppLocalizations l10n,
    SearchProvider provider,
    int bookCount,
  ) {
    if (provider.isTrending) return l10n.discoverTrendingWeek;
    // The total is only known once the last page is loaded.
    return provider.hasMore && provider.items.isNotEmpty
        ? l10n.discoverResults
        : l10n.discoverResultsCount(provider.items.length + bookCount);
  }

  /// Books to mix into the « Tout » results: none for trends or while the
  /// book search answers another query than TMDB's.
  List<Book> _mixedBooks(SearchProvider provider, BookSearchProvider? books) {
    final query = provider.currentQuery.trim();
    if (books == null ||
        provider.isTrending ||
        query.isEmpty ||
        books.query != query) {
      return const [];
    }
    return books.visible(provider.filters);
  }

  Widget _buildBookCard(
    AppLocalizations l10n,
    Book book,
    BookSearchProvider books,
  ) {
    final key = BookSources.keyOf(book);
    return MediaPosterCard(
      key: ValueKey('discovery_book_${key?.$1}:${key?.$2}'),
      data: bookPosterData(l10n, book, status: books.statusOf(book)),
      onTap: () => BookDetailPage.showRemoteBook(context, book),
    );
  }

  Widget _buildGrid({
    required int childCount,
    required NullableIndexedWidgetBuilder builder,
  }) {
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(_gutter, 4, _gutter, 24),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) => SliverGrid(
          gridDelegate: MediaPosterCard.gridDelegate(
            context: context,
            width: constraints.crossAxisExtent,
            crossAxisCount: DiscoveryPage.columns,
          ),
          delegate: SliverChildBuilderDelegate(builder, childCount: childCount),
        ),
      ),
    );
  }

  Widget _buildHeader(String title) => SliverPadding(
    padding: const EdgeInsets.fromLTRB(_gutter, 8, _gutter, 0),
    sliver: SliverToBoxAdapter(
      child: SectionHeader(
        key: const Key('discovery_results_title'),
        title: title,
      ),
    ),
  );

  /// Discreet line telling that the book source could not be reached.
  Widget _buildBooksUnavailable(AppLocalizations l10n) => SliverPadding(
    padding: const EdgeInsets.fromLTRB(_gutter, 0, _gutter, 4),
    sliver: SliverToBoxAdapter(
      child: Text(
        l10n.discoverBooksUnavailable,
        key: const Key('discovery_books_unavailable'),
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: context.appColors.text2),
      ),
    ),
  );

  /// Message with optional actions, in place of the grid.
  Widget _buildNotice(String text, {List<Widget> actions = const []}) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: _gutter),
      sliver: SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              text,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: context.appColors.text2),
            ),
            for (final action in actions) ...[
              const SizedBox(height: 12),
              action,
            ],
          ],
        ),
      ),
    );
  }

  Widget _manualAddButton(AppLocalizations l10n, String query) =>
      FilledButton.tonalIcon(
        key: const Key('discovery_empty_add_manual'),
        icon: const Icon(Icons.add),
        label: Text(l10n.manualMediaNotFoundAdd),
        onPressed: () => _openManualAdd(query.isNotEmpty ? query : null),
      );

  Widget _clearFiltersButton(AppLocalizations l10n, SearchProvider provider) =>
      OutlinedButton(
        key: const Key('discovery_clear_filters'),
        onPressed: () {
          provider.clearFilters();
          _refreshDiscovery();
        },
        child: Text(l10n.discoveryClearFilters),
      );

  /// Results of the « Livres » chip.
  List<Widget> _buildBookResults(
    AppLocalizations l10n,
    SearchProvider provider,
    BookSearchProvider books,
  ) {
    final query = books.query;
    if (query.isEmpty) {
      return _buildTrendingResults(l10n, provider, books);
    }
    if (books.isLoading) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (books.failed) {
      return [
        _buildHeader(l10n.discoverTypeBooks),
        _buildNotice(
          l10n.discoverBooksUnavailable,
          actions: [
            FilledButton.icon(
              key: const Key('discovery_books_retry'),
              icon: const Icon(Icons.refresh),
              label: Text(l10n.commonRetry),
              onPressed: () => unawaited(books.search(query, force: true)),
            ),
          ],
        ),
      ];
    }
    if (!BookSearchRules.allowsBooks(provider.filters)) {
      return [
        _buildHeader(l10n.discoverTypeBooks),
        _buildNotice(
          l10n.discoverBooksFiltersExcluded,
          actions: [_clearFiltersButton(l10n, provider)],
        ),
      ];
    }
    final visible = books.visible(provider.filters);
    if (visible.isEmpty) {
      return [
        _buildHeader(l10n.discoverResultsCount(0)),
        _buildNotice(
          l10n.discoverNoResultsFor(query),
          actions: [
            if (provider.hasActiveFilters) _clearFiltersButton(l10n, provider),
            _manualAddButton(l10n, query),
          ],
        ),
      ];
    }
    return [
      _buildHeader(l10n.discoverResultsCount(visible.length)),
      _buildGrid(
        childCount: visible.length,
        builder: (context, index) =>
            _buildBookCard(l10n, visible[index], books),
      ),
    ];
  }

  /// « Livres » chip with an empty query: grid of the week's trending books.
  List<Widget> _buildTrendingResults(
    AppLocalizations l10n,
    SearchProvider provider,
    BookSearchProvider books,
  ) {
    if (books.isTrendingLoading) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (books.trendingFailed) {
      return [
        _buildHeader(l10n.discoverTrendingBooks),
        _buildNotice(
          l10n.discoverBooksUnavailable,
          actions: [
            FilledButton.icon(
              key: const Key('discovery_books_retry'),
              icon: const Icon(Icons.refresh),
              label: Text(l10n.commonRetry),
              onPressed: () => unawaited(books.loadTrending(force: true)),
            ),
          ],
        ),
      ];
    }
    if (!BookSearchRules.allowsBooks(provider.filters)) {
      return [
        _buildHeader(l10n.discoverTypeBooks),
        _buildNotice(
          l10n.discoverBooksFiltersExcluded,
          actions: [_clearFiltersButton(l10n, provider)],
        ),
      ];
    }
    final visible = books.visibleTrending(provider.filters);
    if (visible.isEmpty) {
      return [
        _buildHeader(l10n.discoverTypeBooks),
        _buildNotice(
          l10n.discoverBooksHint,
          actions: [_manualAddButton(l10n, '')],
        ),
      ];
    }
    return [
      _buildHeader(l10n.discoverTrendingBooks),
      _buildGrid(
        childCount: visible.length,
        builder: (context, index) =>
            _buildBookCard(l10n, visible[index], books),
      ),
      // The manual add stays reachable below the grid.
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(_gutter, 0, _gutter, 24),
        sliver: SliverToBoxAdapter(child: _manualAddButton(l10n, '')),
      ),
    ];
  }

  List<Widget> _buildResults(
    AppLocalizations l10n,
    SearchProvider provider,
    BookSearchProvider? bookSearch,
  ) {
    final items = provider.items;
    final books = _mixedBooks(provider, bookSearch);

    if (provider.isLoading && items.isEmpty) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }

    // A TMDB failure (missing key, offline…) keeps its own state; only the
    // book source failing is shown as a discreet line.
    if (items.isEmpty && provider.errorType != null) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _buildErrorState(provider),
        ),
      ];
    }

    final peopleSliver = provider.peopleResults.isNotEmpty
        ? SliverPadding(
            padding: const EdgeInsets.fromLTRB(_gutter, 8, _gutter, 0),
            sliver: SliverToBoxAdapter(
              child: SearchPeopleRow(people: provider.peopleResults),
            ),
          )
        : null;

    final becauseYouSliver =
        (provider.isTrending &&
            !provider.isOffline &&
            provider.becauseYouData != null &&
            provider.becauseYouData!.items.length >= 3)
        ? SliverPadding(
            padding: const EdgeInsets.fromLTRB(_gutter, 8, _gutter, 0),
            sliver: SliverToBoxAdapter(
              child: BecauseYouRow(data: provider.becauseYouData!),
            ),
          )
        : null;

    // Week's trending books, under the « Because you » row. The section is
    // only laid out when the row will actually show (books allowed by the
    // filters and at least three visible), like [BecauseYouRow]: a hidden
    // row must not leave an 8-px gap that shifts the results below it.
    final trendingBooksSliver =
        (provider.isTrending &&
            bookSearch != null &&
            bookSearch.visibleTrending(provider.filters).length >= 3)
        ? SliverPadding(
            padding: const EdgeInsets.fromLTRB(_gutter, 8, _gutter, 0),
            sliver: SliverToBoxAdapter(
              child: TrendingBooksRow(books: bookSearch),
            ),
          )
        : null;

    final header = _buildHeader(_resultsTitle(l10n, provider, books.length));
    final query = provider.currentQuery.trim();
    final booksUnavailable =
        bookSearch != null &&
        bookSearch.failed &&
        !provider.isTrending &&
        query.isNotEmpty &&
        bookSearch.query == query &&
        BookSearchRules.allowsBooks(provider.filters);

    if (items.isEmpty && books.isEmpty) {
      return [
        if (peopleSliver != null) peopleSliver,
        if (becauseYouSliver != null) becauseYouSliver,
        if (trendingBooksSliver != null) trendingBooksSliver,
        header,
        if (booksUnavailable) _buildBooksUnavailable(l10n),
        _buildNotice(
          query.isEmpty
              ? l10n.discoverNoResults
              : l10n.discoverNoResultsFor(query),
          actions: [
            if (provider.hasActiveFilters) _clearFiltersButton(l10n, provider),
            _manualAddButton(l10n, query),
          ],
        ),
      ];
    }

    // Relevance scores of TMDB and the book source are not comparable: the
    // two lists alternate.
    final entries = BookSearchRules.interleave<Object>(items, books);
    final hasFooter =
        items.isNotEmpty && (provider.isLoading || provider.errorType != null);

    return [
      if (peopleSliver != null) peopleSliver,
      if (becauseYouSliver != null) becauseYouSliver,
      if (trendingBooksSliver != null) trendingBooksSliver,
      header,
      if (booksUnavailable) _buildBooksUnavailable(l10n),
      _buildGrid(
        childCount: entries.length + (hasFooter ? 1 : 0),
        builder: (context, index) {
          if (index == entries.length) return _buildListFooter(provider);

          final entry = entries[index];
          if (entry is Book) return _buildBookCard(l10n, entry, bookSearch!);
          final item = entry as MediaItem;
          return MediaPosterCard(
            data: mediaItemPosterData(
              context,
              item,
              seenCount: provider.getSeenCount(item),
              liked: provider.isLiked(item),
            ),
            onTap: () => MediaDetailPage.show(context, item),
            action: WatchlistIconButton(
              item: item,
              iconSize: 18,
              onImage: true,
            ),
          );
        },
      ),
    ];
  }

  Widget _buildModeSegment(AppLocalizations l10n, DiscoverMode mode) {
    return AppSegmented<DiscoverMode>(
      segments: [
        AppSegment(
          value: DiscoverMode.explore,
          label: l10n.discoverModeExplore,
          icon: Icons.search,
        ),
        AppSegment(
          value: DiscoverMode.swipe,
          label: l10n.discoverModeSwipe,
          icon: Icons.style_outlined,
        ),
      ],
      selected: mode,
      onChanged: context.read<DiscoveryProvider>().setMode,
    );
  }

  Widget _buildTitle(AppLocalizations l10n) => Semantics(
    header: true,
    child: Text(
      l10n.discoveryTitle,
      style: Theme.of(context).textTheme.headlineMedium,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isSwipeEnabled = context.watch<SettingsProvider>().isSwipeModeEnabled;
    final rawMode = context.watch<DiscoveryProvider>().mode;
    final mode = isSwipeEnabled ? rawMode : DiscoverMode.explore;

    if (mode == DiscoverMode.swipe && isSwipeEnabled) {
      return Scaffold(
        backgroundColor: context.appColors.bg,
        body: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(_gutter, 12, _gutter, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildTitle(l10n),
                const SizedBox(height: 8),
                _buildModeSegment(l10n, mode),
                const Expanded(child: SwiperPage()),
              ],
            ),
          ),
        ),
      );
    }

    final provider = context.watch<SearchProvider>();
    final bookSearch = _bookSearch(listen: true);
    final booksOnly =
        bookSearch != null &&
        context.watch<DiscoveryProvider>().booksOnly &&
        provider.filterType == null;

    return PrimaryScrollController(
      controller: _scrollController,
      child: Scaffold(
        backgroundColor: context.appColors.bg,
        body: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              RefreshIndicator(
                onRefresh: () async => _refreshDiscovery(null, true),
                child: CustomScrollView(
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  // Scrolling the results puts the keyboard away.
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        _gutter,
                        12,
                        _gutter,
                        0,
                      ),
                      sliver: SliverList.list(
                        children: [
                          _buildTitle(l10n),
                          if (isSwipeEnabled) ...[
                            const SizedBox(height: 8),
                            _buildModeSegment(l10n, mode),
                          ],
                          if (provider.isOffline) ...[
                            const SizedBox(height: 8),
                            OfflineBanner(message: l10n.discoverOfflineMessage),
                          ],
                          const SizedBox(height: 8),
                          _buildSearchRow(l10n),
                          const SizedBox(height: 4),
                          _buildTypeChips(
                            l10n,
                            provider.filterType,
                            booksOnly: booksOnly,
                            booksAvailable: bookSearch != null,
                          ),
                          if (provider.filters.hasActiveFilters) ...[
                            const SizedBox(height: 8),
                            ActiveFilterChips(
                              filters: provider.filters,
                              onFilterChanged: (newFilters) {
                                provider.setFilters(filters: newFilters);
                                _refreshDiscovery();
                              },
                              onClearAll: () {
                                provider.clearFilters();
                                _controller.clear();
                                _refreshDiscovery();
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                    ...(booksOnly
                        ? _buildBookResults(l10n, provider, bookSearch)
                        : _buildResults(l10n, provider, bookSearch)),
                  ],
                ),
              ),
              ListenableBuilder(
                listenable: appMessageController,
                builder: (context, child) {
                  final hasMessage = appMessageController.current != null;
                  return AnimatedPositioned(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    right: _gutter,
                    bottom: hasMessage ? 84 : 16,
                    child: child!,
                  );
                },
                child: _ScrollToTopButton(
                  visible: _showScrollToTop,
                  onTap: _scrollToTop,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScrollToTopButton extends StatelessWidget {
  const _ScrollToTopButton({required this.visible, required this.onTap});

  final bool visible;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final label = context.l10n.discoverScrollToTop;

    return IgnorePointer(
      ignoring: !visible,
      child: ExcludeSemantics(
        excluding: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: Material(
            key: const Key('discovery_scroll_to_top'),
            color: colors.surface,
            elevation: 4,
            shape: CircleBorder(side: BorderSide(color: colors.border)),
            clipBehavior: Clip.antiAlias,
            child: AppTapTarget(
              onTap: onTap,
              semanticLabel: label,
              tooltip: label,
              borderRadius: BorderRadius.circular(24),
              child: SizedBox(
                width: kMinTapTarget,
                height: kMinTapTarget,
                child: Icon(Icons.arrow_upward, size: 20, color: colors.text),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

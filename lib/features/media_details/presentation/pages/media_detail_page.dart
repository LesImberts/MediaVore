import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:mediavore/core/di/locator_lookup.dart';
import 'package:mediavore/core/domain/entities/manual_media.dart';
import 'package:mediavore/core/domain/entities/media_details.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/domain/entities/seen_item.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/navigation/app_tab.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/utils/genres.dart';
import 'package:mediavore/core/utils/open_link.dart';
import 'package:mediavore/core/utils/safe_file_name.dart';
import 'package:mediavore/core/widgets/app_dialog.dart';
import 'package:mediavore/core/widgets/offline_banner.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/domain/entities/source_book_link.dart';
import 'package:mediavore/features/books/domain/repositories/adaptation_repository.dart';
import 'package:mediavore/features/books/domain/services/mixed_saga_resolver.dart';
import 'package:mediavore/features/books/presentation/pages/book_detail_page.dart';
import 'package:mediavore/features/books/presentation/widgets/mixed_saga_section.dart';
import 'package:mediavore/features/library/presentation/widgets/lists_overview.dart';
import 'package:mediavore/features/media_details/presentation/pages/manual_media_form_page.dart';
import 'package:mediavore/features/media_details/presentation/widgets/detail/media_detail_actions.dart';
import 'package:mediavore/features/media_details/presentation/widgets/detail/media_detail_adapted_from.dart';
import 'package:mediavore/features/media_details/presentation/widgets/detail/media_detail_cast.dart';
import 'package:mediavore/features/media_details/presentation/widgets/detail/media_detail_early_release.dart';
import 'package:mediavore/features/media_details/presentation/widgets/detail/media_detail_header.dart';
import 'package:mediavore/features/media_details/presentation/widgets/detail/media_detail_infos.dart';
import 'package:mediavore/features/media_details/presentation/widgets/detail/media_detail_movie_viewings.dart';
import 'package:mediavore/features/media_details/presentation/widgets/detail/media_detail_related.dart';
import 'package:mediavore/features/media_details/presentation/widgets/detail/media_detail_saga.dart';
import 'package:mediavore/features/media_details/presentation/widgets/detail/media_detail_seasons.dart';
import 'package:mediavore/features/media_details/presentation/widgets/detail/media_detail_synopsis.dart';
import 'package:mediavore/features/media_details/presentation/widgets/detail/media_detail_trailers.dart';
import 'package:mediavore/features/media_details/presentation/widgets/detail/media_detail_watch_providers.dart';
import 'package:mediavore/features/media_details/presentation/widgets/seen_manager.dart';
import 'package:mediavore/features/media_details/presentation/widgets/watch_next_button.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

/// Shares a piece of text (a link) through the system sheet.
typedef MediaTextShare = Future<void> Function(String text);

Future<void> _shareWithSystem(String text) =>
    SharePlus.instance.share(ShareParams(text: text));

/// Actions of the "more" menu of the detail page.
enum _MoreAction {
  share,
  exportHistory,
  clearHistory,
  editManual,
  deleteManual,
}

/// Detail page of a film or a series.
///
/// The page owns the data (details, seen status, seasons) and lays out the
/// section widgets of `widgets/detail/` in the order of the design: a film
/// keeps genres and synopsis first, a series shows its seasons right under
/// the action buttons.
class MediaDetailPage extends StatefulWidget {
  final MediaItem item;

  /// Replaces the system share sheet (tests).
  final MediaTextShare? onShare;

  /// Defaults to the registered [AdaptationRepository]; optional so widget
  /// tests can run without one.
  final AdaptationRepository? adaptationRepository;

  const MediaDetailPage({
    super.key,
    required this.item,
    this.onShare,
    this.adaptationRepository,
  });

  /// Name of the route pushed by [show].
  static const String routeName = '/media_details';

  /// Opens the detail page of [item] as a pushed page with a back button.
  /// Completes when the page is closed, so callers can refresh.
  static Future<void> show(BuildContext context, MediaItem item) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: routeName),
        builder: (context) => MediaDetailPage(item: item),
      ),
    );
  }

  /// Link to the TMDB page of [item].
  static String tmdbLink(MediaItem item) =>
      'https://www.themoviedb.org/${item.mediaType == MediaType.tv ? 'tv' : 'movie'}/${item.id}';

  @override
  State<MediaDetailPage> createState() => _MediaDetailPageState();
}

class _MediaDetailPageState extends State<MediaDetailPage> {
  MediaDetails? _mediaDetails;
  ManualMedia? _manualMedia;
  bool _isLoading = true;
  int? _expandedSeason;
  final Map<int, List<dynamic>> _episodesBySeason = {};
  final Map<int, bool> _loadingSeasons = {};
  List<SeenItem> _seenStatus = [];

  /// Why the last details load failed; null when it did not.
  SearchErrorType? _loadError;

  // The seen counters are derived from [_seenStatus], a per-item snapshot.
  // Every seen-history mutation in [SearchProvider] (markAsSeen,
  // deleteSeenEntry, removeFromSeen, ...) ends with loadAllSeenStatus(),
  // which replaces the `seenItems` list. Listening for that replacement
  // keeps the counters in sync with every entry point (Watch Next, the
  // episode SeenManager, history deletion), see #209.
  late final SearchProvider _searchProvider;
  List<SeenItem>? _lastSeenItems;
  int _seenStatusRequest = 0;

  late final AdaptationRepository? _adaptationRepository;
  List<SourceBookLink> _sourceBooks = const [];

  late final MixedSagaResolver? _mixedSagaResolver;

  /// Books of the saga, loaded when the collection is known; the « Livres »
  /// row appears only when a book of the library is linked to it.
  List<LibraryBook> _sagaBooks = const [];

  @override
  void initState() {
    super.initState();
    _searchProvider = context.read<SearchProvider>();
    _lastSeenItems = _searchProvider.seenItems;
    _searchProvider.addListener(_onSearchProviderChanged);
    _adaptationRepository =
        widget.adaptationRepository ?? locateOrNull<AdaptationRepository>();
    _mixedSagaResolver = locateOrNull<MixedSagaResolver>();
    _fetchMediaDetails();
    _fetchSeenStatus();
    _openNextSeason();
    if (!widget.item.isManual) unawaited(_loadSourceBooks());
  }

  @override
  void dispose() {
    _searchProvider.removeListener(_onSearchProviderChanged);
    super.dispose();
  }

  void _onSearchProviderChanged() {
    final seenItems = _searchProvider.seenItems;
    if (identical(seenItems, _lastSeenItems)) return;
    _lastSeenItems = seenItems;
    _fetchSeenStatus();
  }

  /// Fetches the books the title is adapted from, without blocking the page.
  /// Manual (negative id) titles are skipped: Wikidata has nothing for them.
  Future<void> _loadSourceBooks() async {
    final repository = _adaptationRepository;
    final item = _mediaDetails?.item ?? widget.item;
    if (repository == null || item.isManual) return;
    try {
      final books = await repository.sourceBooksOfMedia(
        item.id,
        item.mediaType,
      );
      if (!mounted) return;
      setState(() => _sourceBooks = books);
    } catch (error) {
      debugPrint('MediaDetailPage: source books failed: $error');
    }
  }

  Future<void> _openSourceBook(SourceBookLink link) async {
    await BookDetailPage.showSource(
      context,
      source: link.source,
      sourceId: link.sourceId,
      remote: link.toBook(),
    );
  }

  /// Loads the library books linked to the saga collection, without
  /// blocking the page (like [_loadSourceBooks]): manual links and cached
  /// Wikidata only, never a network request.
  Future<void> _loadSagaBooks(List<MediaItem> collection) async {
    final resolver = _mixedSagaResolver;
    if (resolver == null) return;
    try {
      final books = await resolver.booksForCollection(collection);
      if (!mounted) return;
      setState(() => _sagaBooks = books);
    } catch (error) {
      debugPrint('MediaDetailPage: saga books failed: $error');
    }
  }

  Future<void> _fetchMediaDetails() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final provider = context.read<SearchProvider>();
      final details = await provider.getMediaDetails(
        widget.item.id,
        widget.item.mediaType,
      );
      final manual = widget.item.isManual
          ? await provider.getManualMedia(widget.item.id)
          : null;
      if (mounted) {
        setState(() {
          _mediaDetails = details;
          _manualMedia = manual;
          _isLoading = false;
          _loadError = null;
        });

        if (details.item.mediaType == MediaType.tv &&
            details.item.seasons != null) {
          for (final s in details.item.seasons!) {
            if (!_episodesBySeason.containsKey(s.seasonNumber)) {
              unawaited(
                provider
                    .getSeasonDetails(widget.item.id, s.seasonNumber)
                    .then((data) {
                      if (mounted && data['episodes'] != null) {
                        setState(() {
                          _episodesBySeason[s.seasonNumber] =
                              (data['episodes'] as List<dynamic>?) ?? const [];
                        });
                      }
                    })
                    .catchError((_) {}),
              );
            }
          }
        }

        final collection = details.collection;
        if (!widget.item.isManual &&
            collection != null &&
            collection.isNotEmpty) {
          unawaited(_loadSagaBooks(collection));
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          // Any failure (offline, rejected key, rate limit, server) gets a
          // message and a retry, not only a lost connection.
          _loadError = classifySearchError(e);
        });
      }
    }
  }

  Future<void> _fetchSeenStatus() async {
    // Only the latest request may write, so overlapping refreshes (e.g. a
    // quick double tap on Watch Next) cannot leave an older snapshot.
    final request = ++_seenStatusRequest;
    final status = await _searchProvider.loadSeenStatusForItem(
      widget.item.id,
      widget.item.mediaType,
    );
    if (mounted && request == _seenStatusRequest) {
      setState(() {
        _seenStatus = status;
      });
    }
  }

  /// Opens the season of the next episode when the series is started, so
  /// the user lands on what comes next.
  Future<void> _openNextSeason() async {
    if (widget.item.mediaType != MediaType.tv) return;
    final seen = await _searchProvider.loadSeenStatusForItem(
      widget.item.id,
      MediaType.tv,
    );
    if (seen.isEmpty) return;
    final next = await _searchProvider.getNextEpisode(widget.item.id);
    if (next == null || !mounted || _expandedSeason != null) return;
    await _fetchSeasonDetails(next.seasonNumber, silent: true);
  }

  Future<void> _fetchSeasonDetails(
    int seasonNumber, {
    bool silent = false,
  }) async {
    if (_episodesBySeason.containsKey(seasonNumber)) {
      setState(() {
        _expandedSeason = _expandedSeason == seasonNumber ? null : seasonNumber;
      });
      return;
    }

    setState(() {
      _loadingSeasons[seasonNumber] = true;
      _expandedSeason = seasonNumber;
    });

    try {
      final provider = context.read<SearchProvider>();
      final data = await provider.getSeasonDetails(
        widget.item.id,
        seasonNumber,
      );
      if (mounted) {
        setState(() {
          _episodesBySeason[seasonNumber] =
              (data['episodes'] as List<dynamic>?) ?? const [];
          _loadingSeasons[seasonNumber] = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadingSeasons[seasonNumber] = false;
          _expandedSeason = null;
        });
        if (silent) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.detailOfflineSeason)),
        );
      }
    }
  }

  Future<void> _exportHistory() async {
    final provider = context.read<SearchProvider>();
    final data =
        (await provider.loadSeenStatusForItem(
              widget.item.id,
              widget.item.mediaType,
            ))
            .map(
              (entry) => {
                'id': entry.id,
                'tmdbId': entry.tmdbId,
                'type': entry.type.name,
                'title': entry.title,
                'posterPath': entry.posterPath,
                'seenDate': entry.seenDate.toIso8601String(),
                'seasonNumber': entry.seasonNumber,
                'episodeNumber': entry.episodeNumber,
                'runtime': entry.runtime,
                'genres': entry.genres,
              },
            )
            .toList();

    if (data.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.detailNoHistoryToExport)),
        );
      }
      return;
    }

    final jsonString = jsonEncode(data);
    final fileName =
        'mediavore_${safeFileNamePart(widget.item.title)}_history.json';

    if (mounted) {
      unawaited(
        showModalBottomSheet<void>(
          context: context,
          builder: (sheetContext) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.save_alt),
                  title: Text(sheetContext.l10n.dataSaveToDevice),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    if (mounted) {
                      unawaited(_saveFileToDevice(jsonString, fileName));
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.share),
                  title: Text(sheetContext.l10n.dataShareViaSystem),
                  onTap: () async {
                    final shareText = sheetContext.l10n.detailHistoryShareText(
                      widget.item.title,
                    );
                    Navigator.pop(sheetContext);
                    try {
                      final tempDir = await getTemporaryDirectory();
                      final tempFile = File('${tempDir.path}/$fileName');
                      await tempFile.writeAsString(jsonString);
                      await SharePlus.instance.share(
                        ShareParams(
                          files: [
                            XFile(tempFile.path, mimeType: 'application/json'),
                          ],
                          text: shareText,
                        ),
                      );
                    } catch (error) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              context.l10n.detailHistoryShareFailed('$error'),
                            ),
                          ),
                        );
                      }
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      );
    }
  }

  Future<void> _saveFileToDevice(String jsonString, String fileName) async {
    try {
      final bytes = utf8.encode(jsonString);
      final result = await FilePicker.saveFile(
        dialogTitle: context.l10n.detailSaveHistoryDialog,
        fileName: fileName,
        initialDirectory: '/storage/emulated/0/Download/MediaVore',
        bytes: bytes,
      );

      if (result != null && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.l10n.dataFileSaved)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.detailSaveFailed('$e'))),
        );
      }
    }
  }

  void _onGenreTapped(String genreName) {
    final genreId = GenreUtils.getGenreIdByName(genreName);
    if (genreId != null) {
      final provider = context.read<SearchProvider>();
      provider.clearFilters();
      provider.setFilters(genreIds: [genreId], type: widget.item.mediaType);
      provider.searchMedia('');
      provider.setSelectedTab(AppTab.discover);

      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  Future<void> _showMoreMenu(MediaItem item) async {
    final l10n = context.l10n;
    final manualSourceUrl = _manualMedia?.sourceUrl;
    final action = await showAppMenu<_MoreAction>(
      context: context,
      title: item.title,
      items: [
        if (item.isManual) ...[
          AppMenuItem(
            value: _MoreAction.editManual,
            label: l10n.manualMediaEditAction,
            icon: Icons.edit_outlined,
          ),
          if (manualSourceUrl != null && manualSourceUrl.isNotEmpty)
            AppMenuItem(
              value: _MoreAction.share,
              label: l10n.detailShare,
              icon: Icons.share,
            ),
        ] else
          AppMenuItem(
            value: _MoreAction.share,
            label: l10n.detailShare,
            subtitle: l10n.detailShareHint,
            icon: Icons.share,
          ),
        AppMenuItem(
          value: _MoreAction.exportHistory,
          label: l10n.detailExportHistory,
          icon: Icons.file_upload_outlined,
        ),
        if (_seenStatus.isNotEmpty)
          AppMenuItem(
            value: _MoreAction.clearHistory,
            label: l10n.seenClearHistory,
            icon: Icons.delete_outline,
            danger: true,
          ),
        if (item.isManual)
          AppMenuItem(
            value: _MoreAction.deleteManual,
            label: l10n.manualMediaDeleteAction,
            icon: Icons.delete_forever_outlined,
            danger: true,
          ),
      ],
    );
    if (action == null || !mounted) return;
    switch (action) {
      case _MoreAction.share:
        final shareText = item.isManual
            ? (manualSourceUrl ?? '')
            : MediaDetailPage.tmdbLink(item);
        if (shareText.isNotEmpty) {
          await (widget.onShare ?? _shareWithSystem)(shareText);
        }
      case _MoreAction.exportHistory:
        await _exportHistory();
      case _MoreAction.clearHistory:
        await _confirmClearHistory(item);
      case _MoreAction.editManual:
        await _editManualMedia();
      case _MoreAction.deleteManual:
        await _confirmDeleteManualMedia(item);
    }
  }

  Future<void> _editManualMedia() async {
    final manual = _manualMedia;
    if (manual == null) return;
    final updated = await Navigator.of(context).push<ManualMedia>(
      MaterialPageRoute<ManualMedia>(
        builder: (context) => ManualMediaFormPage(initialMedia: manual),
      ),
    );
    if (updated != null && mounted) {
      _episodesBySeason.clear();
      await _fetchMediaDetails();
    }
  }

  Future<void> _confirmDeleteManualMedia(MediaItem item) async {
    final l10n = context.l10n;
    final confirmed = await showAppDialog<bool>(
      context: context,
      title: l10n.manualMediaDeleteTitle,
      message: l10n.manualMediaDeleteMessage(item.title),
      actions: [
        AppDialogAction(label: l10n.commonCancel),
        AppDialogAction(
          label: l10n.manualMediaDeleteAction,
          value: true,
          danger: true,
        ),
      ],
    );
    if (confirmed != true || !mounted) return;
    await _searchProvider.deleteManualMedia(item.id);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  /// Removing viewings is never a single gesture: menu, then confirmation.
  Future<void> _confirmClearHistory(MediaItem item) async {
    final l10n = context.l10n;
    final confirmed = await showAppDialog<bool>(
      context: context,
      title: l10n.seenClearHistory,
      message: l10n.seenClearHistoryMessage(item.title),
      actions: [
        AppDialogAction(label: l10n.commonCancel),
        AppDialogAction(label: l10n.seenClearAll, value: true, danger: true),
      ],
    );
    if (confirmed != true || !mounted) return;
    await _searchProvider.removeFromSeen(item.id, item.mediaType);
  }

  void _openRelated(MediaItem item) => MediaDetailPage.show(context, item);

  @override
  Widget build(BuildContext context) {
    final item = _mediaDetails?.item ?? widget.item;
    final details = _mediaDetails;
    final loadError = _loadError;
    final l10n = context.l10n;
    final isTv = item.mediaType == MediaType.tv;
    final provider = context.watch<SearchProvider>();
    final inLists = provider.listNames
        .where((name) => provider.isItemInList(item, name))
        .map((name) => listDisplayName(l10n, name))
        .toList();

    const gap = SizedBox(height: 16);
    final seasons =
        isTv && (item.seasons != null || item.numberOfEpisodes != null)
        ? MediaDetailSeasons(
            item: item,
            seenStatus: _seenStatus,
            expandedSeason: _expandedSeason,
            episodesBySeason: _episodesBySeason,
            loadingSeasons: _loadingSeasons,
            onToggleSeason: _fetchSeasonDetails,
          )
        : null;

    return Scaffold(
      appBar: AppBar(),
      body: CustomScrollView(
        slivers: [
          SliverSafeArea(
            top: false,
            sliver: SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  MediaDetailHeader(
                    item: item,
                    seenStatus: _seenStatus,
                    showDetails: loadError == null,
                    onMore: () => _showMoreMenu(item),
                  ),
                  if (loadError != null) ...[
                    gap,
                    if (loadError == SearchErrorType.offline)
                      OfflineBanner(
                        title: l10n.detailOfflineMode,
                        message: l10n.detailOfflineMessage,
                      )
                    else
                      OfflineBanner(
                        icon: switch (loadError) {
                          SearchErrorType.missingApiKey ||
                          SearchErrorType.invalidApiKey => Icons.key_off,
                          _ => Icons.cloud_off,
                        },
                        title: searchErrorMessage(loadError, l10n),
                      ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        key: const Key('detail_retry'),
                        onPressed: _fetchMediaDetails,
                        icon: const Icon(Icons.refresh),
                        label: Text(l10n.commonTryAgain),
                      ),
                    ),
                  ],
                  gap,
                  MediaDetailActions(
                    item: item,
                    primary: isTv
                        ? null
                        : SeenManager(
                            key: ValueKey('seen_movie_${item.id}'),
                            item: item,
                            primary: true,
                          ),
                  ),
                  if (!isTv) MediaDetailMovieViewings(item: item),
                  if (isTv) ...[
                    WatchNextButton(
                      item: item,
                      onSeenChanged: _fetchSeenStatus,
                    ),
                    MediaDetailEarlyRelease(item: item),
                  ],
                  if (item.isManual &&
                      _manualMedia?.sourceUrl != null &&
                      _manualMedia!.sourceUrl!.isNotEmpty) ...[
                    gap,
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: OutlinedButton.icon(
                        key: const Key('media_detail_open_link'),
                        onPressed: () => unawaited(
                          openExternalUrl(_manualMedia!.sourceUrl!),
                        ),
                        icon: const Icon(Icons.open_in_new),
                        label: Text(l10n.manualMediaOpenLink),
                      ),
                    ),
                  ],
                  if (_isLoading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else ...[
                    // A series shows its seasons before anything else.
                    ?seasons,
                    if (loadError == null) ...[
                      if (item.genres != null && item.genres!.isNotEmpty) ...[
                        gap,
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final genre in item.genres!)
                              ActionChip(
                                label: Text(
                                  genre,
                                  style: const TextStyle(fontSize: 12),
                                ),
                                padding: EdgeInsets.zero,
                                visualDensity: VisualDensity.compact,
                                onPressed: () => _onGenreTapped(genre),
                              ),
                          ],
                        ),
                      ],
                      if (!item.isManual && details?.watchProviders != null)
                        MediaDetailWatchProviders(
                          watchProviders: details!.watchProviders,
                        ),
                      MediaDetailSynopsis(text: item.overview),
                      if (!item.isManual &&
                          details?.collection != null &&
                          details!.collection!.isNotEmpty) ...[
                        gap,
                        if (_sagaBooks.isEmpty)
                          MediaDetailSaga(
                            currentItem: item,
                            collection: details.collection,
                            onOpen: _openRelated,
                          )
                        else
                          MixedSagaSection(
                            name:
                                item.collectionName ??
                                _sagaBooks.first.seriesName ??
                                '',
                            books: _sagaBooks,
                            films: details.collection!,
                            booksFirst: false,
                            currentFilm: item,
                            onOpenBook: (book) => unawaited(
                              BookDetailPage.showLibraryBook(context, book),
                            ),
                            onOpenFilm: _openRelated,
                          ),
                      ],
                      if (!item.isManual)
                        MediaDetailTrailers(
                          videos: details?.videos,
                          onOpen: widget.onShare ?? _shareWithSystem,
                        ),
                      MediaDetailInfos(
                        item: item,
                        director: details?.director,
                        directorName: details?.director?.name,
                      ),
                      if (_sourceBooks.isNotEmpty) ...[
                        gap,
                        MediaDetailAdaptedFrom(
                          books: _sourceBooks,
                          onOpen: (link) => unawaited(_openSourceBook(link)),
                        ),
                      ],
                    ],
                    if (!item.isManual && details != null) ...[
                      MediaDetailCast(cast: details.cast),
                      MediaDetailRelated(
                        title: l10n.detailSimilar,
                        items: details.similar,
                        onOpen: _openRelated,
                      ),
                      MediaDetailRelated(
                        title: l10n.detailRecommendations,
                        items: details.recommendations,
                        onOpen: _openRelated,
                      ),
                    ],
                    if (inLists.isNotEmpty) ...[
                      gap,
                      Text(
                        l10n.detailInYourLists(inLists.join(', ')),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: context.appColors.text2,
                        ),
                      ),
                    ],
                  ],
                ]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

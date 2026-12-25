import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/utils/bounded_concurrency.dart';
import 'package:mediavore/core/utils/list_intersection_calculator.dart';
import 'package:mediavore/core/utils/list_share_codec.dart';
import 'package:mediavore/core/utils/tmdb_image_utils.dart';
import 'package:mediavore/core/widgets/app_message.dart';
import 'package:mediavore/core/widgets/empty_state.dart';
import 'package:mediavore/core/widgets/section_header.dart';
import 'package:mediavore/features/books/domain/entities/book_sources.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/domain/repositories/book_library_repository.dart';
import 'package:mediavore/features/books/presentation/pages/book_detail_page.dart';
import 'package:mediavore/features/books/presentation/providers/book_library_provider.dart';
import 'package:mediavore/features/books/presentation/widgets/book_cover.dart';
import 'package:mediavore/features/media_details/presentation/pages/media_detail_page.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mediavore/features/together/presentation/models/together_vote_engine.dart';
import 'package:mediavore/features/together/presentation/pages/together_vote_page.dart';
import 'package:mediavore/features/together/presentation/providers/together_session_provider.dart';
import 'package:provider/provider.dart';

class TogetherResultsPage extends StatefulWidget {
  const TogetherResultsPage({super.key});

  @override
  State<TogetherResultsPage> createState() => _TogetherResultsPageState();
}

class _TogetherResultsPageState extends State<TogetherResultsPage> {
  final Map<String, MediaItem> _mediaCache = {};
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadItemsDetails();
    });
  }

  Future<void> _loadItemsDetails() async {
    final searchProvider = context.read<SearchProvider>();
    final session = context.read<TogetherSessionProvider>();
    final l10n = context.l10n;

    // « Un livre » sessions need no TMDB fetch: the candidates come from the
    // local library, matched by Open Library work id.
    if (session.isBookSession) return;

    final hostListEntries = ListShareCodec.parseEntries(
      searchProvider.listEntries[session.selectedListName] ?? const [],
    ).where((e) => e.id > 0).toList();

    final allEntries = <SharedMediaEntry>{
      ...hostListEntries,
      for (final p in session.participants) ...p.entries,
    };

    if (allEntries.isEmpty) return;

    final entriesToFetch = allEntries.where((entry) {
      final key = '${entry.id}:${entry.type.name}';
      return !_mediaCache.containsKey(key);
    }).toList();

    if (entriesToFetch.isEmpty) return;

    setState(() => _isLoading = true);

    await mapWithConcurrency(entriesToFetch, 4, (entry) async {
      final key = '${entry.id}:${entry.type.name}';
      try {
        final details = await searchProvider.getMediaDetails(
          entry.id,
          entry.type,
        );
        _mediaCache[key] = details.item;
      } catch (_) {
        _mediaCache[key] = MediaItem(
          id: entry.id,
          title: l10n.commonUnknown,
          overview: '',
          releaseDate: '',
          mediaType: entry.type,
        );
      }
    });

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  void _onWatchThis(MediaItem item) {
    final session = context.read<TogetherSessionProvider>();
    session.reset();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => MediaDetailPage(item: item)),
    );
  }

  /// Maps every shared work id to the host's own book of that work (the first
  /// edition found in the library, « À lire » first). Work ids the host does
  /// not have — possible only in the « presque » section — stay unmapped.
  Map<String, LibraryBook> _workIdToBook(
    BookLibraryProvider library, {
    required bool toReadOnly,
  }) {
    final map = <String, LibraryBook>{};
    for (final book in library.books) {
      if (toReadOnly && book.status != BookStatus.toRead) continue;
      final workId = BookSources.workIdOf(book);
      if (workId != null) {
        map.putIfAbsent(workId, () => book);
      }
    }
    return map;
  }

  /// « On le commence »: moves [book] to « En cours » and offers an
  /// « Annuler » that restores its previous status.
  Future<void> _startBook(LibraryBook book) async {
    final l10n = context.l10n;
    final session = context.read<TogetherSessionProvider>();
    final repository = context.read<BookLibraryProvider>().repository;
    final snapshot = (
      status: book.status,
      page: book.currentPage,
      at: book.updatedAt,
    );
    try {
      await repository.setStatus(book.id, BookStatus.reading);
    } catch (e) {
      debugPrint('TogetherResultsPage: moving book to reading failed: $e');
      return;
    }
    if (!mounted) return;
    // The repository is captured before navigation: « Annuler » may fire after
    // this page was replaced by [BookDetailPage], so no [context] access here.
    showAppMessage(
      l10n.bookStatusChanged(l10n.bookStatusReading),
      actionLabel: l10n.commonUndo,
      onAction: () => unawaited(_undoStartBook(repository, book.id, snapshot)),
    );
    session.reset();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => BookDetailPage(
          source: book.source,
          sourceId: book.sourceId,
          initial: book,
        ),
      ),
    );
  }

  Future<void> _undoStartBook(
    BookLibraryRepository repository,
    int bookId,
    ({BookStatus status, int page, DateTime at}) snapshot,
  ) async {
    try {
      await repository.restoreProgress(
        bookId,
        status: snapshot.status,
        currentPage: snapshot.page,
        updatedAt: snapshot.at,
      );
    } catch (e) {
      debugPrint('TogetherResultsPage: undo failed: $e');
    }
  }

  void _pickRandom(List<SharedMediaEntry> candidates) {
    if (candidates.isEmpty) return;
    final random = math.Random();
    final pickedEntry = candidates[random.nextInt(candidates.length)];
    final key = '${pickedEntry.id}:${pickedEntry.type.name}';
    final item =
        _mediaCache[key] ??
        MediaItem(
          id: pickedEntry.id,
          title: 'Title',
          overview: '',
          releaseDate: '',
          mediaType: pickedEntry.type,
        );

    final l10n = context.l10n;
    final colors = context.appColors;

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.togetherRandomPick),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (item.posterPath != null && item.posterPath!.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(
                  TmdbImageUtils.buildUrl(
                    item.posterPath,
                    size: TmdbImageSize.w342,
                  )!,
                  height: 180,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            const SizedBox(height: 12),
            Text(
              item.title,
              style: Theme.of(
                ctx,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            if (item.voteAverage != null && item.voteAverage! > 0) ...[
              const SizedBox(height: 6),
              Text(
                '★ ${item.voteAverage!.toStringAsFixed(1)}',
                style: TextStyle(
                  color: colors.warning,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _pickRandom(candidates);
            },
            child: Text(l10n.homeTonightOtherIdea),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _onWatchThis(item);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.success,
              foregroundColor: contrastingForeground(colors.success),
            ),
            child: Text(l10n.togetherWatchThis),
          ),
        ],
      ),
    );
  }

  /// Random pick of a « Un livre » session: chooses a common book (or a
  /// « presque » one the host owns) and offers to start it.
  void _pickRandomBook(
    List<String> workIds,
    Map<String, LibraryBook> workIdToBook,
  ) {
    if (workIds.isEmpty) return;
    final random = math.Random();
    final workId = workIds[random.nextInt(workIds.length)];
    final book = workIdToBook[workId];
    if (book == null) {
      _pickRandomBook(workIds, workIdToBook);
      return;
    }

    final l10n = context.l10n;
    final colors = context.appColors;
    final year = book.firstPublishYear;

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.togetherRandomPick),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: BookCover(
                title: book.title,
                coverUrl: book.coverUrl,
                width: 120,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              book.title,
              style: Theme.of(
                ctx,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            if (book.authors.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                book.authors.join(', '),
                style: Theme.of(
                  ctx,
                ).textTheme.bodyMedium?.copyWith(color: colors.text2),
                textAlign: TextAlign.center,
              ),
            ],
            if (year != null) ...[
              const SizedBox(height: 4),
              Text(
                '$year',
                style: Theme.of(
                  ctx,
                ).textTheme.bodyMedium?.copyWith(color: colors.text2),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _pickRandomBook(workIds, workIdToBook);
            },
            child: Text(l10n.homeTonightOtherIdea),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              unawaited(_startBook(book));
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.book,
              foregroundColor: contrastingForeground(colors.book),
            ),
            child: Text(l10n.togetherStartBook),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final theme = Theme.of(context);
    final searchProvider = context.watch<SearchProvider>();
    final session = context.watch<TogetherSessionProvider>();
    final bookLibrary = context.watch<BookLibraryProvider>();
    final isBook = session.isBookSession;

    final hostListEntries = ListShareCodec.parseEntries(
      searchProvider.listEntries[session.selectedListName] ?? const [],
    ).where((e) => e.id > 0).toList();

    // « Un livre » sessions share the host's « À lire » books by work id.
    final hostBookWorkIds = isBook
        ? bookLibrary
              .ofStatus(BookStatus.toRead)
              .map(BookSources.workIdOf)
              .whereType<String>()
              .toList()
        : const <String>[];

    final seenKeys = {
      for (final s in searchProvider.seenItems) (s.tmdbId, s.type),
    };

    final allLists = [
      (
        name: l10n.togetherYouHost,
        initials: l10n.togetherHostInitials,
        entries: hostListEntries,
      ),
      for (final p in session.participants)
        (name: p.name, initials: p.initials, entries: p.entries),
    ];

    final result = isBook
        ? null
        : ListIntersectionCalculator.multiIntersect(
            lists: allLists,
            typeFilter: session.selectedType,
            hideSeen: session.hideSeen,
            seenKeys: seenKeys,
          );

    final bookResult = isBook
        ? ListIntersectionCalculator.multiIntersectBooks(
            lists: [
              (
                name: l10n.togetherYouHost,
                initials: l10n.togetherHostInitials,
                bookWorkIds: hostBookWorkIds,
              ),
              for (final p in session.participants)
                (
                  name: p.name,
                  initials: p.initials,
                  bookWorkIds: p.bookWorkIds,
                ),
            ],
          )
        : null;

    // Host's own edition of each shared work; the winner is always in the
    // host's library (it belongs to every list, the host's included).
    final workIdToBook = isBook
        ? _workIdToBook(bookLibrary, toReadOnly: false)
        : const <String, LibraryBook>{};

    // Sort common entries by rating descending
    final commonSorted =
        List<SharedMediaEntry>.from(result?.commonEntries ?? const [])
          ..sort((a, b) {
            final itemA = _mediaCache['${a.id}:${a.type.name}'];
            final itemB = _mediaCache['${b.id}:${b.type.name}'];
            final ratingA = itemA?.voteAverage ?? 0;
            final ratingB = itemB?.voteAverage ?? 0;
            return ratingB.compareTo(ratingA);
          });

    final almostSorted =
        List<SharedMediaEntry>.from(result?.almostEntries ?? const [])
          ..sort((a, b) {
            final itemA = _mediaCache['${a.id}:${a.type.name}'];
            final itemB = _mediaCache['${b.id}:${b.type.name}'];
            final ratingA = itemA?.voteAverage ?? 0;
            final ratingB = itemB?.voteAverage ?? 0;
            return ratingB.compareTo(ratingA);
          });

    // Book work ids, sorted by the host edition's first publication year
    // descending.
    int yearOf(String workId) => workIdToBook[workId]?.firstPublishYear ?? 0;
    final commonWorkIds = List<String>.from(
      bookResult?.commonWorkIds ?? const [],
    )..sort((a, b) => yearOf(b).compareTo(yearOf(a)));
    final almostWorkIds = List<String>.from(
      bookResult?.almostWorkIds ?? const [],
    )..sort((a, b) => yearOf(b).compareTo(yearOf(a)));

    final totalParticipants = allLists.length;
    final commonCount = isBook ? commonWorkIds.length : commonSorted.length;
    final almostCount = isBook ? almostWorkIds.length : almostSorted.length;

    // Books the host can actually start: the pickable works she owns.
    final pickableBookIds = isBook
        ? (commonWorkIds.isNotEmpty ? commonWorkIds : almostWorkIds)
              .where((id) => workIdToBook[id] != null)
              .toList()
        : null;
    final hasPickable = isBook
        ? pickableBookIds!.isNotEmpty
        : commonSorted.isNotEmpty || almostSorted.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.togetherCommonCount(commonCount)),
        actions: [
          IconButton(
            key: const Key('together_results_reset_button'),
            icon: const Icon(Icons.refresh),
            tooltip: l10n.togetherResetSession,
            onPressed: () {
              showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(l10n.togetherResetSession),
                  content: Text(l10n.togetherResetConfirm),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(l10n.commonCancel),
                    ),
                    TextButton(
                      key: const Key('together_reset_confirm_button'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        session.reset();
                        Navigator.pop(context);
                      },
                      child: Text(l10n.commonConfirm),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Filter row (« À lire » has no seen state)
                        if (!isBook)
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: FilterChip(
                              key: const Key('together_hide_seen_chip'),
                              selected: session.hideSeen,
                              label: Text(l10n.togetherHideSeen),
                              onSelected: session.setHideSeen,
                            ),
                          ),

                        // If more than 6 common titles, announce limit for voting
                        if (commonCount > 6) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: colors.primary.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.info_outline,
                                  size: 20,
                                  color: colors.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    l10n.togetherVoteLimitNotice(commonCount),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),

                // Common titles or Empty state
                if (commonCount == 0)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 32,
                      ),
                      child: EmptyState(
                        icon: Icons.search_off,
                        title: l10n.togetherEmptyCommonTitle,
                        message: l10n.togetherEmptyCommonMessage,
                      ),
                    ),
                  )
                else if (isBook)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final workId = commonWorkIds[index];
                        final book = workIdToBook[workId];
                        final initials =
                            bookResult!.participantInitials[workId] ?? const [];

                        return _buildBookTile(
                          book: book,
                          workId: workId,
                          initials: initials,
                          colors: colors,
                          theme: theme,
                          l10n: l10n,
                        );
                      }, childCount: commonWorkIds.length),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final entry = commonSorted[index];
                        final key = '${entry.id}:${entry.type.name}';
                        final item =
                            _mediaCache[key] ??
                            MediaItem(
                              id: entry.id,
                              title: '...',
                              overview: '',
                              releaseDate: '',
                              mediaType: entry.type,
                            );
                        final initials =
                            result!.participantInitials[key] ?? const [];

                        return _buildMediaTile(
                          item: item,
                          initials: initials,
                          colors: colors,
                          theme: theme,
                        );
                      }, childCount: commonSorted.length),
                    ),
                  ),

                // Almost section (N-1 out of N, for N >= 3)
                if (totalParticipants >= 3 && almostCount > 0) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                      child: SectionHeader(
                        title: l10n.togetherAlmostSection(
                          totalParticipants - 1,
                          totalParticipants,
                        ),
                      ),
                    ),
                  ),
                  if (isBook)
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate((context, index) {
                          final workId = almostWorkIds[index];
                          final book = workIdToBook[workId];
                          final initials =
                              bookResult!.participantInitials[workId] ??
                              const [];

                          return _buildBookTile(
                            book: book,
                            workId: workId,
                            initials: initials,
                            colors: colors,
                            theme: theme,
                            l10n: l10n,
                          );
                        }, childCount: almostWorkIds.length),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate((context, index) {
                          final entry = almostSorted[index];
                          final key = '${entry.id}:${entry.type.name}';
                          final item =
                              _mediaCache[key] ??
                              MediaItem(
                                id: entry.id,
                                title: '...',
                                overview: '',
                                releaseDate: '',
                                mediaType: entry.type,
                              );
                          final initials =
                              result!.participantInitials[key] ?? const [];

                          return _buildMediaTile(
                            item: item,
                            initials: initials,
                            colors: colors,
                            theme: theme,
                          );
                        }, childCount: almostSorted.length),
                      ),
                    ),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 100)),
              ],
            ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surface,
            border: Border(top: BorderSide(color: colors.border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('together_random_pick_button'),
                  onPressed: hasPickable
                      ? () {
                          if (isBook) {
                            _pickRandomBook(pickableBookIds!, workIdToBook);
                          } else {
                            _pickRandom(
                              commonSorted.isNotEmpty
                                  ? commonSorted
                                  : almostSorted,
                            );
                          }
                        }
                      : null,
                  icon: const Icon(Icons.casino_outlined),
                  label: Text(l10n.togetherRandomPick),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  key: const Key('together_swipe_vote_button'),
                  onPressed: commonCount > 0
                      ? () {
                          session.startVote();
                          final candidates = isBook
                              ? commonWorkIds
                                    .take(6)
                                    .map((id) => workIdToBook[id])
                                    .whereType<LibraryBook>()
                                    .map(
                                      (b) =>
                                          TogetherVoteCandidate.book(book: b),
                                    )
                                    .toList()
                              : commonSorted.take(6).map((entry) {
                                  final key = '${entry.id}:${entry.type.name}';
                                  final item =
                                      _mediaCache[key] ??
                                      MediaItem(
                                        id: entry.id,
                                        title: 'Title ${entry.id}',
                                        overview: '',
                                        releaseDate: '',
                                        mediaType: entry.type,
                                      );
                                  return TogetherVoteCandidate(item: item);
                                }).toList();

                          final participantNames = [
                            l10n.togetherYouHost,
                            for (final p in session.participants) p.name,
                          ];

                          Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => TogetherVotePage(
                                candidates: candidates,
                                participants: participantNames,
                              ),
                            ),
                          );
                        }
                      : null,
                  icon: const Icon(Icons.how_to_vote),
                  label: Text(l10n.togetherSwipeVote),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.primary,
                    foregroundColor: contrastingForeground(colors.primary),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMediaTile({
    required MediaItem item,
    required List<String> initials,
    required AppThemeExtension colors,
    required ThemeData theme,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: colors.surface2,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            width: 44,
            height: 64,
            child: item.posterPath != null && item.posterPath!.isNotEmpty
                ? Image.network(
                    TmdbImageUtils.buildUrl(item.posterPath)!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        Icon(Icons.movie, color: colors.placeholder),
                  )
                : Icon(
                    item.mediaType == MediaType.tv ? Icons.tv : Icons.movie,
                    color: colors.placeholder,
                  ),
          ),
        ),
        title: Text(
          item.title,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Row(
          children: [
            if (item.releaseDate.length >= 4)
              Text(
                item.releaseDate.substring(0, 4),
                style: theme.textTheme.bodySmall?.copyWith(color: colors.text2),
              ),
            if (item.voteAverage != null && item.voteAverage! > 0) ...[
              const SizedBox(width: 6),
              Text(
                '★ ${item.voteAverage!.toStringAsFixed(1)}',
                style: TextStyle(
                  color: colors.warning,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
            const Spacer(),
            Wrap(
              spacing: 4,
              children: [
                for (final init in initials)
                  CircleAvatar(
                    radius: 10,
                    backgroundColor: colors.primary,
                    child: Text(
                      init,
                      style: TextStyle(
                        fontSize: 8,
                        color: contrastingForeground(colors.primary),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
        trailing: IconButton(
          icon: Icon(Icons.play_circle_outline, color: colors.success),
          tooltip: context.l10n.togetherWatchThis,
          onPressed: () => _onWatchThis(item),
        ),
      ),
    );
  }

  /// Book tile of a « Un livre » session. [book] is the host's own edition of
  /// [workId]; it can be `null` for a « presque » work the host does not have
  /// (nothing to show or start on this phone).
  Widget _buildBookTile({
    required LibraryBook? book,
    required String workId,
    required List<String> initials,
    required AppThemeExtension colors,
    required ThemeData theme,
    required AppLocalizations l10n,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: colors.surface2,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            width: 44,
            height: 66,
            child: book != null
                ? BookCover(
                    title: book.title,
                    coverUrl: book.coverUrl,
                    width: 44,
                  )
                : ColoredBox(
                    color: colors.book,
                    child: const Icon(Icons.menu_book, color: Colors.white),
                  ),
          ),
        ),
        title: Text(
          book?.title ?? workId,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Row(
          children: [
            if (book != null && book.authors.isNotEmpty)
              Expanded(
                child: Text(
                  book.authors.join(', '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.text2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            if (book?.firstPublishYear != null) ...[
              const SizedBox(width: 6),
              Text(
                '${book!.firstPublishYear}',
                style: theme.textTheme.bodySmall?.copyWith(color: colors.text2),
              ),
            ],
            const Spacer(),
            Wrap(
              spacing: 4,
              children: [
                for (final init in initials)
                  CircleAvatar(
                    radius: 10,
                    backgroundColor: colors.primary,
                    child: Text(
                      init,
                      style: TextStyle(
                        fontSize: 8,
                        color: contrastingForeground(colors.primary),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
        trailing: book == null
            ? null
            : IconButton(
                icon: Icon(Icons.menu_book, color: colors.book),
                tooltip: l10n.togetherStartBook,
                onPressed: () => unawaited(_startBook(book)),
              ),
      ),
    );
  }
}

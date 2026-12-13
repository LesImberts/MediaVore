import 'package:flutter/material.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/utils/saga_sort.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/domain/services/series_name.dart';
import 'package:mediavore/features/books/presentation/widgets/book_cover.dart';
import 'package:mediavore/features/media_details/presentation/widgets/detail/media_detail_saga.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:provider/provider.dart';

/// Saga of a book cycle and the TMDB film collection linked to it, on the
/// book and film detail pages.
///
/// « Saga · {name} » header with a combined counter (« 1 film vu sur 2 · 1
/// livre lu sur 2 », one part per present row), then the « Livres » and
/// « Films » rows in the order of the page ([booksFirst] on the book page,
/// films first on the film/series page).
class MixedSagaSection extends StatelessWidget {
  const MixedSagaSection({
    super.key,
    required this.name,
    required this.books,
    required this.films,
    required this.booksFirst,
    this.currentBookId,
    this.currentFilm,
    this.onOpenBook,
    this.onOpenFilm,
  });

  /// « n films vus sur m · k livres lus sur l » combined counter.
  static const Key counterKey = Key('mixed_saga_counter');

  /// « Saga · {name} »: the TMDB collection name, else the cycle name.
  final String name;

  /// Library books of the cycle, already sorted for the saga.
  final List<LibraryBook> books;

  /// Films of the TMDB collection, in any order (sorted here).
  final List<MediaItem> films;

  /// `true` on the book page (« Livres » first), `false` on the title pages.
  final bool booksFirst;

  /// Book of the open page, drawn with « This title » in the books row.
  final int? currentBookId;

  /// Title of the open page, drawn with « This title » in the films row and
  /// used to pick the « add missing » target list.
  final MediaItem? currentFilm;

  final ValueChanged<LibraryBook>? onOpenBook;
  final ValueChanged<MediaItem>? onOpenFilm;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = context.appColors;

    final sortedFilms = sortSagaByDate(films);
    final searchProvider = context.watch<SearchProvider>();
    final seenFilms = sortedFilms
        .where((f) => searchProvider.getSeenCount(f) > 0)
        .length;
    final readBooks = books
        .where((b) => b.readCount > 0 || b.status == BookStatus.read)
        .length;

    final String counter;
    if (sortedFilms.isEmpty) {
      counter = l10n.sagaReadCount(readBooks, books.length);
    } else if (books.isEmpty) {
      counter = l10n.sagaSeenCount(seenFilms, sortedFilms.length);
    } else {
      counter = l10n.sagaMixedCount(
        seenFilms,
        sortedFilms.length,
        readBooks,
        books.length,
      );
    }

    final trimmedName = name.trim();
    final headerTitle = trimmedName.isEmpty
        ? l10n.sagaHeaderDefault
        : l10n.sagaHeader(trimmedName);

    final targetList = searchProvider.listNames.firstWhere(
      (listName) =>
          currentFilm != null &&
          searchProvider.isItemInList(currentFilm!, listName),
      orElse: () => searchProvider.listNames.firstOrNull ?? 'watchlist',
    );

    final filmsRow = _SagaFilmsRow(
      films: sortedFilms,
      currentFilm: currentFilm,
      targetList: targetList,
      onOpen: onOpenFilm,
    );
    final booksRow = _SagaBooksRow(
      books: books,
      currentBookId: currentBookId,
      onOpen: onOpenBook,
    );

    // A row is only rendered when it has content: a book cycle alone never
    // shows an empty « Films » row, and vice-versa.
    final List<Widget> rows;
    if (booksFirst) {
      rows = [
        if (books.isNotEmpty) ...[
          booksRow,
          if (films.isNotEmpty) const SizedBox(height: 16),
        ],
        if (films.isNotEmpty) filmsRow,
      ];
    } else {
      rows = [
        if (films.isNotEmpty) ...[
          filmsRow,
          if (books.isNotEmpty) const SizedBox(height: 16),
        ],
        if (books.isNotEmpty) booksRow,
      ];
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                headerTitle,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              counter,
              key: counterKey,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.text2),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ...rows,
      ],
    );
  }
}

/// « Livres » row of the mixed saga: the books of the cycle.
class _SagaBooksRow extends StatelessWidget {
  const _SagaBooksRow({
    required this.books,
    required this.currentBookId,
    required this.onOpen,
  });

  final List<LibraryBook> books;
  final int? currentBookId;
  final ValueChanged<LibraryBook>? onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.sagaBooksRow,
          style: theme.textTheme.labelLarge?.copyWith(
            color: context.appColors.text2,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 224,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: books.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final book = books[index];
              return _SagaBookCard(
                book: book,
                isCurrent: book.id == currentBookId,
                // The open book is not reopened on top of itself.
                onTap: book.id == currentBookId || onOpen == null
                    ? null
                    : () => onOpen!(book),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// « Films » row of the mixed saga: the films of the TMDB collection.
class _SagaFilmsRow extends StatelessWidget {
  const _SagaFilmsRow({
    required this.films,
    required this.currentFilm,
    required this.targetList,
    required this.onOpen,
  });

  /// Films of the collection, already sorted chronologically.
  final List<MediaItem> films;
  final MediaItem? currentFilm;
  final String targetList;
  final ValueChanged<MediaItem>? onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final searchProvider = context.watch<SearchProvider>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.sagaFilmsRow,
          style: theme.textTheme.labelLarge?.copyWith(
            color: context.appColors.text2,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 228,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: films.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final item = films[index];
              return SagaFilmCard(
                item: item,
                index: index + 1,
                isCurrent: item.id == currentFilm?.id,
                isSeen: searchProvider.getSeenCount(item) > 0,
                onTap: item.id == currentFilm?.id || onOpen == null
                    ? null
                    : () => onOpen!(item),
              );
            },
          ),
        ),
        SagaAddMissingButton(films: films, targetList: targetList),
      ],
    );
  }
}

/// Book card of a mixed saga row: cover with volume badge, read check and
/// « This title » banner, then title and year.
class _SagaBookCard extends StatelessWidget {
  const _SagaBookCard({
    required this.book,
    required this.isCurrent,
    required this.onTap,
  });

  final LibraryBook book;
  final bool isCurrent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final theme = Theme.of(context);
    final position = book.seriesPosition;
    final isRead = book.readCount > 0 || book.status == BookStatus.read;
    final year = book.firstPublishYear;

    return Semantics(
      button: onTap != null,
      label: isCurrent ? '${book.title} (${l10n.sagaCurrentItem})' : book.title,
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: 104,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  BookCover(title: book.title, coverUrl: book.coverUrl),
                  // Volume badge on top-left.
                  if (position != null)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: _SagaBadge(
                        text: SeriesName.formatPosition(position),
                      ),
                    ),
                  // Read checkmark on top-right.
                  if (isRead)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.check_circle,
                          color: colors.success,
                          size: 18,
                        ),
                      ),
                    ),
                  // « This title » bottom banner.
                  if (isCurrent)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        color: colors.primary,
                        child: Text(
                          l10n.sagaCurrentItem,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: colors.onPrimary,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                book.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (year != null)
                Text(
                  '$year',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.text2,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small dark badge of a saga card (volume number, film index).
class _SagaBadge extends StatelessWidget {
  const _SagaBadge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/widgets/app_card.dart';
import 'package:mediavore/core/widgets/media_kind.dart';
import 'package:mediavore/core/widgets/media_poster_card.dart';
import 'package:mediavore/core/widgets/section_header.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';

/// Name of the fixed book list of [status]: « À lire », « En cours », « Lus ».
String bookListName(AppLocalizations l10n, BookStatus status) =>
    switch (status) {
      BookStatus.toRead => l10n.bookStatusToRead,
      BookStatus.reading => l10n.bookStatusReading,
      BookStatus.read => l10n.bookListRead,
    };

/// « Livres » block of Library › Lists: the three fixed lists, one row each
/// with up to three covers and a count.
class BookListsCard extends StatelessWidget {
  const BookListsCard({super.key, required this.booksOf, required this.onOpen});

  /// Books of a status, in the list's order.
  final List<LibraryBook> Function(BookStatus status) booksOf;

  final ValueChanged<BookStatus> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: l10n.discoverTypeBooks),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            l10n.libraryBookListsHelp,
            key: const Key('library_book_lists_help'),
            style: textTheme.bodySmall?.copyWith(color: colors.text2),
          ),
        ),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final status in BookStatus.values) ...[
                if (status.index > 0)
                  Divider(height: 1, thickness: 1, color: colors.border),
                _BookListRow(
                  key: ValueKey('library_book_list_${status.name}'),
                  name: bookListName(l10n, status),
                  books: booksOf(status),
                  onTap: () => onOpen(status),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _BookListRow extends StatelessWidget {
  const _BookListRow({
    super.key,
    required this.name,
    required this.books,
    required this.onTap,
  });

  final String name;
  final List<LibraryBook> books;
  final VoidCallback onTap;

  static const int _previewCount = 3;
  static const double _width = 30;
  static const double _height = 46;
  static const double _shift = 11;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final previews = books.take(_previewCount).toList();
    return Semantics(
      button: true,
      label: l10n.libraryBookListRowLabel(name, books.length),
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 70),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                SizedBox(
                  width: _width + _shift * (_previewCount - 1),
                  height: _height,
                  child: Stack(
                    children: [
                      for (var i = 0; i < previews.length; i++)
                        PositionedDirectional(
                          start: i * _shift,
                          top: 0,
                          width: _width,
                          height: _height,
                          child: MediaPosterCard(
                            compact: true,
                            showType: false,
                            data: MediaPosterData(
                              title: previews[i].title,
                              kind: MediaKind.book,
                              imageUrl: previews[i].coverUrl,
                            ),
                          ),
                        ),
                      if (previews.isEmpty)
                        Container(
                          width: _width,
                          height: _height,
                          decoration: BoxDecoration(
                            color: colors.surface2,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Icon(
                            MediaKind.book.icon,
                            size: 16,
                            color: colors.text2,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${books.length}',
                  style: textTheme.bodySmall?.copyWith(color: colors.text2),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right, size: 20, color: colors.text2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

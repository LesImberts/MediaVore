import 'package:flutter/material.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/widgets/media_poster_card.dart';
import 'package:mediavore/core/widgets/section_header.dart';
import 'package:mediavore/features/books/domain/entities/book_sources.dart';
import 'package:mediavore/features/books/presentation/pages/book_detail_page.dart';
import 'package:mediavore/features/books/presentation/providers/book_search_provider.dart';
import 'package:mediavore/features/books/presentation/widgets/book_poster.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:provider/provider.dart';

/// Horizontal carousel of the books trending on Open Library this week, shown
/// in Explore « Tout » under the « Because you » row (no query, books allowed
/// by the filters, at least three results).
class TrendingBooksRow extends StatelessWidget {
  const TrendingBooksRow({super.key, required this.books});

  final BookSearchProvider books;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final visible = books.visibleTrending(
      context.watch<SearchProvider>().filters,
    );
    if (visible.length < 3) return const SizedBox.shrink();

    final textScale = MediaQuery.textScalerOf(context).scale(12) / 12;

    return Column(
      key: const Key('discovery_trending_books_section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          key: const Key('discovery_trending_books_header'),
          title: l10n.discoverTrendingBooks,
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 160 + 40 * textScale,
          child: ListView.builder(
            key: const Key('discovery_trending_books_list'),
            scrollDirection: Axis.horizontal,
            itemCount: visible.length,
            itemBuilder: (context, index) {
              final book = visible[index];
              final key = BookSources.keyOf(book);
              return Container(
                width: 110,
                margin: const EdgeInsetsDirectional.only(end: 12),
                child: MediaPosterCard(
                  key: ValueKey('trending_book_${key?.$1}:${key?.$2}'),
                  data: bookPosterData(
                    l10n,
                    book,
                    status: books.statusOf(book),
                  ),
                  onTap: () => BookDetailPage.showRemoteBook(context, book),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

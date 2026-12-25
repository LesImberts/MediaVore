import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:mediavore/core/theme/app_palette.dart';

/// Book cover: the image when [coverUrl] loads, else the title on the book
/// color. A darker left edge draws the spine, as in the design.
class BookCover extends StatelessWidget {
  const BookCover({
    super.key,
    required this.title,
    this.coverUrl,
    this.width = 104,
  });

  final String title;
  final String? coverUrl;
  final double width;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final placeholder = Container(
      color: colors.book,
      alignment: Alignment.bottomLeft,
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      child: Text(
        title,
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    final url = coverUrl;
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        child: AspectRatio(
          aspectRatio: 2 / 3,
          child: ClipRRect(
            borderRadius: const BorderRadius.horizontal(
              left: Radius.circular(3),
              right: Radius.circular(8),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (url == null)
                  placeholder
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final maxWidth = constraints.maxWidth;
                      return CachedNetworkImage(
                        imageUrl: url,
                        // Decode at the display size instead of the full
                        // source size.
                        memCacheWidth: maxWidth.isFinite && maxWidth > 0
                            ? (maxWidth *
                                      MediaQuery.devicePixelRatioOf(context))
                                  .round()
                            : null,
                        fit: BoxFit.cover,
                        fadeInDuration: Duration.zero,
                        fadeOutDuration: Duration.zero,
                        placeholder: (_, _) => placeholder,
                        errorWidget: (_, _, _) => placeholder,
                      );
                    },
                  ),
                const Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: 6,
                  child: ColoredBox(color: Color(0x47000000)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:mediavore/core/utils/bounded_concurrency.dart';
import 'package:mediavore/features/media_details/data/datasources/video_link_resolver.dart';

/// Maximum number of links resolved per paste.
const int maxEpisodeLinksPerPaste = 200;

/// Result of resolving one pasted video link into a manual series episode.
///
/// [sourceUrl] is always set (the normalized link). The other fields come from
/// the video platform metadata and stay `null` when the link failed or the
/// source did not provide them.
class EpisodeLinkResult {
  const EpisodeLinkResult({
    required this.sourceUrl,
    this.title,
    this.author,
    this.thumbnailUrl,
    this.runtime,
    this.releaseDate,
    this.sourceProvider,
  });

  /// Normalized link the episode was built from.
  final String sourceUrl;

  final String? title;

  /// Channel / uploader name.
  final String? author;

  final String? thumbnailUrl;

  /// Total length in minutes.
  final int? runtime;

  /// Release date as `yyyy-MM-dd`.
  final String? releaseDate;

  /// Video platform this link belongs to, or `null` when resolution failed.
  final VideoLinkProvider? sourceProvider;

  /// Whether any metadata could be extracted. A failed link keeps only
  /// [sourceUrl], so no title ever lands here from a failure.
  bool get hasMetadata => title != null;
}

/// Resolves [links] into one [EpisodeLinkResult] per link, in pasted order.
///
/// Each raw link is trimmed and normalized with
/// [VideoLinkResolver.normalizeVideoUrl]; empty lines are dropped and links
/// that normalize to the same URL as another link of the paste, or that
/// already appear (normalized) in [existingUrls], are resolved only once.
/// At most [maxEpisodeLinksPerPaste] links are resolved per call.
///
/// Resolving runs with a bounded [concurrency] through
/// [mapWithConcurrency], so results keep the pasted order. [onProgress] is
/// invoked with the number of links resolved so far over the (deduplicated)
/// total as each link finishes.
///
/// A link that fails ([VideoLinkException] or any other error) still yields a
/// result holding only its normalized [EpisodeLinkResult.sourceUrl], so the
/// episode order is preserved.
Future<List<EpisodeLinkResult>> resolveEpisodeLinks(
  VideoLinkResolver resolver,
  List<String> links, {
  List<String> existingUrls = const [],
  int concurrency = 4,
  void Function(int done, int total)? onProgress,
}) async {
  final seen = <String>{...existingUrls};
  final unique = <String>[];
  for (final raw in links) {
    final normalized = VideoLinkResolver.normalizeVideoUrl(raw);
    if (normalized.isEmpty || !seen.add(normalized)) continue;
    unique.add(normalized);
    if (unique.length >= maxEpisodeLinksPerPaste) break;
  }
  final total = unique.length;
  var done = 0;
  final results = await mapWithConcurrency(unique, concurrency, (url) async {
    try {
      final draft = await resolver.resolve(url);
      return EpisodeLinkResult(
        sourceUrl: url,
        title: draft.title,
        author: draft.author,
        thumbnailUrl: draft.thumbnailUrl,
        runtime: draft.durationMinutes,
        releaseDate: draft.releaseDate,
        sourceProvider: draft.sourceProvider,
      );
    } catch (_) {
      // Keep the order: the failed link still becomes a link-only episode.
      return EpisodeLinkResult(sourceUrl: url);
    } finally {
      onProgress?.call(++done, total);
    }
  });
  return results;
}

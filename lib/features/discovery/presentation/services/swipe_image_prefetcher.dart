import 'dart:async';
import 'dart:collection';

import 'package:mediavore/core/utils/tmdb_image_utils.dart';
import 'package:mediavore/features/search/presentation/providers/swiper_provider.dart';

/// The exact image URLs a [SwipeCard] displays for [candidate]: the book cover
/// as-is, the movie poster at w780, or the saga thumbnails at w185. Null/empty
/// and local paths are skipped, like the card does.
List<String> swipeCandidateImageUrls(SwipeCardCandidate candidate) {
  final book = candidate.book;
  if (book != null) {
    final coverUrl = book.coverUrl;
    if (coverUrl == null || coverUrl.isEmpty) return const [];
    return [coverUrl];
  }
  if (candidate.isSaga) {
    final urls = <String>[];
    for (final movie in candidate.sagaItems) {
      final url = TmdbImageUtils.buildUrl(movie.posterPath);
      if (url != null) urls.add(url);
    }
    return urls;
  }
  final url = TmdbImageUtils.buildUrl(
    candidate.item.posterPath,
    size: TmdbImageSize.w780,
  );
  return url == null ? const [] : [url];
}

/// Prefetches the covers of the next candidates so the upcoming [SwipeCard]
/// paints them synchronously, without the placeholder flash.
class SwipeImagePrefetcher {
  SwipeImagePrefetcher({
    required Future<void> Function(String url) load,
    this.lookahead = 3,
  }) : _load = load;

  final Future<void> Function(String url) _load;

  /// Candidates after the current one whose covers are prefetched.
  final int lookahead;

  /// URLs already requested, insertion-ordered; bounded to [_maxTracked].
  final LinkedHashSet<String> _requested = LinkedHashSet<String>();

  /// Upper bound of [_requested]: keeps memory flat over a long session.
  static const int _maxTracked = 50;

  /// Requests the covers of the first [lookahead] + 1 candidates of [deck].
  ///
  /// Fire and forget: an error never escapes, a failing URL is requested again
  /// by a later call, and the placeholder stays the fallback.
  void prefetch(List<SwipeCardCandidate> deck) {
    for (final candidate in deck.take(lookahead + 1)) {
      for (final url in swipeCandidateImageUrls(candidate)) {
        if (_requested.contains(url)) continue;
        _track(url);
        unawaited(_loadSafely(url));
      }
    }
  }

  void _track(String url) {
    if (_requested.length >= _maxTracked) {
      _requested.remove(_requested.first);
    }
    _requested.add(url);
  }

  Future<void> _loadSafely(String url) async {
    try {
      await _load(url);
    } catch (_) {
      // Let a later call retry the URL.
      _requested.remove(url);
    }
  }
}

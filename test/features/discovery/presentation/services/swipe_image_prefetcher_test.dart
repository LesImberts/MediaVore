import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/discovery/presentation/services/swipe_image_prefetcher.dart';
import 'package:mediavore/features/search/presentation/providers/swiper_provider.dart';

SwipeCardCandidate movieCandidate(int id, {String? posterPath}) {
  return SwipeCardCandidate(
    item: MediaItem(
      id: id,
      title: 'Movie $id',
      overview: '',
      releaseDate: '2020',
      posterPath: posterPath,
    ),
  );
}

void main() {
  group('swipeCandidateImageUrls', () {
    test('should map a book to its cover URL', () {
      const book = Book(
        title: 'Dune',
        coverUrl: 'https://covers.openlibrary.org/b/id/1-L.jpg',
      );
      expect(swipeCandidateImageUrls(SwipeCardCandidate.forBook(book)), [
        'https://covers.openlibrary.org/b/id/1-L.jpg',
      ]);
    });

    test('should skip a book without a cover', () {
      const book = Book(title: 'Dune');
      expect(
        swipeCandidateImageUrls(SwipeCardCandidate.forBook(book)),
        isEmpty,
      );
    });

    test('should skip an empty book cover URL', () {
      const book = Book(title: 'Dune', coverUrl: '');
      expect(
        swipeCandidateImageUrls(SwipeCardCandidate.forBook(book)),
        isEmpty,
      );
    });

    test('should map a movie to its w780 poster URL', () {
      final candidate = movieCandidate(1, posterPath: '/inception.jpg');
      expect(swipeCandidateImageUrls(candidate), [
        'https://image.tmdb.org/t/p/w780/inception.jpg',
      ]);
    });

    test('should skip a movie without a poster', () {
      expect(swipeCandidateImageUrls(movieCandidate(1)), isEmpty);
    });

    test('should map a saga to its w185 thumbnail poster URLs', () {
      final first = movieCandidate(1, posterPath: '/first.jpg');
      final second = movieCandidate(2, posterPath: '/second.jpg');
      final candidate = SwipeCardCandidate(
        item: first.item,
        collectionId: 9,
        collectionName: 'Saga',
        sagaItems: [first.item, second.item],
      );
      expect(swipeCandidateImageUrls(candidate), [
        'https://image.tmdb.org/t/p/w185/first.jpg',
        'https://image.tmdb.org/t/p/w185/second.jpg',
      ]);
    });

    test('should skip saga movies without a poster', () {
      final first = movieCandidate(1, posterPath: '/first.jpg');
      final second = movieCandidate(2);
      final candidate = SwipeCardCandidate(
        item: first.item,
        collectionId: 9,
        collectionName: 'Saga',
        sagaItems: [first.item, second.item],
      );
      expect(swipeCandidateImageUrls(candidate), [
        'https://image.tmdb.org/t/p/w185/first.jpg',
      ]);
    });
  });

  group('SwipeImagePrefetcher', () {
    test('should request only the current and lookahead candidates', () {
      final requested = <String>[];
      final prefetcher = SwipeImagePrefetcher(
        load: (url) async => requested.add(url),
        lookahead: 2,
      );
      final deck = [
        movieCandidate(1, posterPath: '/1.jpg'),
        movieCandidate(2, posterPath: '/2.jpg'),
        movieCandidate(3, posterPath: '/3.jpg'),
        movieCandidate(4, posterPath: '/4.jpg'),
        movieCandidate(5, posterPath: '/5.jpg'),
      ];
      prefetcher.prefetch(deck);
      expect(requested, [
        'https://image.tmdb.org/t/p/w780/1.jpg',
        'https://image.tmdb.org/t/p/w780/2.jpg',
        'https://image.tmdb.org/t/p/w780/3.jpg',
      ]);
    });

    test('should respect a lookahead of zero', () {
      final requested = <String>[];
      final prefetcher = SwipeImagePrefetcher(
        load: (url) async => requested.add(url),
        lookahead: 0,
      );
      final deck = [
        movieCandidate(1, posterPath: '/1.jpg'),
        movieCandidate(2, posterPath: '/2.jpg'),
      ];
      prefetcher.prefetch(deck);
      expect(requested, ['https://image.tmdb.org/t/p/w780/1.jpg']);
    });

    test('should not request a URL twice across calls', () {
      final requested = <String>[];
      final prefetcher = SwipeImagePrefetcher(
        load: (url) async => requested.add(url),
        lookahead: 1,
      );
      final deck = [
        movieCandidate(1, posterPath: '/1.jpg'),
        movieCandidate(2, posterPath: '/2.jpg'),
      ];
      prefetcher.prefetch(deck);
      prefetcher.prefetch(deck);
      expect(requested, [
        'https://image.tmdb.org/t/p/w780/1.jpg',
        'https://image.tmdb.org/t/p/w780/2.jpg',
      ]);
    });

    test('should request only the newly entering candidate after a swipe', () {
      final requested = <String>[];
      final prefetcher = SwipeImagePrefetcher(
        load: (url) async => requested.add(url),
        lookahead: 1,
      );
      var deck = [
        movieCandidate(1, posterPath: '/1.jpg'),
        movieCandidate(2, posterPath: '/2.jpg'),
        movieCandidate(3, posterPath: '/3.jpg'),
        movieCandidate(4, posterPath: '/4.jpg'),
      ];
      prefetcher.prefetch(deck);
      expect(requested, hasLength(2));

      // The first candidate is swiped away; the deck shifts forward.
      deck = deck.sublist(1);
      prefetcher.prefetch(deck);
      expect(requested, [
        'https://image.tmdb.org/t/p/w780/1.jpg',
        'https://image.tmdb.org/t/p/w780/2.jpg',
        'https://image.tmdb.org/t/p/w780/3.jpg',
      ]);
    });

    test(
      'should swallow a failing load and retry it on the next call',
      () async {
        final requested = <String>[];
        var fail = true;
        final prefetcher = SwipeImagePrefetcher(
          load: (url) async {
            requested.add(url);
            if (fail) throw Exception('network down');
          },
          lookahead: 1,
        );
        final deck = [
          movieCandidate(1, posterPath: '/1.jpg'),
          movieCandidate(2, posterPath: '/2.jpg'),
        ];

        // Nothing throws, and the failed URLs are retried later.
        expect(() => prefetcher.prefetch(deck), returnsNormally);
        await Future<void>.delayed(Duration.zero);

        fail = false;
        prefetcher.prefetch(deck);
        await Future<void>.delayed(Duration.zero);

        expect(requested, [
          'https://image.tmdb.org/t/p/w780/1.jpg',
          'https://image.tmdb.org/t/p/w780/2.jpg',
          'https://image.tmdb.org/t/p/w780/1.jpg',
          'https://image.tmdb.org/t/p/w780/2.jpg',
        ]);
      },
    );

    test('should swallow a load that throws synchronously', () async {
      final requested = <String>[];
      final prefetcher = SwipeImagePrefetcher(
        load: (url) {
          requested.add(url);
          throw StateError('boom');
        },
        lookahead: 1,
      );
      final deck = [movieCandidate(1, posterPath: '/1.jpg')];

      expect(() => prefetcher.prefetch(deck), returnsNormally);
      await Future<void>.delayed(Duration.zero);

      // Retried on the next call after the failure.
      prefetcher.prefetch(deck);
      await Future<void>.delayed(Duration.zero);
      expect(requested, hasLength(2));
    });

    test('should keep the requested set bounded to the last 50 URLs', () {
      final requested = <String>[];
      final prefetcher = SwipeImagePrefetcher(
        load: (url) async => requested.add(url),
      );
      // 15 batches of 4 distinct URLs = 60 requests, evicting past 50.
      late List<SwipeCardCandidate> firstBatch;
      for (var batch = 0; batch < 15; batch++) {
        final deck = [
          for (var i = 0; i < 4; i++)
            movieCandidate(batch * 10 + i, posterPath: '/$batch-$i.jpg'),
        ];
        if (batch == 0) firstBatch = deck;
        requested.clear();
        prefetcher.prefetch(deck);
      }
      // The first batch was evicted: it is requested again.
      requested.clear();
      prefetcher.prefetch(firstBatch);
      expect(requested, hasLength(4));
    });
  });
}

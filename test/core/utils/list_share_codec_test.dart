import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/utils/list_share_codec.dart';

void main() {
  group('ListShareCodec', () {
    test('encodeV2 and decodeV2 roundtrip with movies and tv shows', () {
      final original = [
        const SharedMediaEntry(100, MediaType.movie),
        const SharedMediaEntry(105, MediaType.movie),
        const SharedMediaEntry(200, MediaType.movie),
        const SharedMediaEntry(
          100,
          MediaType.tv,
        ), // Same numeric ID, different type
        const SharedMediaEntry(350, MediaType.tv),
      ];

      final encoded = ListShareCodec.encodeV2(original);
      expect(encoded, isNotEmpty);
      expect(encoded.contains('='), isFalse); // padding stripped

      final decoded = ListShareCodec.decodeV2(encoded);
      expect(decoded.length, 5);
      expect(decoded, contains(const SharedMediaEntry(100, MediaType.movie)));
      expect(decoded, contains(const SharedMediaEntry(105, MediaType.movie)));
      expect(decoded, contains(const SharedMediaEntry(200, MediaType.movie)));
      expect(decoded, contains(const SharedMediaEntry(100, MediaType.tv)));
      expect(decoded, contains(const SharedMediaEntry(350, MediaType.tv)));
    });

    test('encodeV2 handles empty entries', () {
      final encoded = ListShareCodec.encodeV2([]);
      final decoded = ListShareCodec.decodeV2(encoded);
      expect(decoded, isEmpty);
    });

    test('decodeV2 handles malformed data gracefully without throwing', () {
      expect(ListShareCodec.decodeV2(''), isEmpty);
      expect(ListShareCodec.decodeV2('not-valid-base64!@#%^&*'), isEmpty);
      expect(ListShareCodec.decodeV2('dG9vLXNob3J0'), isEmpty);
    });

    test('decodeV1 parses comma-separated id:type correctly', () {
      const v1String = '101:movie,202:tv,invalid,303:movie';
      final entries = ListShareCodec.decodeV1(v1String);

      expect(entries.length, 3);
      expect(entries[0], const SharedMediaEntry(101, MediaType.movie));
      expect(entries[1], const SharedMediaEntry(202, MediaType.tv));
      expect(entries[2], const SharedMediaEntry(303, MediaType.movie));
    });

    test('decodeUri handles both v1 and v2 URLs and custom schemes', () {
      // v1
      final uriV1 = Uri.parse(
        'https://mediavore.app/share?name=TestList&items=10:movie,20:tv',
      );
      final payloadV1 = ListShareCodec.decodeUri(uriV1);
      expect(payloadV1, isNotNull);
      expect(payloadV1!.name, 'TestList');
      expect(payloadV1.entries.length, 2);
      expect(payloadV1.version, 1);

      // v2
      final entries = [
        const SharedMediaEntry(55, MediaType.movie),
        const SharedMediaEntry(77, MediaType.tv),
      ];
      final urlV2 = ListShareCodec.createShareUrl(
        listName: 'Summer Watchlist',
        entries: entries,
        customScheme: true,
        version: 2,
      );
      expect(urlV2, startsWith('mediavore://share?v=2'));

      final uriV2 = Uri.parse(urlV2);
      final payloadV2 = ListShareCodec.decodeUri(uriV2);
      expect(payloadV2, isNotNull);
      expect(payloadV2!.name, 'Summer Watchlist');
      expect(payloadV2.version, 2);
      expect(
        payloadV2.entries,
        contains(const SharedMediaEntry(55, MediaType.movie)),
      );
      expect(
        payloadV2.entries,
        contains(const SharedMediaEntry(77, MediaType.tv)),
      );
    });

    test('should still decode a v2 link built by an older app version', () {
      // Frozen output of the v2 encoder shipped before v3 links existed.
      const oldUrl =
          'https://mediavore.app/share?v=2&name=Old%20list&d=eJxjus3y6jwj43cuABKVA54';

      final payload = ListShareCodec.decodeUri(Uri.parse(oldUrl));

      expect(payload, isNotNull);
      expect(payload!.name, 'Old list');
      expect(payload.version, 2);
      expect(payload.entries.toSet(), {
        const SharedMediaEntry(603, MediaType.movie),
        const SharedMediaEntry(1399, MediaType.tv),
        const SharedMediaEntry(27205, MediaType.movie),
      });
    });

    test('decodeUri decodes a v3 URL in order with the real version', () {
      const entries = [
        SharedMediaEntry(500, MediaType.movie),
        SharedMediaEntry(300, MediaType.tv),
        SharedMediaEntry(900, MediaType.movie),
      ];
      final url = ListShareCodec.createShareUrl(
        listName: 'Ordered',
        entries: entries,
      );
      expect(url, startsWith('https://mediavore.app/share?v=3'));

      final payload = ListShareCodec.decodeUri(Uri.parse(url));
      expect(payload, isNotNull);
      expect(payload!.name, 'Ordered');
      expect(payload.version, 3);
      expect(payload.entries, entries);
    });

    test('v2 encoding size is much more compact than v1 for large lists', () {
      final entries = List.generate(
        100,
        (i) => SharedMediaEntry(
          1000 + i * 5,
          i % 2 == 0 ? MediaType.movie : MediaType.tv,
        ),
      );

      final v1Url = ListShareCodec.createShareUrl(
        listName: 'Huge',
        entries: entries,
        version: 1,
      );
      final v2Url = ListShareCodec.createShareUrl(
        listName: 'Huge',
        entries: entries,
        version: 2,
      );

      // v1 is typically > 1500 chars, v2 is ~150-250 chars
      expect(v2Url.length, lessThan(v1Url.length ~/ 4));
    });

    test(
      'createTogetherUrls chunks lists exceeding chunkSize (order-agnostic)',
      () {
        final entries = List.generate(
          350,
          (i) => SharedMediaEntry(i + 1, MediaType.movie),
        );

        final urls = ListShareCodec.createTogetherUrls(
          name: 'My Watchlist',
          entries: entries,
        );

        // 350 / 150 -> 3 chunks
        expect(urls.length, 3);
        expect(urls[0], contains('v=2'));
        expect(urls[0], contains('part=1/3'));
        expect(urls[1], contains('part=2/3'));
        expect(urls[2], contains('part=3/3'));

        // Parse each chunk and aggregate entries
        final allDecoded = <SharedMediaEntry>[];
        for (final url in urls) {
          final payload = ListShareCodec.parse(url);
          expect(payload, isNotNull);
          expect(payload!.name, 'My Watchlist');
          expect(payload.totalParts, 3);
          allDecoded.addAll(payload.entries);
        }

        expect(allDecoded.length, 350);
        expect(allDecoded.map((e) => e.id), List.generate(350, (i) => i + 1));
      },
    );

    test('parse handles invalid or null safely', () {
      expect(ListShareCodec.parse(''), isNull);
      expect(ListShareCodec.parse('not a valid url'), isNull);
    });

    group('manual media', () {
      List<SharedMediaEntry> tmdbEntries(int count) => [
        for (var i = 1; i <= count; i++) SharedMediaEntry(i, MediaType.movie),
      ];

      test('150 TMDB + 10 manual entries share a single undivided URL carrying '
          'only the 150 TMDB entries', () {
        final entries = [
          ...tmdbEntries(150),
          for (var i = 1; i <= 10; i++) SharedMediaEntry(-i, MediaType.tv),
        ];

        final urls = ListShareCodec.createTogetherUrls(
          name: 'Mixed',
          entries: entries,
        );

        // Manual entries are filtered before chunking: one URL, no part.
        expect(urls, hasLength(1));
        expect(urls.single, isNot(contains('part=')));
        final payload = ListShareCodec.parse(urls.single);
        expect(payload, isNotNull);
        expect(payload!.name, 'Mixed');
        expect(payload.entries.length, 150);
        expect(
          payload.entries.map((e) => e.id),
          List.generate(150, (i) => i + 1),
        );
        expect(payload.entries.any((e) => e.id < 0), isFalse);
      });

      test('151 TMDB + manual entries chunk into two non-empty parts whose '
          'union is the TMDB set', () {
        final entries = [
          ...tmdbEntries(151),
          const SharedMediaEntry(-1, MediaType.movie),
        ];

        final urls = ListShareCodec.createTogetherUrls(entries: entries);

        expect(urls, hasLength(2));
        expect(urls[0], contains('part=1/2'));
        expect(urls[1], contains('part=2/2'));

        final union = <SharedMediaEntry>[];
        for (final url in urls) {
          final payload = ListShareCodec.parse(url);
          expect(payload, isNotNull);
          // Chunking happens on the filtered list: no empty part.
          expect(payload!.entries, isNotEmpty);
          union.addAll(payload.entries);
        }
        expect(union.length, 151);
        expect(
          union.map((e) => e.id),
          unorderedEquals(List.generate(151, (i) => i + 1)),
        );
        expect(union.any((e) => e.id < 0), isFalse);
      });

      test('only manual entries produce the single base URL', () {
        final urls = ListShareCodec.createTogetherUrls(
          name: 'Local only',
          entries: const [
            SharedMediaEntry(-1, MediaType.movie),
            SharedMediaEntry(-2, MediaType.tv),
          ],
        );

        expect(urls, hasLength(1));
        expect(urls.single, 'mediavore://together?v=2&name=Local%20only');
        expect(urls.single, isNot(contains('d=')));
      });

      test('countUnshareable counts the entries isShareable rejects', () {
        const entries = [
          SharedMediaEntry(1, MediaType.movie),
          SharedMediaEntry(-5, MediaType.movie),
          SharedMediaEntry(201, MediaType.tv),
          SharedMediaEntry(0, MediaType.tv),
        ];
        expect(ListShareCodec.isShareable(entries[0]), isTrue);
        expect(ListShareCodec.isShareable(entries[1]), isFalse);
        expect(ListShareCodec.isShareable(entries[3]), isFalse);
        expect(ListShareCodec.countUnshareable(entries), 2);
        expect(ListShareCodec.countUnshareable(entries.take(1)), 0);
        expect(ListShareCodec.countUnshareable(const []), 0);
      });
    });

    group('book work ids', () {
      test('encodeV2/decodeV2Payload round trip with book work ids', () {
        const entries = [
          SharedMediaEntry(100, MediaType.movie),
          SharedMediaEntry(200, MediaType.tv),
        ];
        // The section is delta-encoded, so ids come back sorted
        // numerically, whatever the input order.
        const bookWorkIds = ['OL45804W', 'OL893415W'];

        final encoded = ListShareCodec.encodeV2(
          entries,
          bookWorkIds: bookWorkIds,
        );
        final payload = ListShareCodec.decodeV2Payload(encoded);

        expect(payload.entries, entries);
        expect(payload.bookWorkIds, bookWorkIds);
      });

      test('encodeV2 sorts, dedupes and filters book work ids', () {
        final encoded = ListShareCodec.encodeV2(
          const [],
          bookWorkIds: [
            'OL45804W',
            'OL893415W',
            'OL45804W',
            'OL42W',
            'not-a-work-id',
            '',
          ],
        );
        final payload = ListShareCodec.decodeV2Payload(encoded);

        expect(payload.entries, isEmpty);
        expect(payload.bookWorkIds, ['OL42W', 'OL45804W', 'OL893415W']);
      });

      test(
        'backward compatible: old v2 reader ignores the trailing book section',
        () {
          const entries = [
            SharedMediaEntry(55, MediaType.movie),
            SharedMediaEntry(77, MediaType.tv),
          ];
          final withBooks = ListShareCodec.encodeV2(
            entries,
            bookWorkIds: const ['OL893415W', 'OL45804W'],
          );
          final withoutBooks = ListShareCodec.encodeV2(entries);

          // decodeV2 (the pre-books reader) sees exactly the same movies/tv
          // whether or not the payload carries a book section.
          expect(ListShareCodec.decodeV2(withBooks), entries);
          expect(
            ListShareCodec.decodeV2(withBooks),
            ListShareCodec.decodeV2(withoutBooks),
          );

          // A legacy payload (no book section) decodes to no book ids.
          final legacy = ListShareCodec.decodeV2Payload(withoutBooks);
          expect(legacy.entries, entries);
          expect(legacy.bookWorkIds, isEmpty);
        },
      );

      test('decodeUri fills bookWorkIds from a together URL', () {
        final url = ListShareCodec.createTogetherUrls(
          name: 'Léa',
          entries: const [SharedMediaEntry(1, MediaType.movie)],
          bookWorkIds: const ['OL893415W'],
        ).single;

        final payload = ListShareCodec.decodeUri(Uri.parse(url));
        expect(payload, isNotNull);
        expect(payload!.name, 'Léa');
        expect(payload.entries, const [SharedMediaEntry(1, MediaType.movie)]);
        expect(payload.bookWorkIds, ['OL893415W']);
      });

      test('createTogetherUrls works with only book work ids', () {
        final url = ListShareCodec.createTogetherUrls(
          entries: const [],
          bookWorkIds: const ['OL45804W', 'OL893415W'],
        ).single;

        final payload = ListShareCodec.parse(url);
        expect(payload, isNotNull);
        expect(payload!.entries, isEmpty);
        expect(payload.bookWorkIds, ['OL45804W', 'OL893415W']);
      });

      test('createTogetherUrls chunks book work ids together with entries', () {
        final entries = List.generate(
          200,
          (i) => SharedMediaEntry(
            i + 1,
            i.isEven ? MediaType.movie : MediaType.tv,
          ),
        );
        final bookWorkIds = List.generate(200, (i) => 'OL${1000 + i}W');

        final urls = ListShareCodec.createTogetherUrls(
          entries: entries,
          bookWorkIds: bookWorkIds,
        );

        // 200 / 150 -> 2 chunks, each carrying the same slice of both.
        expect(urls.length, 2);
        expect(urls[0], contains('part=1/2'));
        expect(urls[1], contains('part=2/2'));

        final allBooks = <String>[];
        for (final url in urls) {
          final payload = ListShareCodec.parse(url);
          expect(payload, isNotNull);
          allBooks.addAll(payload!.bookWorkIds);
        }
        expect(allBooks, bookWorkIds);
      });
    });

    group('version 3', () {
      /// A list with movies and series interleaved, ids going up and down,
      /// a duplicate (first kept), a manual id (dropped) and large ids.
      const original = [
        SharedMediaEntry(500, MediaType.movie),
        SharedMediaEntry(300, MediaType.tv),
        SharedMediaEntry(900, MediaType.movie),
        SharedMediaEntry(90, MediaType.tv), // id goes down
        SharedMediaEntry(300, MediaType.tv), // duplicate of entry 2: first kept
        SharedMediaEntry(300, MediaType.movie), // same id, other type: kept
        SharedMediaEntry(2110000, MediaType.movie), // large id > 2^21
        SharedMediaEntry(-5, MediaType.movie), // manual media: dropped
        SharedMediaEntry(2110000, MediaType.tv), // large id, other type: kept
      ];

      const expected = [
        SharedMediaEntry(500, MediaType.movie),
        SharedMediaEntry(300, MediaType.tv),
        SharedMediaEntry(900, MediaType.movie),
        SharedMediaEntry(90, MediaType.tv),
        SharedMediaEntry(300, MediaType.movie),
        SharedMediaEntry(2110000, MediaType.movie),
        SharedMediaEntry(2110000, MediaType.tv),
      ];

      test('encodeV3 and decodeV3 round trip keeps the exact order', () {
        final encoded = ListShareCodec.encodeV3(original);
        expect(encoded, isNotEmpty);
        expect(encoded.contains('='), isFalse); // padding stripped

        final decoded = ListShareCodec.decodeV3(encoded);
        // Not only the same set: the manual order survives.
        expect(decoded, expected);
      });

      test('encodeV3 drops duplicates keeping the first occurrence', () {
        // The duplicate (300:tv) only appears once, at its first position,
        // and manual media never appears.
        final decoded = ListShareCodec.decodeV3(
          ListShareCodec.encodeV3(original),
        );
        expect(
          decoded.where((e) => e.id == 300 && e.type == MediaType.tv).length,
          1,
        );
        expect(decoded.any((e) => e.id < 0), isFalse);
      });

      test('decodeV3 handles empty or corrupted data gracefully', () {
        expect(ListShareCodec.decodeV3(''), isEmpty);
        expect(ListShareCodec.decodeV3('  '), isEmpty);
        expect(ListShareCodec.decodeV3('not-valid-base64!@#%^&*'), isEmpty);
        expect(ListShareCodec.decodeV3('dG9vLXNob3J0'), isEmpty);
      });

      test('currentVersion is 3 and createShareUrl writes v3 by default, '
          'keeping v2 and v1 when asked', () {
        expect(ListShareCodec.currentVersion, 3);
        const entries = [SharedMediaEntry(7, MediaType.movie)];
        final urlV3 = ListShareCodec.createShareUrl(
          listName: 'L',
          entries: entries,
        );
        expect(urlV3, contains('v=3'));
        expect(urlV3, isNot(contains('v=2')));
        expect(
          ListShareCodec.createShareUrl(
            listName: 'L',
            entries: entries,
            version: 2,
          ),
          contains('v=2'),
        );
        expect(
          ListShareCodec.createShareUrl(
            listName: 'L',
            entries: entries,
            version: 1,
          ),
          contains('items='),
        );
      });

      test('multi-part v3 URLs concatenate the parts in part order', () {
        const chunkSize = 10;
        final entries = [
          for (var i = 0; i < 25; i++)
            SharedMediaEntry(
              10 + (i * 7) % 37,
              i.isEven ? MediaType.movie : MediaType.tv,
            ),
        ];
        final total = (entries.length / chunkSize).ceil();
        final urls = <String>[];
        for (var i = 0; i < entries.length; i += chunkSize) {
          final chunk = entries.sublist(
            i,
            math.min(i + chunkSize, entries.length),
          );
          final data = ListShareCodec.encodeV3(chunk);
          urls.add(
            'mediavore://share?v=3&name=L'
            '&part=${i ~/ chunkSize + 1}/$total&d=$data',
          );
        }

        final parts = [for (final url in urls) ListShareCodec.parse(url)!];
        expect([for (final p in parts) p.part], [1, 2, 3]);
        expect([for (final p in parts) p.totalParts], [3, 3, 3]);
        final all = <SharedMediaEntry>[for (final p in parts) ...p.entries];
        expect(all, entries);
      });
    });

    group('version 2 hard-coded link', () {
      // Generated with the codec's `encodeV2` before version 3 existed, for
      // the entries below: it must keep decoding to the exact same entries.
      const v2Link =
          'https://mediavore.app/share?v=2&name=Hardcoded'
          '&d=eJxjTmGNZ075xXjr2mR9ABf5BKA';

      const entries = [
        SharedMediaEntry(100, MediaType.movie),
        SharedMediaEntry(105, MediaType.movie),
        SharedMediaEntry(200, MediaType.movie),
        SharedMediaEntry(100, MediaType.tv),
        SharedMediaEntry(350, MediaType.tv),
        SharedMediaEntry(-5, MediaType.movie), // manual media, dropped by v2
        SharedMediaEntry(100, MediaType.movie), // duplicate, dropped by v2
        SharedMediaEntry(98888888, MediaType.tv), // large id > 2^21
      ];

      test('still decodes to the same entries', () {
        final payload = ListShareCodec.decodeUri(Uri.parse(v2Link));
        expect(payload, isNotNull);
        expect(payload!.name, 'Hardcoded');
        expect(payload.version, 2);
        expect(payload.entries, const [
          SharedMediaEntry(100, MediaType.movie),
          SharedMediaEntry(105, MediaType.movie),
          SharedMediaEntry(200, MediaType.movie),
          SharedMediaEntry(100, MediaType.tv),
          SharedMediaEntry(350, MediaType.tv),
          SharedMediaEntry(98888888, MediaType.tv),
        ]);
      });

      test('createShareUrl reproduces it when encoding the same entries', () {
        final url = ListShareCodec.createShareUrl(
          listName: 'Hardcoded',
          entries: entries,
          version: 2,
        );
        expect(url, v2Link);
      });
    });

    group('size sanity', () {
      List<SharedMediaEntry> buildEntries(int count) {
        final random = math.Random(42);
        final ids = {
          for (var i = 0; i < count; i++) 1 + random.nextInt(1200000),
        };
        final entries = [
          for (final id in ids)
            SharedMediaEntry(
              id,
              random.nextInt(100) < 60 ? MediaType.movie : MediaType.tv,
            ),
        ]..shuffle(random);
        return entries;
      }

      for (final (label, count) in [('50', 50), ('500', 500)]) {
        test('v3 is at most 2.5x the v2 length for $label entries', () {
          final entries = buildEntries(count);
          final v2Len = ListShareCodec.encodeV2(entries).length;
          final v3Len = ListShareCodec.encodeV3(entries).length;
          debugPrint(
            '[list_share_codec] $label entries: '
            'encodeV2=$v2Len, encodeV3=$v3Len '
            '(v3/v2=${(v3Len / v2Len).toStringAsFixed(2)})',
          );
          expect(v3Len, lessThanOrEqualTo((2.5 * v2Len).round()));
        });
      }
    });
  });
}

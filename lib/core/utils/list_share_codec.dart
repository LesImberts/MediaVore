import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:mediavore/core/domain/entities/media_item.dart';

/// Represents a media entry in a shared list.
class SharedMediaEntry {
  final int id;
  final MediaType type;

  const SharedMediaEntry(this.id, this.type);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SharedMediaEntry &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          type == other.type;

  @override
  int get hashCode => Object.hash(id, type);

  @override
  String toString() => '$id:${type.name}';
}

/// Decoded content of a shared list link or QR code.
class ListSharePayload {
  final String name;
  final List<SharedMediaEntry> entries;

  /// Open Library work ids (e.g. `OL893415W`) shared by a book session:
  /// each participant's « À lire » books. Empty for movie/series lists.
  final List<String> bookWorkIds;
  final int version;
  final int part;
  final int totalParts;

  const ListSharePayload({
    required this.name,
    required this.entries,
    this.bookWorkIds = const [],
    this.version = 2,
    this.part = 1,
    this.totalParts = 1,
  });
}

/// Decoded v2 payload: the media entries and the book work ids it carries.
///
/// [decodeV2] returns only the entries; this type carries the optional books
/// section appended by newer encoders.
class V2Payload {
  final List<SharedMediaEntry> entries;
  final List<String> bookWorkIds;

  const V2Payload({required this.entries, required this.bookWorkIds});
}

/// Codec for encoding and decoding shared list URLs and QR payloads.
///
/// Supports:
/// - Version 1: plain query parameters (`items=id:type,id:type`).
/// - Version 2: compact binary with delta + varint encoding, media grouped by
///   type and sorted by id (the manual order of a list is lost), deflate
///   compression, and base64url (`v=2&name=...&d=<base64url>`).
/// - Version 3: compact binary with delta + varint encoding that keeps the
///   manual order of a list: entries are delta-encoded against the previous
///   entry whatever its type, with the type folded into one bit, deflate
///   compression, and base64url (`v=3&name=...&d=<base64url>`).
///
/// The v2 binary has one section per kind of entry, read in order: movies,
/// TV shows, then books (Open Library work ids, stored as their delta-encoded
/// numeric part). The book section is optional for backward compatibility:
/// readers that do not know it simply stop after the TV section. Together
/// session links use v2; list share links use v3.
class ListShareCodec {
  static const int currentVersion = 3;

  /// Whether [e] can be shared in a list or Together payload: manual media
  /// (`id <= 0`) are local-only per-device entries and are never shared, see
  /// #567 for content-key matching of manual media.
  static bool isShareable(SharedMediaEntry e) => e.id > 0;

  /// Number of entries among [entries] that cannot be shared ([isShareable]
  /// is false, i.e. manual media with `id <= 0`).
  static int countUnshareable(Iterable<SharedMediaEntry> entries) =>
      entries.where((e) => !isShareable(e)).length;

  /// Encodes [entries] and [bookWorkIds] into a compact v2 base64url string.
  ///
  /// Manual media ([isShareable] is false) are excluded because they are
  /// local-only. The entries are grouped by type and sorted by id: the manual
  /// order of a list is lost. Book work ids are de-duplicated, sorted and
  /// stored as their numeric part (`OL893415W` → `893415`).
  static String encodeV2(
    List<SharedMediaEntry> entries, {
    List<String> bookWorkIds = const [],
  }) {
    final movieIds =
        entries
            .where((e) => isShareable(e) && e.type == MediaType.movie)
            .map((e) => e.id)
            .toSet()
            .toList()
          ..sort();

    final tvIds =
        entries
            .where((e) => isShareable(e) && e.type == MediaType.tv)
            .map((e) => e.id)
            .toSet()
            .toList()
          ..sort();

    final bookNumbers =
        bookWorkIds.map(_workIdToInt).whereType<int>().toSet().toList()..sort();

    final bytes = <int>[];
    _writeVarint(bytes, movieIds.length);
    var prevMovie = 0;
    for (final id in movieIds) {
      final delta = id - prevMovie;
      _writeVarint(bytes, delta);
      prevMovie = id;
    }

    _writeVarint(bytes, tvIds.length);
    var prevTv = 0;
    for (final id in tvIds) {
      final delta = id - prevTv;
      _writeVarint(bytes, delta);
      prevTv = id;
    }

    // The book section is written only when there are books, so a payload
    // without books stays byte-identical to the pre-books v2 encoding.
    if (bookNumbers.isNotEmpty) {
      _writeVarint(bytes, bookNumbers.length);
      var prevBook = 0;
      for (final id in bookNumbers) {
        final delta = id - prevBook;
        _writeVarint(bytes, delta);
        prevBook = id;
      }
    }

    final compressed = zlib.encode(bytes);
    return base64UrlEncode(compressed).replaceAll('=', '');
  }

  /// Decodes a v2 base64url string into media entries (movies and TV shows).
  ///
  /// Book work ids carried by the payload are dropped: use
  /// [decodeV2Payload] to read them too.
  static List<SharedMediaEntry> decodeV2(String encoded) =>
      decodeV2Payload(encoded).entries;

  /// Decodes a v2 base64url string into its entries and book work ids.
  ///
  /// The book section is read only when bytes remain after the TV section, so
  /// payloads written by older encoders (that never wrote one) still decode.
  static V2Payload decodeV2Payload(String encoded) {
    if (encoded.trim().isEmpty) {
      return const V2Payload(entries: [], bookWorkIds: []);
    }
    try {
      final normalized = base64.normalize(encoded.trim());
      final compressed = base64Url.decode(normalized);
      final raw = Uint8List.fromList(zlib.decode(compressed));
      final offset = [0];

      final movieCount = _readVarint(raw, offset);
      final entries = <SharedMediaEntry>[];
      var prevMovie = 0;
      for (var i = 0; i < movieCount; i++) {
        final delta = _readVarint(raw, offset);
        final id = prevMovie + delta;
        entries.add(SharedMediaEntry(id, MediaType.movie));
        prevMovie = id;
      }

      final tvCount = _readVarint(raw, offset);
      var prevTv = 0;
      for (var i = 0; i < tvCount; i++) {
        final delta = _readVarint(raw, offset);
        final id = prevTv + delta;
        entries.add(SharedMediaEntry(id, MediaType.tv));
        prevTv = id;
      }

      final bookWorkIds = <String>[];
      if (offset[0] < raw.length) {
        final bookCount = _readVarint(raw, offset);
        var prevBook = 0;
        for (var i = 0; i < bookCount; i++) {
          final delta = _readVarint(raw, offset);
          prevBook += delta;
          bookWorkIds.add('OL${prevBook}W');
        }
      }

      return V2Payload(entries: entries, bookWorkIds: bookWorkIds);
    } catch (_) {
      return const V2Payload(entries: [], bookWorkIds: []);
    }
  }

  /// `OL893415W` → `893415`; `null` for anything that is not a work id.
  static int? _workIdToInt(String workId) {
    final match = RegExp(r'^OL(\d+)W$').firstMatch(workId);
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  /// Encodes [entries] into a compact v3 base64url string, keeping their order.
  ///
  /// Manual media ([isShareable] is false) are excluded because they are
  /// local-only. Later duplicates of an already-present entry are dropped
  /// (first occurrence kept). Each entry is written as
  /// `varint((zigzag(id - previousId) << 1) | typeBit)` where `typeBit` is `0`
  /// for a movie, `1` for a tv show, and `previousId` is the id of the
  /// previous entry in the list (starting at 0), whatever its type.
  static String encodeV3(List<SharedMediaEntry> entries) {
    final ordered = <SharedMediaEntry>[];
    final seen = <SharedMediaEntry>{};
    for (final entry in entries) {
      if (!isShareable(entry)) continue;
      if (!seen.add(entry)) continue;
      ordered.add(entry);
    }

    final bytes = <int>[];
    _writeVarint(bytes, ordered.length);
    var previousId = 0;
    for (final entry in ordered) {
      final zigzag = _zigzagEncode(entry.id - previousId);
      final typeBit = entry.type == MediaType.tv ? 1 : 0;
      _writeVarint(bytes, (zigzag << 1) | typeBit);
      previousId = entry.id;
    }

    final compressed = zlib.encode(bytes);
    return base64UrlEncode(compressed).replaceAll('=', '');
  }

  /// Decodes a v3 base64url string into a list of [SharedMediaEntry], in order.
  static List<SharedMediaEntry> decodeV3(String encoded) {
    if (encoded.trim().isEmpty) return const [];
    try {
      final normalized = base64.normalize(encoded.trim());
      final compressed = base64Url.decode(normalized);
      final raw = Uint8List.fromList(zlib.decode(compressed));
      final offset = [0];

      final count = _readVarint(raw, offset);
      final entries = <SharedMediaEntry>[];
      var previousId = 0;
      for (var i = 0; i < count; i++) {
        final value = _readVarint(raw, offset);
        final typeBit = value & 1;
        final id = previousId + _zigzagDecode(value >> 1);
        entries.add(
          SharedMediaEntry(id, typeBit == 1 ? MediaType.tv : MediaType.movie),
        );
        previousId = id;
      }

      return entries;
    } catch (_) {
      return const [];
    }
  }

  /// Zigzag encoding: `0 -> 0`, `-1 -> 1`, `1 -> 2`, `-2 -> 3`, `2 -> 4`, ...
  static int _zigzagEncode(int value) =>
      value >= 0 ? value * 2 : -value * 2 - 1;

  /// Inverse of [_zigzagEncode].
  static int _zigzagDecode(int zigzag) => (zigzag >> 1) ^ -(zigzag & 1);

  /// Decodes entries from a string in v1 format: `"123:movie,456:tv"`.
  static List<SharedMediaEntry> decodeV1(String itemsStr) {
    if (itemsStr.trim().isEmpty) return const [];
    final tokens = itemsStr.split(',');
    final entries = <SharedMediaEntry>[];
    for (final token in tokens) {
      final parts = token.trim().split(':');
      if (parts.length != 2) continue;
      final id = int.tryParse(parts[0]);
      if (id == null) continue;
      final type = parts[1].toLowerCase() == 'tv'
          ? MediaType.tv
          : MediaType.movie;
      entries.add(SharedMediaEntry(id, type));
    }
    return entries;
  }

  /// Converts a list of raw entry strings (`"id:type"`) to [SharedMediaEntry].
  static List<SharedMediaEntry> parseEntries(List<String> rawEntries) {
    final entries = <SharedMediaEntry>[];
    for (final raw in rawEntries) {
      final parts = raw.split(':');
      if (parts.length != 2) continue;
      final id = int.tryParse(parts[0]);
      if (id == null) continue;
      final type = parts[1].toLowerCase() == 'tv'
          ? MediaType.tv
          : MediaType.movie;
      entries.add(SharedMediaEntry(id, type));
    }
    return entries;
  }

  /// Decodes a share [Uri]: v3 or v2 (`d=...`, chosen by `v`) or v1 (`items=...`).
  static ListSharePayload? decodeUri(Uri uri) {
    final name = uri.queryParameters['name'] ?? '';
    final versionStr = uri.queryParameters['v'];
    final v = int.tryParse(versionStr ?? '1') ?? 1;

    final partStr = uri.queryParameters['part'];
    var part = 1;
    var totalParts = 1;
    if (partStr != null && partStr.contains('/')) {
      final segments = partStr.split('/');
      part = int.tryParse(segments[0]) ?? 1;
      totalParts = int.tryParse(segments[1]) ?? 1;
    }

    final d = uri.queryParameters['d'] ?? uri.queryParameters['data'];
    if (d != null && d.isNotEmpty) {
      if (v == 3) {
        final entries = decodeV3(d);
        return ListSharePayload(
          name: name,
          entries: entries,
          version: 3,
          part: part,
          totalParts: totalParts,
        );
      }
      final decoded = decodeV2Payload(d);
      return ListSharePayload(
        name: name,
        entries: decoded.entries,
        bookWorkIds: decoded.bookWorkIds,
        part: part,
        totalParts: totalParts,
      );
    }

    final itemsStr = uri.queryParameters['items'];
    if (itemsStr != null && itemsStr.isNotEmpty) {
      final entries = decodeV1(itemsStr);
      return ListSharePayload(
        name: name,
        entries: entries,
        version: v,
        part: part,
        totalParts: totalParts,
      );
    }

    return null;
  }

  /// Parses a share link or QR payload string into a [ListSharePayload].
  static ListSharePayload? parse(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null) return null;
    return decodeUri(uri);
  }

  /// Generates one or more `mediavore://together` URLs for sharing in a Together session.
  /// If [entries] (or [bookWorkIds]) exceeds [chunkSize], multiple chunked URLs with
  /// `&part=i/n` are produced. Entries and book work ids are chunked together, so
  /// each chunk carries the same slice of both.
  ///
  /// Manual media ([isShareable] is false) are filtered out first, so the
  /// chunking is computed on the entries that are actually encoded: the number
  /// of parts matches the shared content and no part is empty.
  ///
  /// [name] is empty by default: the sender's own label ("Me (Host)") means
  /// nothing on the phone that scans it, which names the participant itself.
  static List<String> createTogetherUrls({
    String name = '',
    required List<SharedMediaEntry> entries,
    List<String> bookWorkIds = const [],
    int chunkSize = 150,
  }) {
    final sharedEntries = entries.where(isShareable).toList();
    if (sharedEntries.isEmpty && bookWorkIds.isEmpty) {
      final base = 'mediavore://together?v=2&name=${Uri.encodeComponent(name)}';
      return [base];
    }

    final total = math.max(sharedEntries.length, bookWorkIds.length);
    final chunks = <int>[];
    for (var i = 0; i < total; i += chunkSize) {
      chunks.add(i);
    }
    if (chunks.isEmpty) chunks.add(0);

    final urls = <String>[];
    for (var i = 0; i < chunks.length; i++) {
      final start = chunks[i];
      final end = math.min(start + chunkSize, total);
      final data = encodeV2(
        sharedEntries.sublist(
          math.min(start, sharedEntries.length),
          math.min(end, sharedEntries.length),
        ),
        bookWorkIds: bookWorkIds.sublist(
          math.min(start, bookWorkIds.length),
          math.min(end, bookWorkIds.length),
        ),
      );
      final partParam = chunks.length > 1
          ? '&part=${i + 1}/${chunks.length}'
          : '';
      urls.add(
        'mediavore://together?v=2&name=${Uri.encodeComponent(name)}$partParam&d=$data',
      );
    }
    return urls;
  }

  /// Generates a share URL.
  static String createShareUrl({
    required String listName,
    required List<SharedMediaEntry> entries,
    bool customScheme = false,
    int version = currentVersion,
  }) {
    final base = customScheme
        ? 'mediavore://share'
        : 'https://mediavore.app/share';
    final encodedName = Uri.encodeComponent(listName);

    if (version == 3) {
      final encodedData = encodeV3(entries);
      return '$base?v=3&name=$encodedName&d=$encodedData';
    } else if (version == 2) {
      final encodedData = encodeV2(entries);
      return '$base?v=2&name=$encodedName&d=$encodedData';
    } else {
      final itemsStr = entries.map((e) => '${e.id}:${e.type.name}').join(',');
      return '$base?name=$encodedName&items=${Uri.encodeComponent(itemsStr)}';
    }
  }

  static void _writeVarint(List<int> bytes, int value) {
    var v = value;
    while (v >= 0x80) {
      bytes.add((v & 0x7F) | 0x80);
      v >>= 7;
    }
    bytes.add(v & 0x7F);
  }

  static int _readVarint(Uint8List bytes, List<int> offsetRef) {
    var result = 0;
    var shift = 0;
    while (true) {
      if (offsetRef[0] >= bytes.length) {
        throw const FormatException('Unexpected end of varint data');
      }
      final byte = bytes[offsetRef[0]++];
      result |= (byte & 0x7F) << shift;
      if ((byte & 0x80) == 0) break;
      shift += 7;
    }
    return result;
  }
}

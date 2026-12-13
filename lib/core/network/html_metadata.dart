import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:mediavore/core/utils/json_maps.dart';

/// Desktop-like `User-Agent` so sites serve their full Open Graph tags
/// instead of a mobile or bot-blocked page (a bare `Dart/x (dart:io)`
/// header turns many pages into 403s or tag-less shells).
const String desktopUserAgent =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
    'AppleWebKit/537.36 (KHTML, like Gecko) '
    'Chrome/124.0.0.0 Safari/537.36';

/// Read cap for scraped HTML pages: `og:*` tags live in `<head>`, far below
/// this limit, and unbounded bodies must never be buffered in full.
const int defaultMaxHtmlBytes = 1024 * 1024;

/// ASCII marker that ends the head of an HTML page; reading stops at it.
const String _headMarker = '</head>';

/// Completes [input] with `https://` when it has no scheme. Inputs carrying
/// whitespace are left unchanged: `Uri` would otherwise parse a made-up
/// host out of `https://not a url`, turning garbage into a "valid" link
/// that callers would only reject after a network call.
String withHttpsScheme(String input) {
  final parsed = Uri.tryParse(input);
  if (parsed != null && parsed.hasScheme) return input;
  if (input.contains(RegExp(r'\s'))) return input;
  return 'https://$input';
}

/// Extracts the metadata of the Open Graph, Twitter-card and generic `<meta>`
/// tags of [html], as a map of `property`/`name`/`itemprop` to decoded
/// `content`.
///
/// Attribute order (`property` vs `content` first) does not matter, tags may
/// use single or double quotes, and HTML entities (named like `&amp;` and
/// numeric like `&#39;` / `&#x27;`) are decoded. Keys are lowercased; the
/// first occurrence wins.
Map<String, String> parseMetaTags(String html) {
  final metas = <String, String>{};
  final metaTag = RegExp(r'<meta\b[^>]*>', caseSensitive: false);
  final keyAttr = RegExp(
    r'''(?:property|name|itemprop)\s*=\s*("([^"]*)"|'([^']*)'|([^\s"'>]+))''',
    caseSensitive: false,
  );
  final contentAttr = RegExp(
    r'''content\s*=\s*("([^"]*)"|'([^']*)'|([^\s"'>]+))''',
    caseSensitive: false,
  );
  for (final match in metaTag.allMatches(html)) {
    final tag = match.group(0)!;
    final keyMatch = keyAttr.firstMatch(tag);
    final contentMatch = contentAttr.firstMatch(tag);
    if (keyMatch == null || contentMatch == null) continue;
    final key = _attrGroup(keyMatch)?.toLowerCase() ?? '';
    final raw = _attrGroup(contentMatch) ?? '';
    if (key.isEmpty || raw.isEmpty) continue;
    metas.putIfAbsent(key, () => decodeHtmlEntities(raw));
  }
  return metas;
}

/// Extracts every `application/ld+json` JSON-LD document of [html] into a
/// flat list of JSON objects.
///
/// Top-level arrays and `@graph` nodes are flattened into their elements;
/// blocks that are not valid JSON or that are not objects are skipped.
List<Map<String, Object?>> extractJsonLd(String html) {
  final nodes = <Map<String, Object?>>[];
  final scriptTag = RegExp(
    r'<script[^>]*application/ld\+json[^>]*>(.*?)</script>',
    caseSensitive: false,
    dotAll: true,
  );
  for (final match in scriptTag.allMatches(html)) {
    final raw = match.group(1)?.trim() ?? '';
    if (raw.isEmpty) continue;
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      // Tolerate broken JSON-LD blocks instead of failing the whole page.
      continue;
    }
    final list = jsonObjectList(decoded);
    if (list.isNotEmpty) {
      nodes.addAll(list);
      continue;
    }
    final object = jsonObject(decoded);
    if (object == null) continue;
    final graph = jsonObjectList(object['@graph']);
    if (graph.isNotEmpty) {
      nodes.addAll(graph);
    } else {
      nodes.add(object);
    }
  }
  return nodes;
}

/// Streams [url] with a desktop [User-Agent] and decodes the HTML, stopping
/// as soon as the full `<head>` has been read (when [stopAtHeadEnd]) or the
/// response exceeds [maxBytes].
///
/// Does not catch `DioException`: callers map HTTP errors to their own
/// exception types.
Future<String> fetchHtmlPage(
  Dio dio,
  String url, {
  bool stopAtHeadEnd = true,
  int maxBytes = defaultMaxHtmlBytes,
}) async {
  final response = await dio.get<ResponseBody>(
    url,
    options: Options(
      responseType: ResponseType.stream,
      headers: const {'User-Agent': desktopUserAgent},
    ),
  );
  final body = response.data;
  if (body == null) return '';
  final bytes = <int>[];
  // A few trailing bytes from the previous chunk, so a `</head>` marker
  // split across two chunks is still found without re-decoding the whole
  // (bounded) body on every iteration.
  var tail = const <int>[];
  await for (final chunk in body.stream) {
    bytes.addAll(chunk);
    if (bytes.length >= maxBytes) break;
    if (stopAtHeadEnd) {
      final window = <int>[...tail, ...chunk];
      // Latin-1 maps bytes 1:1 to code units: the ASCII marker is
      // searchable before the stream ends.
      if (latin1
          .decode(window, allowInvalid: true)
          .toLowerCase()
          .contains(_headMarker)) {
        break;
      }
      tail = chunk.length > _headMarker.length
          ? chunk.sublist(chunk.length - _headMarker.length)
          : chunk;
    }
  }
  return decodeHtmlBytes(
    bytes,
    contentType: response.headers.value(Headers.contentTypeHeader),
  );
}

/// Decodes the bytes of an HTML page with its declared charset: the
/// `charset` of [contentType] (the HTTP header), else the `<meta charset>` /
/// `http-equiv` declaration of the page itself. Latin-1 and Windows-1252
/// pages (still served by some French sites) are decoded as Windows-1252, a
/// superset of Latin-1 in practice; anything else is read as UTF-8, with
/// malformed sequences replaced.
String decodeHtmlBytes(List<int> bytes, {String? contentType}) {
  final charset =
      _charsetOf(contentType) ??
      _charsetOf(
        latin1.decode(
          bytes.length > _charsetSniffBytes
              ? bytes.sublist(0, _charsetSniffBytes)
              : bytes,
          allowInvalid: true,
        ),
      );
  if (charset != null && _singleByteCharsets.contains(charset)) {
    return _decodeWindows1252(bytes);
  }
  return utf8.decode(bytes, allowMalformed: true);
}

/// How many leading bytes are searched for a `<meta>` charset declaration.
const int _charsetSniffBytes = 4096;

/// Charset labels decoded as Windows-1252 (WHATWG maps them all to it).
const Set<String> _singleByteCharsets = {
  'iso-8859-1',
  'iso8859-1',
  'latin1',
  'latin-1',
  'l1',
  'windows-1252',
  'cp1252',
  'us-ascii',
  'ascii',
};

/// The lowercased `charset=` value of [text] (a Content-Type header or the
/// head of a page), or `null`.
String? _charsetOf(String? text) {
  if (text == null) return null;
  final match = RegExp(
    r'''charset\s*=\s*["']?([A-Za-z0-9._:-]+)''',
    caseSensitive: false,
  ).firstMatch(text);
  return match?.group(1)?.toLowerCase();
}

/// Windows-1252 code points of bytes 0x80–0x9F (`null` = undefined byte,
/// kept as the Latin-1 control character); other bytes map 1:1.
const List<int?> _windows1252High = [
  0x20AC, null, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, //
  0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, null, 0x017D, null, //
  null, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, //
  0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, null, 0x017E, 0x0178, //
];

String _decodeWindows1252(List<int> bytes) {
  final codes = List<int>.filled(bytes.length, 0);
  for (var i = 0; i < bytes.length; i++) {
    final byte = bytes[i] & 0xFF;
    codes[i] = byte >= 0x80 && byte <= 0x9F
        ? (_windows1252High[byte - 0x80] ?? byte)
        : byte;
  }
  return String.fromCharCodes(codes);
}

/// Decodes the HTML entities of [input], both named (`&amp;`, `&nbsp;`) and
/// numeric (`&#39;`, `&#x27;`), up to a small depth for nested encodings such
/// as `&amp;lt;`.
String decodeHtmlEntities(String input) {
  final pattern = RegExp(r'&(#x[0-9a-fA-F]+|#[0-9]+|[a-zA-Z][a-zA-Z0-9]*);');
  var result = input;
  for (var i = 0; i < 4; i++) {
    final before = result;
    result = result.replaceAllMapped(pattern, (m) {
      final raw = m.group(1)!;
      if (raw.startsWith('#x') || raw.startsWith('#X')) {
        final code = int.tryParse(raw.substring(2), radix: 16);
        if (code != null && code >= 0 && code <= 0x10FFFF) {
          return String.fromCharCode(code);
        }
      } else if (raw.startsWith('#')) {
        final code = int.tryParse(raw.substring(1));
        if (code != null && code >= 0 && code <= 0x10FFFF) {
          return String.fromCharCode(code);
        }
      } else {
        final decoded = _namedEntities[raw.toLowerCase()];
        if (decoded != null) return decoded;
      }
      return m.group(0)!;
    });
    if (result == before) break;
  }
  return result;
}

/// Captured value of a quoted/unquoted attribute match group.
String? _attrGroup(Match match) =>
    match.group(2) ?? match.group(3) ?? match.group(4);

const Map<String, String> _namedEntities = {
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
  'nbsp': '\u00a0',
};

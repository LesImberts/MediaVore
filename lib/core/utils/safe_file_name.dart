/// Turns a free-text label (a title, a list name) into a single, safe
/// file-name component: no path separator, no character reserved by a file
/// system, no leading dot (hidden file), no trailing dot (invalid on Windows).
///
/// Each character of `/ \ : * ? " < > |`, the ASCII control characters
/// (U+0000–U+001F, U+007F–U+009F) and every whitespace run is replaced by `_`; runs
/// of `_` (including underscores already in [input]) collapse into one, and
/// leading or trailing `_` and `.` are removed. Other Unicode letters
/// (é, ü, 日本) are kept.
/// The result is truncated to at most [maxBytes] bytes once UTF-8 encoded,
/// cut between code points, so the complete file name stays under the
/// 255-byte limit of most file systems (ext4, APFS, F2FS) whatever the
/// script: 80 CJK characters or emoji would already take 240 or 320 bytes.
/// [fallback] is returned when nothing usable remains.
String safeFileNamePart(
  String input, {
  int maxBytes = 120,
  String fallback = 'untitled',
}) {
  // Code points reserved in Windows file names (`/ \ : * ? " < > |`).
  const reserved = {0x2F, 0x5C, 0x3A, 0x2A, 0x3F, 0x22, 0x3C, 0x3E, 0x7C};

  final buffer = StringBuffer();
  var pendingSeparator = false;
  for (final rune in input.runes) {
    final char = String.fromCharCode(rune);
    final isSeparator =
        reserved.contains(rune) ||
        rune <= 0x1F ||
        (rune >= 0x7F && rune <= 0x9F) ||
        char.trim().isEmpty;
    // An input underscore is a separator too, so `_` runs collapse with the
    // replaced characters (single `_` between two kept letters).
    if (isSeparator || rune == 0x5F /* '_' */ ) {
      pendingSeparator = true;
    } else {
      if (pendingSeparator) buffer.write('_');
      pendingSeparator = false;
      buffer.write(char);
    }
  }

  var name = _trimEdgeSeparators(buffer.toString());
  if (name.isEmpty) return fallback;
  name = _trimEdgeSeparators(_truncateUtf8(name, maxBytes));
  return name.isEmpty ? fallback : name;
}

/// Keeps the longest prefix of whole code points of [name] whose UTF-8
/// encoding fits in [maxBytes]: a surrogate pair (emoji) is never split. A
/// multi-code-point grapheme (flag, skin tone) may be shortened, which still
/// gives a valid file name.
String _truncateUtf8(String name, int maxBytes) {
  final buffer = StringBuffer();
  var bytes = 0;
  for (final rune in name.runes) {
    final size = rune < 0x80
        ? 1
        : rune < 0x800
        ? 2
        : rune < 0x10000
        ? 3
        : 4;
    if (bytes + size > maxBytes) break;
    bytes += size;
    buffer.writeCharCode(rune);
  }
  return buffer.toString();
}

/// Removes leading and trailing `_` and `.`: a leading dot would make a
/// hidden file, a trailing dot is invalid on Windows, and separators never
/// open or close the name.
String _trimEdgeSeparators(String name) {
  var start = 0;
  var end = name.length;
  while (start < end && (name[start] == '_' || name[start] == '.')) {
    start++;
  }
  while (end > start && (name[end - 1] == '_' || name[end - 1] == '.')) {
    end--;
  }
  return name.substring(start, end);
}

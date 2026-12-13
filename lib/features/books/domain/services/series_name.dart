/// Normalization of series (cycle) names, used to group books of a same
/// cycle across manual entries.
///
/// Pure and dependency-free so it can be unit-tested in isolation.
abstract final class SeriesName {
  static const Map<String, String> _accents = {
    'à': 'a',
    'á': 'a',
    'â': 'a',
    'ã': 'a',
    'ä': 'a',
    'å': 'a',
    'ç': 'c',
    'è': 'e',
    'é': 'e',
    'ê': 'e',
    'ë': 'e',
    'ì': 'i',
    'í': 'i',
    'î': 'i',
    'ï': 'i',
    'ñ': 'n',
    'ò': 'o',
    'ó': 'o',
    'ô': 'o',
    'õ': 'o',
    'ö': 'o',
    'ù': 'u',
    'ú': 'u',
    'û': 'u',
    'ü': 'u',
    'ý': 'y',
    'ÿ': 'y',
    'œ': 'oe',
    'æ': 'ae',
  };

  /// Case-, whitespace- and accent-insensitive form of [name] used for
  /// equality: `"Le Cycle  de   Dune"` and `"le cycle de dûné"` match.
  static String normalize(String name) {
    final collapsed = name
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .join(' ');
    final buffer = StringBuffer();
    for (final rune in collapsed.runes) {
      buffer.write(
        _accents[String.fromCharCode(rune)] ?? String.fromCharCode(rune),
      );
    }
    return buffer.toString();
  }

  /// Displays a volume number: `1`, `2`, `2.5`, without the trailing `.0`.
  static String formatPosition(double position) =>
      position == position.roundToDouble()
      ? position.round().toString()
      : position.toString();
}

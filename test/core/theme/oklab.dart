import 'dart:math' as math;
import 'dart:ui';

/// sRGB channel (0..1) to linear light.
double _linear(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

/// OKLab coordinates (L, a, b) of an opaque sRGB [color].
///
/// Björn Ottosson (2020): sRGB -> linear sRGB -> LMS -> OKLab. L, a and b are
/// in comparable units, so a plain Euclidean distance is perceptually uniform.
List<double> srgbToOklab(Color color) {
  final r = _linear(color.r);
  final g = _linear(color.g);
  final b = _linear(color.b);

  final l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b;
  final m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b;
  final s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b;

  final l3 = math.pow(l, 1 / 3).toDouble();
  final m3 = math.pow(m, 1 / 3).toDouble();
  final s3 = math.pow(s, 1 / 3).toDouble();

  return <double>[
    0.2104542553 * l3 + 0.7936177850 * m3 - 0.0040720468 * s3,
    1.9779984951 * l3 - 2.4285922050 * m3 + 0.4505937099 * s3,
    0.0259040371 * l3 + 0.7827717662 * m3 - 0.8086757660 * s3,
  ];
}

/// Euclidean distance between two opaque sRGB colors in OKLab.
double oklabDistance(Color a, Color b) {
  final la = srgbToOklab(a);
  final lb = srgbToOklab(b);
  var sum = 0.0;
  for (var i = 0; i < 3; i++) {
    final difference = la[i] - lb[i];
    sum += difference * difference;
  }
  return math.sqrt(sum);
}

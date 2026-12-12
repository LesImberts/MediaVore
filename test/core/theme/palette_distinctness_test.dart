import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/theme/app_palette.dart';

import 'oklab.dart';

/// Minimum OKLab distance between two palettes of the same brightness for
/// them to be told apart at a glance (measured over bg, surface and primary).
const double _minDistinctDistance = 0.035;

void main() {
  group('OKLab', () {
    test('should map white to L=1, a=0, b=0 and black to L=0', () {
      final white = srgbToOklab(const Color(0xFFFFFFFF));
      expect(white[0], closeTo(1, 1e-3));
      expect(white[1], closeTo(0, 1e-3));
      expect(white[2], closeTo(0, 1e-3));

      final black = srgbToOklab(const Color(0xFF000000));
      expect(black[0], closeTo(0, 1e-3));
      expect(black[1], closeTo(0, 1e-3));
      expect(black[2], closeTo(0, 1e-3));
    });

    test('should put black and white at distance ~1', () {
      expect(
        oklabDistance(const Color(0xFFFFFFFF), const Color(0xFF000000)),
        closeTo(1.0, 1e-3),
      );
    });
  });

  group('Palette distinctness', () {
    double distanceBetween(AppPalette a, AppPalette b) {
      final components = [
        oklabDistance(a.bg, b.bg),
        oklabDistance(a.surface, b.surface),
        oklabDistance(a.primary, b.primary),
      ];
      return components.reduce(math.max);
    }

    for (final brightness in [Brightness.light, Brightness.dark]) {
      final palettes = AppPalette.values
          .where((p) => p.brightness == brightness)
          .toList();

      test('should keep every ${brightness.name} palette apart', () {
        for (var i = 0; i < palettes.length; i++) {
          for (var j = i + 1; j < palettes.length; j++) {
            final distance = distanceBetween(palettes[i], palettes[j]);
            expect(
              distance,
              greaterThanOrEqualTo(_minDistinctDistance),
              reason:
                  '${palettes[i].id.name}/${palettes[j].id.name}: '
                  'OKLab distance ${distance.toStringAsFixed(4)}',
            );
          }
        }
      });
    }

    test('should keep the closest pairs at the distances of the table', () {
      const expected = <(String, String, double)>[
        ('paper', 'mist', 0.0385),
        ('paper', 'sand', 0.0386),
        ('ink', 'night', 0.0401),
        ('slate', 'espresso', 0.0597),
      ];
      for (final (nameA, nameB, distance) in expected) {
        final a = AppPalette.of(AppPaletteId.values.byName(nameA));
        final b = AppPalette.of(AppPaletteId.values.byName(nameB));
        expect(
          distanceBetween(a, b),
          closeTo(distance, 0.001),
          reason: '$nameA/$nameB',
        );
      }
    });
  });
}

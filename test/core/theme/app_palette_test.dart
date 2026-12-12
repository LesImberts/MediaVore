import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/theme/app_palette.dart';

void main() {
  group('AppPalette surfaces', () {
    // Values of the design prototype and preserved legacy palettes.
    const expected = <AppPaletteId, List<int>>{
      AppPaletteId.paper: [0xFFF6F4EF, 0xFFFFFFFF, 0xFFECE8DF, 0xFFDED8CC],
      AppPaletteId.sand: [0xFFFBECD0, 0xFFFFFCF6, 0xFFF4DDB4, 0xFFEBCD99],
      AppPaletteId.mist: [0xFFE2EBF4, 0xFFFFFFFF, 0xFFD2E1F2, 0xFFC0D5ED],
      AppPaletteId.ink: [0xFF121110, 0xFF1C1B19, 0xFF292723, 0xFF36332E],
      AppPaletteId.night: [0xFF0E1320, 0xFF161D2E, 0xFF212A3F, 0xFF2C3650],
      AppPaletteId.oled: [0xFF000000, 0xFF0D0D0D, 0xFF1A1A1A, 0xFF262626],
      AppPaletteId.classicLight: [
        0xFFF8F9FA,
        0xFFFFFFFF,
        0xFFECEFF1,
        0xFFCFD8DC,
      ],
      AppPaletteId.parchment: [0xFFF5F2E7, 0xFFEFEBD8, 0xFFE0D9BC, 0xFFC9C0A0],
      AppPaletteId.mint: [0xFFF0F5F5, 0xFFFFFFFF, 0xFFD9E9E9, 0xFFB9D3D3],
      AppPaletteId.solarizedLight: [
        0xFFFDF6E3,
        0xFFEEE8D5,
        0xFFE8E2CF,
        0xFFD3CBB7,
      ],
      AppPaletteId.pinky: [0xFFFFE4E1, 0xFFFFF0F5, 0xFFFFC8D3, 0xFFF4A7B9],
      AppPaletteId.classicDark: [
        0xFF121212,
        0xFF1E1E1E,
        0xFF2F2F2F,
        0xFF3D3D3D,
      ],
      AppPaletteId.slate: [0xFF262626, 0xFF333333, 0xFF3D3D3D, 0xFF4A4A4A],
      AppPaletteId.midnight: [0xFF1A1A2E, 0xFF162447, 0xFF1F4068, 0xFF2A4D7A],
      AppPaletteId.espresso: [0xFF2C2B2A, 0xFF3B3A39, 0xFF494745, 0xFF5A5856],
    };

    test(
      'should expose the six core palettes of the design and legacy palettes',
      () {
        expect(AppPalette.coreValues.map((p) => p.id), [
          AppPaletteId.paper,
          AppPaletteId.sand,
          AppPaletteId.mist,
          AppPaletteId.ink,
          AppPaletteId.night,
          AppPaletteId.oled,
        ]);
        expect(AppPalette.values.map((p) => p.id), AppPaletteId.values);
      },
    );

    for (final palette in AppPalette.values) {
      test('should match expected surfaces for ${palette.id.name}', () {
        final values = expected[palette.id]!;
        expect(palette.bg, Color(values[0]));
        expect(palette.surface, Color(values[1]));
        expect(palette.surface2, Color(values[2]));
        expect(palette.border, Color(values[3]));
        expect(palette.brightness, palette.id.brightness);
      });
    }
  });

  group('AppPalette shared tokens', () {
    // v1.3 accents of the preserved legacy palettes (primary, onPrimary,
    // text, text2; "—" = brightness default).
    const legacyAccents = <AppPaletteId, List<int>>{
      AppPaletteId.classicLight: [
        0xFF673AB7,
        0xFFFFFFFF,
        0xFF1B1A17,
        0xFF5C584F,
      ],
      AppPaletteId.parchment: [0xFF8B4513, 0xFFFFFFFF, 0xFF2C2C2C, 0xFF5A5A5A],
      AppPaletteId.mint: [0xFF007D79, 0xFFFFFFFF, 0xFF1B1A17, 0xFF5C584F],
      AppPaletteId.solarizedLight: [
        0xFF006CB1,
        0xFFFFFFFF,
        0xFF073642,
        0xFF52686F,
      ],
      AppPaletteId.pinky: [0xFFC71585, 0xFFFFFFFF, 0xFF9400D3, 0xFF932CAB],
      AppPaletteId.classicDark: [
        0xFF9269FF,
        0xFF121110,
        0xFFF3F0EA,
        0xFFABA59A,
      ],
      AppPaletteId.slate: [0xFFAFAF87, 0xFF121110, 0xFFF3F0EA, 0xFFADA79C],
      AppPaletteId.midnight: [0xFFF6516A, 0xFF121110, 0xFFF3F0EA, 0xFFB0AA9F],
      AppPaletteId.espresso: [0xFFD4A276, 0xFF121110, 0xFFF3F0EA, 0xFFBBB5A9],
    };

    for (final palette in AppPalette.lightPalettes) {
      test('should match the light prototype for ${palette.id.name}', () {
        expect(palette.movie, const Color(0xFFB23A0A));
        expect(palette.movieBg, const Color(0xFFFBE7DC));
        expect(palette.series, const Color(0xFF1D4ED8));
        expect(palette.seriesBg, const Color(0xFFDFE7FB));
        expect(palette.onSeries, const Color(0xFFFFFFFF));
        expect(palette.book, const Color(0xFF44700C));
        expect(palette.bookBg, const Color(0xFFE5EFD6));
        expect(palette.duo, const Color(0xFF7C3AED));
        expect(palette.duoBg, const Color(0xFFEDE4FD));
        expect(palette.danger, const Color(0xFFB42318));
        expect(palette.onDanger, const Color(0xFFFFFFFF));
        expect(palette.success, const Color(0xFF1A6B33));
        expect(palette.onSuccess, const Color(0xFFFFFFFF));
        if (AppPalette.coreValues.contains(palette)) {
          expect(palette.text, const Color(0xFF1B1A17));
          expect(palette.text2, const Color(0xFF5C584F));
          expect(palette.primary, const Color(0xFF1B1A17));
          expect(palette.onPrimary, const Color(0xFFFFFFFF));
        }
      });
    }

    for (final palette in AppPalette.darkPalettes) {
      test('should match the dark prototype for ${palette.id.name}', () {
        expect(palette.movie, const Color(0xFFFB8A4C));
        expect(palette.movieBg, const Color(0xFF3A2418));
        expect(palette.series, const Color(0xFF8AB0FF));
        expect(palette.seriesBg, const Color(0xFF1C2640));
        expect(palette.onSeries, const Color(0xFF121110));
        expect(palette.book, const Color(0xFFA8CC6E));
        expect(palette.bookBg, const Color(0xFF25301A));
        expect(palette.duo, const Color(0xFFB99BFF));
        expect(palette.duoBg, const Color(0xFF2A2140));
        expect(palette.danger, const Color(0xFFFF9B8A));
        expect(palette.onDanger, const Color(0xFF121110));
        expect(palette.success, const Color(0xFF86D69C));
        expect(palette.onSuccess, const Color(0xFF121110));
        if (AppPalette.coreValues.contains(palette)) {
          expect(palette.text, const Color(0xFFF3F0EA));
          expect(palette.text2, const Color(0xFFABA59A));
          expect(palette.primary, const Color(0xFFF3F0EA));
          expect(palette.onPrimary, const Color(0xFF121110));
        }
      });
    }

    test('should use the ink as primary for core palettes and the v1.3 accent '
        'for legacy ones', () {
      for (final palette in AppPalette.coreValues) {
        expect(palette.primary, palette.text, reason: palette.id.name);
      }
      for (final palette in AppPalette.values) {
        if (AppPalette.coreValues.contains(palette)) continue;
        final expected = legacyAccents[palette.id]!;
        expect(palette.primary, isNot(palette.text), reason: palette.id.name);
        expect(palette.primary, Color(expected[0]), reason: palette.id.name);
        expect(palette.onPrimary, Color(expected[1]), reason: palette.id.name);
        expect(palette.text, Color(expected[2]), reason: palette.id.name);
        expect(palette.text2, Color(expected[3]), reason: palette.id.name);
      }
    });

    test('should outline state controls with text2, not border', () {
      for (final palette in AppPalette.values) {
        expect(palette.stateOutline, palette.text2, reason: palette.id.name);
        expect(palette.stateOutline, isNot(palette.border));
      }
    });
  });

  group('AppPalette semantic states', () {
    test('should keep danger separate from media colors', () {
      for (final palette in AppPalette.values) {
        final media = {
          palette.movie,
          palette.series,
          palette.book,
          palette.duo,
        };
        expect(media.contains(palette.danger), isFalse);
        expect(media.contains(palette.success), isFalse);
      }
    });

    test('should map errors and favorites to danger', () {
      final colors = AppPalette.paper.toExtension();
      expect(colors.error, colors.danger);
      expect(colors.likeHeart, colors.danger);
      expect(colors.seenBadge, colors.success);
    });
  });

  group('AppPalette storage', () {
    test('should keep stable storage identifiers', () {
      expect(AppPaletteId.values.map((id) => id.name), [
        'paper',
        'sand',
        'mist',
        'ink',
        'night',
        'oled',
        'classicLight',
        'parchment',
        'mint',
        'solarizedLight',
        'pinky',
        'classicDark',
        'slate',
        'midnight',
        'espresso',
      ]);
    });

    test('should resolve a known identifier', () {
      expect(
        AppPalette.fromStorageId('sand', Brightness.light),
        AppPalette.sand,
      );
      expect(
        AppPalette.fromStorageId('mist', Brightness.light),
        AppPalette.mist,
      );
      expect(
        AppPalette.fromStorageId('mint', Brightness.light),
        AppPalette.mint,
      );
      expect(
        AppPalette.fromStorageId('classicLight', Brightness.light),
        AppPalette.classicLight,
      );
      expect(
        AppPalette.fromStorageId('oled', Brightness.dark),
        AppPalette.oled,
      );
      expect(
        AppPalette.fromStorageId('night', Brightness.dark),
        AppPalette.night,
      );
      expect(
        AppPalette.fromStorageId('classicDark', Brightness.dark),
        AppPalette.classicDark,
      );
    });

    test('should fall back to the default of the brightness', () {
      expect(
        AppPalette.fromStorageId(null, Brightness.light),
        AppPalette.paper,
      );
      expect(
        AppPalette.fromStorageId('unknown_theme', Brightness.light),
        AppPalette.paper,
      );
      expect(
        AppPalette.fromStorageId('sable', Brightness.light),
        AppPalette.paper,
      );
      expect(
        AppPalette.fromStorageId('encre', Brightness.dark),
        AppPalette.ink,
      );
      expect(
        AppPalette.fromStorageId('night', Brightness.light),
        AppPalette.paper,
      );
      expect(
        AppPalette.fromStorageId('paper', Brightness.dark),
        AppPalette.ink,
      );
    });
  });

  group('Default palettes', () {
    test('DefaultLightPalette should resolve to default light (paper)', () {
      expect(const DefaultLightPalette().palette, AppPalette.defaultLight);
      expect(
        const DefaultLightPalette().toThemeData().scaffoldBackgroundColor,
        AppPalette.paper.bg,
      );
    });

    test('DefaultDarkPalette should resolve to default dark (ink)', () {
      expect(const DefaultDarkPalette().palette, AppPalette.defaultDark);
      expect(
        const DefaultDarkPalette().toThemeData().scaffoldBackgroundColor,
        AppPalette.ink.bg,
      );
    });
  });

  group('AppThemeExtension', () {
    test('should copy and lerp every token', () {
      final light = AppPalette.paper.toExtension();
      final dark = AppPalette.ink.toExtension();

      expect(light.copyWith(danger: dark.danger).danger, dark.danger);
      expect(light.copyWith().movie, light.movie);
      expect(light.lerp(dark, 0).bg, light.bg);
      expect(light.lerp(dark, 1).bg, dark.bg);
      expect(light.lerp(dark, 1).onSeries, dark.onSeries);
      expect(light.lerp(dark, 1).onSuccess, dark.onSuccess);
      expect(light.lerp(null, 0.5), same(light));
    });
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/utils/safe_file_name.dart';

void main() {
  group('safeFileNamePart', () {
    test('should replace path separators and reserved characters', () {
      expect(safeFileNamePart('Face/Off'), 'Face_Off');
      expect(safeFileNamePart('Films/Séries'), 'Films_Séries');
      expect(safeFileNamePart(r'a\b:c*d?e"f<g>h|i'), 'a_b_c_d_e_f_g_h_i');
    });

    test('should keep a plain title spaced like today', () {
      expect(safeFileNamePart('The Matrix'), 'The_Matrix');
    });

    test('should collapse whitespace runs and input underscores', () {
      expect(safeFileNamePart('  The  Matrix  '), 'The_Matrix');
      expect(safeFileNamePart('a__b'), 'a_b');
    });

    test('should trim dots so the name is not hidden and not ".."', () {
      expect(safeFileNamePart('../etc'), 'etc');
      expect(safeFileNamePart('.hidden'), 'hidden');
      expect(safeFileNamePart('..'), 'untitled');
    });

    test('should keep other Unicode letters unchanged', () {
      expect(safeFileNamePart('Amélie'), 'Amélie');
      expect(safeFileNamePart('日本'), '日本');
    });

    test('should fall back when nothing usable remains', () {
      expect(safeFileNamePart('/'), 'untitled');
      expect(safeFileNamePart(''), 'untitled');
      expect(safeFileNamePart('///'), 'untitled');
    });

    test('should use the caller fallback when asked', () {
      expect(safeFileNamePart('/', fallback: 'list'), 'list');
    });

    test('should replace C1 control characters', () {
      expect(safeFileNamePart('a\u0085b\u009Fc'), 'a_b_c');
    });

    test('should truncate to maxBytes once UTF-8 encoded', () {
      expect(safeFileNamePart('a' * 200), 'a' * 120);
      expect(safeFileNamePart('a' * 200, maxBytes: 40), 'a' * 40);
      // 3 bytes per CJK character: 40 fit in 120 bytes.
      expect(safeFileNamePart('日' * 100), '日' * 40);
      // é takes 2 bytes: 59 × 'é' + 'a' = 119 bytes, the next 'é' overflows.
      expect(safeFileNamePart('${'é' * 59}aé'), '${'é' * 59}a');
    });

    test('should keep the whole file name under 255 bytes', () {
      for (final title in ['日' * 200, '😀' * 200, 'é' * 300, 'a' * 500]) {
        final name = 'mediavore_${safeFileNamePart(title)}_history.json';
        expect(utf8.encode(name).length, lessThanOrEqualTo(255), reason: title);
      }
    });

    test('should never split a surrogate pair at the truncation boundary', () {
      // 😀 is two UTF-16 code units and four UTF-8 bytes.
      expect(safeFileNamePart('${'a' * 116}😀'), '${'a' * 116}😀');
      expect(safeFileNamePart('${'a' * 117}😀'), 'a' * 117);
      final truncated = safeFileNamePart('😀' * 80);
      expect(truncated, '😀' * 30);
      expect(truncated.runes.length, 30);
    });

    test('should stay valid after truncation cuts on a separator', () {
      // The space run becomes one '_' at byte 118: the 120-byte prefix keeps
      // it and the following 'b'.
      expect(safeFileNamePart('${'a' * 118} ${'b' * 20}'), '${'a' * 118}_b');
    });
  });
}

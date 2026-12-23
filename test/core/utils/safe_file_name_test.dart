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

    test('should truncate to maxLength user-perceived characters', () {
      expect(safeFileNamePart('a' * 200), 'a' * 80);
      expect(safeFileNamePart('a' * 200, maxLength: 40), 'a' * 40);
    });

    test('should never split a surrogate pair at the truncation boundary', () {
      // 😀 is two UTF-16 code units but a single user-perceived character.
      expect(safeFileNamePart('a' * 79 + '😀'), 'a' * 79 + '😀');
      expect(safeFileNamePart('a' * 80 + '😀'), 'a' * 80);
      expect(safeFileNamePart('😀' * 80), '😀' * 80);
      final truncated = safeFileNamePart('😀' * 80, maxLength: 40);
      expect(truncated, '😀' * 40);
      expect(truncated.runes.length, 40);
    });

    test('should stay valid after truncation cuts on a separator', () {
      // The first separator of the space run lands at index 78: taking the
      // first 80 characters keeps it and the following 'b'.
      expect(safeFileNamePart('${'a' * 78} ${'b' * 20}'), '${'a' * 78}_b');
    });
  });
}

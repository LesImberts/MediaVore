import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/features/books/domain/services/series_name.dart';

void main() {
  group('SeriesName.normalize', () {
    test('should be case- and whitespace-insensitive', () {
      expect(
        SeriesName.normalize('  Le  Cycle  de   Dune '),
        SeriesName.normalize('le cycle de dune'),
      );
      expect(SeriesName.normalize('Le Cycle  de   Dune'), 'le cycle de dune');
    });

    test('should ignore accents', () {
      expect(
        SeriesName.normalize('Le cycle de dûné'),
        SeriesName.normalize('le cycle de dune'),
      );
    });

    test('should fold the œ and æ ligatures', () {
      expect(SeriesName.normalize('Cœur Ætherique'), 'coeur aetherique');
    });

    test('should ignore an empty or whitespace-only name', () {
      expect(SeriesName.normalize(''), '');
      expect(SeriesName.normalize('   '), '');
    });
  });

  group('SeriesName.formatPosition', () {
    test('should drop the trailing .0 of an integer position', () {
      expect(SeriesName.formatPosition(1), '1');
      expect(SeriesName.formatPosition(2.0), '2');
    });

    test('should keep a decimal position', () {
      expect(SeriesName.formatPosition(2.5), '2.5');
      expect(SeriesName.formatPosition(1.25), '1.25');
    });
  });
}

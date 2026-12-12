import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/utils/json_maps.dart';

void main() {
  group('jsonStringList', () {
    test('should return the non-empty strings of a decoded JSON list', () {
      expect(jsonStringList(['a', '', 'b']), ['a', 'b']);
    });

    test('should skip non-string entries', () {
      expect(jsonStringList(['a', 1, true, null, 'b']), ['a', 'b']);
    });

    test('should return an empty list for non-list values', () {
      expect(jsonStringList(null), isEmpty);
      expect(jsonStringList('a'), isEmpty);
      expect(jsonStringList({'a': 'b'}), isEmpty);
    });
  });

  group('jsonObjectList', () {
    test('should return the JSON objects of a list, skipping others', () {
      expect(
        jsonObjectList([
          {'a': 1},
          'skip',
          {'b': 2},
        ]),
        [
          {'a': 1},
          {'b': 2},
        ],
      );
    });

    test('should return an empty list for non-list values', () {
      expect(jsonObjectList(null), isEmpty);
      expect(jsonObjectList({'a': 1}), isEmpty);
    });
  });

  group('jsonObject', () {
    test('should return the map when value is a JSON object', () {
      expect(jsonObject({'a': 1}), {'a': 1});
    });

    test('should return null when value is not a JSON object', () {
      expect(jsonObject(null), isNull);
      expect(jsonObject('a'), isNull);
      expect(
        jsonObject([
          {'a': 1},
        ]),
        isNull,
      );
    });
  });
}

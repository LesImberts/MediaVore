import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/utils/calendar_days.dart';

void main() {
  // Every assertion must be correct in ANY time zone: the helper compares
  // local calendar days, so a DST change (23 h or 25 h local days) never
  // shifts the result.
  group('calendarDaysBetween', () {
    test('should return 0 for two times on the same local day', () {
      expect(
        calendarDaysBetween(
          DateTime(2026, 5, 10, 8),
          DateTime(2026, 5, 10, 22),
        ),
        0,
      );
    });

    test('should return 1 from 23:00 to 01:00 the next day', () {
      expect(
        calendarDaysBetween(
          DateTime(2026, 5, 10, 23),
          DateTime(2026, 5, 11, 1),
        ),
        1,
      );
    });

    test('should count one day across the spring-DST day', () {
      expect(
        calendarDaysBetween(
          DateTime(2026, 3, 29, 21),
          DateTime(2026, 3, 30, 10),
        ),
        1,
      );
    });

    test('should count one day across the autumn-DST day', () {
      expect(
        calendarDaysBetween(
          DateTime(2026, 10, 25, 1),
          DateTime(2026, 10, 26, 23),
        ),
        1,
      );
    });

    test('should count full days between distant dates', () {
      expect(
        calendarDaysBetween(DateTime(2026, 3, 28), DateTime(2026, 3, 31)),
        3,
      );
    });

    test('should be negative when to is before from', () {
      expect(
        calendarDaysBetween(DateTime(2026, 3, 31), DateTime(2026, 3, 28)),
        -3,
      );
    });

    test('should count one day across the year boundary', () {
      expect(
        calendarDaysBetween(
          DateTime(2026, 12, 31, 23, 59),
          DateTime(2027, 1, 1, 0, 1),
        ),
        1,
      );
    });

    test('should count leap days', () {
      expect(
        // DateTime(2028, 3) is midnight of March 1 (the default day).
        calendarDaysBetween(DateTime(2028, 2, 28), DateTime(2028, 3)),
        2,
      );
    });

    test('should convert a UTC-flagged input to local first', () {
      final x = DateTime(2026, 3, 29, 21);
      final y = DateTime(2026, 3, 30, 10);
      expect(calendarDaysBetween(x.toUtc(), y), calendarDaysBetween(x, y));
    });
  });
}

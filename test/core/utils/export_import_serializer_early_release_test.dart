import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/utils/export_import_serializer.dart';

/// Archive holding [files] (name to CSV text).
List<int> _zip(Map<String, String> files) {
  final archive = Archive();
  for (final MapEntry(:key, :value) in files.entries) {
    final bytes = utf8.encode(value);
    archive.addFile(ArchiveFile(key, bytes.length, bytes));
  }
  return ZipEncoder().encode(archive);
}

void main() {
  group('ExportEnvelope series early-release leads', () {
    test(
      'should restore every early-release lead when an envelope round-trips',
      () {
        final original = ExportEnvelope(
          version: 1,
          exportedAt: DateTime.utc(2025),
          earlyReleaseDays: {100: 7, 200: 3},
        );

        final parsed = ExportEnvelope.fromZipBytes(original.toZipBytes());

        expect(parsed.earlyReleaseDays, {100: 7, 200: 3});
        expect(parsed.warnings, isEmpty);
      },
    );

    test('should write no early_release.csv when nothing is set', () {
      final original = ExportEnvelope(
        version: 1,
        exportedAt: DateTime.utc(2025),
        earlyReleaseDays: <int, int>{},
      );

      final names = ZipDecoder()
          .decodeBytes(original.toZipBytes())
          .map((f) => f.name);
      expect(names, isNot(contains('early_release.csv')));
      expect(
        ExportEnvelope.fromZipBytes(original.toZipBytes()).earlyReleaseDays,
        isEmpty,
      );
    });

    test('should read an archive without early_release.csv as empty, with no '
        'warning', () {
      final parsed = ExportEnvelope.fromZipBytes(
        _zip({
          'meta.csv':
              'version,exportedAt,source\r\n1,2025-06-01T10:00:00.000Z,\r\n',
          'seen.csv':
              'tmdbId,type,title,posterPath,seenDate,seasonNumber,'
              'episodeNumber,runtime,genres\r\n'
              '1,movie,A,,2025-01-01T00:00:00.000Z,,,,\r\n',
        }),
      );

      expect(parsed.earlyReleaseDays, isEmpty);
      expect(parsed.warnings, isEmpty);
    });

    test('should skip a row with a missing id or a non-positive lead', () {
      final parsed = ExportEnvelope.fromZipBytes(
        _zip({
          'meta.csv':
              'version,exportedAt,source\r\n1,2025-06-01T10:00:00.000Z,\r\n',
          'early_release.csv':
              'tmdbId,leadDays\r\n'
              '300,7\r\n'
              'abc,5\r\n'
              '400,not-an-int\r\n'
              '500,0\r\n',
        }),
      );

      expect(parsed.earlyReleaseDays, {300: 7});
      expect(parsed.warnings, [
        'early_release.csv row 3: invalid tmdbId "abc"',
        'early_release.csv row 4: invalid leadDays "not-an-int"',
        'early_release.csv row 5: invalid leadDays "0"',
      ]);
    });
  });
}

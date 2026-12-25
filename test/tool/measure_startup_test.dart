import 'package:flutter_test/flutter_test.dart';

import '../../tool/measure_startup.dart';

void main() {
  group('parseStartupLines', () {
    test('should parse startup samples out of raw logcat lines', () {
      const raw = [
        '12-23 10:00:00.000 12345 12345 I flutter : [startup] prefs 12 ms @345 ms',
        '12-23 10:00:00.100 12345 12345 I flutter : [startup] documents_dir 7 ms @348 ms',
        '12-23 10:00:00.200 12345 12345 I flutter : [startup] loading_frame 0 ms @120 ms',
      ];

      final samples = parseStartupLines(raw);

      expect(
        [for (final s in samples) (s.step, s.durationMs, s.elapsedMs)],
        const [
          ('prefs', 12, 345),
          ('documents_dir', 7, 348),
          ('loading_frame', 0, 120),
        ],
      );
    });

    test('should ignore lines without a startup marker', () {
      expect(
        parseStartupLines([
          '12-23 10:00:00.000 12345 I flutter : hello world',
          '[startup]',
          '[startup] prefs not-a-number ms @345 ms',
          '[startup] prefs 12 ms @nope ms',
        ]),
        isEmpty,
      );
    });

    test('should keep samples matching anywhere in the line', () {
      final samples = parseStartupLines([
        'garbage [startup] isar_open 321 ms @1000 ms trailing',
      ]);

      expect(samples, hasLength(1));
      expect(samples.single.step, 'isar_open');
      expect(samples.single.durationMs, 321);
      expect(samples.single.elapsedMs, 1000);
    });
  });

  group('parseTotalTime', () {
    test('should parse TotalTime from am start -W output', () {
      const output = '''
Starting: Intent { cmp=fr.zimberts.mediavore/.MainActivity }
Status: ok
Activity: fr.zimberts.mediavore/.MainActivity
ThisTime: 567
TotalTime: 890
WaitTime: 1024
Complete''';

      expect(parseTotalTime(output), 890);
    });

    test('should return null when TotalTime is absent', () {
      expect(parseTotalTime('Status: ok\nComplete'), isNull);
    });
  });

  group('median', () {
    test('should compute the median of an odd count', () {
      expect(median([5, 1, 3]), 3);
    });

    test('should compute the median of an even count', () {
      expect(median([5, 1, 3, 2]), 2);
    });

    test('should return null for an empty list', () {
      expect(median(const []), isNull);
    });
  });

  group('renderReport', () {
    test('should render one row per step with median and min-max', () {
      final report = renderReport(const [
        RunMeasurement(
          totalTimeMs: 900,
          samples: [
            StartupSample(step: 'prefs', durationMs: 10, elapsedMs: 100),
            StartupSample(step: 'prefs', durationMs: 30, elapsedMs: 300),
          ],
        ),
        RunMeasurement(
          totalTimeMs: 1100,
          samples: [
            StartupSample(step: 'prefs', durationMs: 20, elapsedMs: 200),
            StartupSample(step: 'di_init', durationMs: 40, elapsedMs: 400),
          ],
        ),
      ]);

      expect(report, contains('## Startup measurement (2 runs)'));
      expect(report, contains('| prefs | 3 | 20 | 10..30 | 200 | 100..300 |'));
      expect(
        report,
        contains('| di_init | 1 | 40 | 40..40 | 400 | 400..400 |'),
      );
      expect(report, contains('median 900..1100'));
    });

    test(
      'should render a step missing from one run only for the runs it has',
      () {
        final report = renderReport(const [
          RunMeasurement(
            totalTimeMs: null,
            samples: [
              StartupSample(step: 'isar_open', durationMs: 50, elapsedMs: 500),
            ],
          ),
          RunMeasurement(totalTimeMs: null, samples: []),
        ]);

        expect(
          report,
          contains('| isar_open | 1 | 50 | 50..50 | 500 | 500..500 |'),
        );
        expect(report, isNot(contains('TotalTime')));
      },
    );
  });
}

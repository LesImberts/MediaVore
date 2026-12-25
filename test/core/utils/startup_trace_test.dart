import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/utils/startup_trace.dart';

/// A controllable clock so logged durations and elapsed times are exact.
class _FakeClock implements Stopwatch {
  int _ms = 0;

  void advance(int ms) => _ms += ms;

  @override
  Duration get elapsed => Duration(milliseconds: _ms);

  @override
  int get elapsedMicroseconds => _ms * 1000;

  @override
  int get elapsedMilliseconds => _ms;

  @override
  int get elapsedTicks => _ms;

  @override
  int get frequency => 1;

  @override
  bool get isRunning => true;

  @override
  void reset() => _ms = 0;

  @override
  void start() {}

  @override
  void stop() {}
}

void main() {
  late List<String> lines;
  late _FakeClock clock;

  StartupTrace buildTrace({bool enabled = true}) {
    lines = [];
    clock = _FakeClock();
    return StartupTrace.forTest(enabled: enabled, clock: clock, log: lines.add);
  }

  group('StartupTrace', () {
    test(
      'should log one span line with duration and elapsed since main',
      () async {
        final trace = buildTrace();
        clock.advance(100);
        final result = await trace.span('prefs', () async {
          clock.advance(42);
          return 'value';
        });

        expect(result, 'value');
        expect(lines, ['[startup] prefs 42 ms @142 ms']);
      },
    );

    test('should log a mark with a zero duration', () {
      final trace = buildTrace();
      clock.advance(250);
      trace.mark('loading_frame');

      expect(lines, ['[startup] loading_frame 0 ms @250 ms']);
    });

    test('should still log the line and rethrow when the body fails', () async {
      final trace = buildTrace();
      clock.advance(10);
      await expectLater(
        trace.span('di_init', () async {
          clock.advance(5);
          throw StateError('boom');
        }),
        throwsStateError,
      );

      expect(lines, ['[startup] di_init 5 ms @15 ms']);
    });

    test('should not log nor measure when disabled', () async {
      final trace = buildTrace(enabled: false);
      clock.advance(100);
      final result = await trace.span('prefs', () async {
        clock.advance(42);
        return 'value';
      });
      trace.mark('loading_frame');

      expect(result, 'value');
      expect(lines, isEmpty);
    });
  });

  group('process-wide instance', () {
    test(
      'should let tests inject an instance and reset it afterwards',
      () async {
        StartupTrace.reset();
        addTearDown(StartupTrace.reset);

        final trace = buildTrace();
        StartupTrace.setForTesting(trace);
        clock.advance(7);
        trace.mark('app_first_frame');

        expect(identical(StartupTrace.instance, trace), isTrue);
        expect(lines, ['[startup] app_first_frame 0 ms @7 ms']);

        StartupTrace.reset();
        // A fresh default instance is created on next access.
        expect(identical(StartupTrace.instance, trace), isFalse);
      },
    );
  });
}

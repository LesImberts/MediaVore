import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

/// Measures the app startup: each bootstrap step logs one line, parsed by
/// `tool/measure_startup.dart`, and also shows up in DevTools as a
/// `dart:developer` timeline event.
///
/// Log format, exactly one line per event:
/// ```
/// [startup] <step> <durationMs> ms @<elapsedSinceMainMs> ms
/// ```
/// for a [span], or `[startup] <event> 0 ms @<elapsedSinceMainMs> ms` for a
/// [mark].
///
/// Active only outside release mode; in release, [span] runs its [body]
/// without measuring or logging, so startup carries no tracing overhead.
class StartupTrace {
  StartupTrace._(this._clock, this._enabled, this._log);

  /// The process-wide trace. Created lazily; its clock starts the first time
  /// [start] or [instance] runs (i.e. at the top of `main`).
  static StartupTrace? _instance;

  static StartupTrace get instance => _instance ??= _create();

  final Stopwatch _clock;
  final bool _enabled;
  final void Function(String line) _log;

  static StartupTrace _create() {
    return StartupTrace._(Stopwatch()..start(), !kReleaseMode, debugPrint);
  }

  /// Starts (or restarts) the process-wide clock, so every step is measured
  /// from the top of `main`.
  static StartupTrace start() => _instance = _create();

  /// Times [body], logging one `[startup]` line when it completes, whether it
  /// succeeded or failed. Errors propagate unchanged.
  ///
  /// In release mode [body] is run and nothing is logged.
  Future<T> span<T>(String step, Future<T> Function() body) async {
    if (!_enabled) return body();
    final task = developer.TimelineTask();
    task.start(step);
    final start = _clock.elapsedMilliseconds;
    try {
      return await body();
    } finally {
      final elapsed = _clock.elapsedMilliseconds;
      _logLine('[startup] $step ${elapsed - start} ms @$elapsed ms');
      task.finish();
    }
  }

  /// Records one instantaneous event (duration 0), e.g. the first frame.
  void mark(String event) {
    if (!_enabled) return;
    developer.Timeline.instantSync(event);
    _logLine('[startup] $event 0 ms @${_clock.elapsedMilliseconds} ms');
  }

  void _logLine(String line) {
    try {
      _log(line);
    } catch (_) {
      // Logging must never break startup.
    }
  }

  /// Test seam: drops the process-wide instance so a test can inject its own
  /// with [setForTesting].
  @visibleForTesting
  static void reset() => _instance = null;

  /// Test seam: replaces the process-wide instance.
  @visibleForTesting
  static void setForTesting(StartupTrace trace) => _instance = trace;

  /// Test seam: a trace with injected clock, enabled flag and log sink.
  @visibleForTesting
  StartupTrace.forTest({
    bool enabled = true,
    Stopwatch? clock,
    void Function(String line)? log,
  }) : _clock = clock ?? (Stopwatch()..start()),
       _enabled = enabled,
       _log = log ?? debugPrint;
}

// Measures the app startup on a connected Android device or emulator by
// parsing the `[startup] <step> <durationMs> ms @<elapsedMs> ms` lines logged
// by `StartupTrace` (see lib/core/utils/startup_trace.dart).
//
// Usage:
//   dart run tool/measure_startup.dart [--runs 5] [--package fr.zimberts.mediavore]
//       [--activity .MainActivity] [--wait 10]
//
// For every run it force-stops the app, clears logcat, starts the app with
// `am start -W` (keeping `TotalTime`), waits [--wait] seconds, dumps logcat
// and keeps the startup lines. A Markdown table with the median and min-max
// duration and elapsed time per step, plus the median `TotalTime`, is printed
// at the end.
//
// Exits non-zero when `adb` is missing or no device is connected.

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

const packageDefault = 'fr.zimberts.mediavore';
const activityDefault = '.MainActivity';
const runsDefault = 5;
const waitSecondsDefault = 10;

/// One parsed `[startup]` sample, from one run.
class StartupSample {
  const StartupSample({
    required this.step,
    required this.durationMs,
    required this.elapsedMs,
  });

  /// Step or mark name.
  final String step;

  /// The step's own duration, or 0 for a mark.
  final int durationMs;

  /// Milliseconds since `main()` started.
  final int elapsedMs;
}

/// The startup data collected from one `am start -W` run.
class RunMeasurement {
  const RunMeasurement({required this.totalTimeMs, required this.samples});

  /// `TotalTime` reported by `am start -W`, in milliseconds.
  final int? totalTimeMs;

  final List<StartupSample> samples;
}

/// Median, minimum and maximum of a list of values.
class Stats {
  const Stats({required this.median, required this.min, required this.max});

  final int median;
  final int min;
  final int max;

  @override
  String toString() => '$median ($min..$max)';
}

/// Median of [values], or null when empty.
int? median(Iterable<int> values) {
  final sorted = values.toList()..sort();
  if (sorted.isEmpty) return null;
  final mid = sorted.length ~/ 2;
  if (sorted.length.isOdd) return sorted[mid];
  return (sorted[mid - 1] + sorted[mid]) ~/ 2;
}

List<int> _durations(Iterable<StartupSample> samples) => [
  for (final s in samples) s.durationMs,
];

List<int> _elapsed(Iterable<StartupSample> samples) => [
  for (final s in samples) s.elapsedMs,
];

/// Parses the `[startup] <step> <durationMs> ms @<elapsedMs> ms` samples out
/// of [lines] (raw `adb logcat -d` output, with the logcat prefix still on).
List<StartupSample> parseStartupLines(Iterable<String> lines) {
  final samples = <StartupSample>[];
  const marker = '[startup] ';
  final expression = RegExp(r'^(\S+) (\d+) ms @(\d+) ms');
  for (final line in lines) {
    final index = line.indexOf(marker);
    if (index == -1) continue;
    final match = expression.firstMatch(line.substring(index + marker.length));
    if (match == null) continue;
    samples.add(
      StartupSample(
        step: match.group(1)!,
        durationMs: int.parse(match.group(2)!),
        elapsedMs: int.parse(match.group(3)!),
      ),
    );
  }
  return samples;
}

/// Parses `TotalTime: <ms>` out of the `am start -W` output, or null when the
/// line is absent.
int? parseTotalTime(String startOutput) {
  for (final line in startOutput.split('\n')) {
    final match = RegExp(r'^TotalTime: (\d+)\s*$').firstMatch(line.trim());
    if (match != null) return int.parse(match.group(1)!);
  }
  return null;
}

/// Builds the Markdown summary table printed at the end of a run.
String renderReport(List<RunMeasurement> runs) {
  final buffer = StringBuffer();
  final runCount = runs.length;
  buffer.writeln(
    '## Startup measurement ($runCount run${runCount == 1 ? '' : 's'})',
  );
  buffer.writeln();

  final totalTimes = [
    for (final r in runs)
      if (r.totalTimeMs != null) r.totalTimeMs!,
  ];
  final totalMedian = median(totalTimes);
  if (totalMedian != null) {
    buffer.writeln(
      '**TotalTime** (app process, `am start -W`): '
      'median ${_minMax(totalTimes)}',
    );
    buffer.writeln();
  }

  // One bucket of samples per step, in first-seen order.
  final byStep = <String, List<StartupSample>>{};
  for (final run in runs) {
    for (final sample in run.samples) {
      byStep.putIfAbsent(sample.step, () => []).add(sample);
    }
  }

  buffer.writeln(
    '| step | runs | duration median (ms) | duration min–max (ms) '
    '| @main median (ms) | @main min–max (ms) |',
  );
  buffer.writeln('| --- | --- | --- | --- | --- | --- |');
  byStep.forEach((step, samples) {
    buffer.writeln(
      '| $step | ${samples.length} | ${median(_durations(samples)) ?? '—'} '
      '| ${_minMax(_durations(samples))} | '
      '${median(_elapsed(samples)) ?? '—'} | ${_minMax(_elapsed(samples))} |',
    );
  });
  return buffer.toString();
}

String _minMax(List<int> values) {
  if (values.isEmpty) return '—';
  return '${values.reduce(math.min)}..${values.reduce(math.max)}';
}

/// Parsed command-line options.
class MeasureOptions {
  const MeasureOptions({
    required this.runs,
    required this.package,
    required this.activity,
    required this.waitSeconds,
  });

  final int runs;
  final String package;
  final String activity;
  final int waitSeconds;
}

/// Exit codes.
const exitOk = 0;
const exitUsage = 1;
const exitNoAdb = 2;

const _usage =
    '''
Usage: dart run tool/measure_startup.dart [options]

Measures the app startup time on a connected Android device or emulator by
parsing the `[startup]` lines logged by StartupTrace (debug/profile builds).

Options:
  --runs N      Number of cold starts to measure (default: $runsDefault).
  --package P   Application id (default: $packageDefault).
  --activity A  Launcher activity (default: $activityDefault).
  --wait S      Seconds to wait after each start before dumping logcat
                (default: $waitSecondsDefault).
  --help        Show this help.

Exit codes:
  0  success
  1  invalid arguments
  2  adb missing or no device connected
''';

/// Parses [args], printing usage and exiting when `--help` or an invalid
/// argument is seen.
MeasureOptions parseOptions(List<String> args) {
  var runs = runsDefault;
  var package = packageDefault;
  var activity = activityDefault;
  var waitSeconds = waitSecondsDefault;
  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--help' || '-h':
        stdout.write(_usage);
        exit(exitOk);
      case '--runs':
        runs = _parseInt(args, ++i, '--runs');
      case '--package':
        package = _optionValue(args, ++i, '--package');
      case '--activity':
        activity = _optionValue(args, ++i, '--activity');
      case '--wait':
        waitSeconds = _parseInt(args, ++i, '--wait');
      default:
        stderr.writeln('Unknown argument: ${args[i]}\n');
        stderr.write(_usage);
        exit(exitUsage);
    }
  }
  if (runs <= 0) {
    stderr.writeln('--runs must be positive.\n');
    exit(exitUsage);
  }
  if (waitSeconds < 0) {
    stderr.writeln('--wait must not be negative.\n');
    exit(exitUsage);
  }
  return MeasureOptions(
    runs: runs,
    package: package,
    activity: activity,
    waitSeconds: waitSeconds,
  );
}

int _parseInt(List<String> args, int index, String name) {
  if (index >= args.length) {
    stderr.writeln('Missing value for $name.\n');
    exit(exitUsage);
  }
  final value = int.tryParse(args[index]);
  if (value == null) {
    stderr.writeln('Invalid value for $name: ${args[index]}\n');
    exit(exitUsage);
  }
  return value;
}

String _optionValue(List<String> args, int index, String name) {
  if (index >= args.length) {
    stderr.writeln('Missing value for $name.\n');
    exit(exitUsage);
  }
  return args[index];
}

/// Whether an Android device or emulator is currently connected to adb.
bool hasDevice() {
  final result = _runSync('adb', ['devices']);
  if (result.exitCode != 0) return false;
  return (result.stdout as String)
      .split('\n')
      .skip(1)
      .any((String line) => RegExp(r'^\S+\s+device$').hasMatch(line.trim()));
}

Future<void> main(List<String> args) async {
  final options = parseOptions(args);

  if (_runSync('adb', ['version']).exitCode != 0) {
    stderr.writeln(
      'adb was not found in PATH. Install the Android SDK platform-tools '
      '(https://developer.android.com/tools/adb) and retry.',
    );
    exit(exitNoAdb);
  }
  if (!hasDevice()) {
    stderr.writeln(
      'No device connected. Start an emulator or plug in a device and retry.',
    );
    exit(exitNoAdb);
  }

  final component = '${options.package}/${options.activity}';
  final measurements = <RunMeasurement>[];
  for (var run = 1; run <= options.runs; run++) {
    stdout.writeln('Run $run/${options.runs}: $component');
    _runSync('adb', ['shell', 'am', 'force-stop', options.package]);
    _runSync('adb', ['logcat', '-c']);
    final start = await Process.run('adb', [
      'shell',
      'am',
      'start',
      '-W',
      '-n',
      component,
    ]);
    final totalTime = parseTotalTime(start.stdout as String);
    await Future<void>.delayed(Duration(seconds: options.waitSeconds));
    final logcat = await Process.run('adb', ['logcat', '-d']);
    final samples = parseStartupLines((logcat.stdout as String).split('\n'));
    measurements.add(RunMeasurement(totalTimeMs: totalTime, samples: samples));
    stdout.writeln(
      '  totalTime: ${totalTime ?? '—'} ms, '
      '${samples.length} startup sample${samples.length == 1 ? '' : 's'}',
    );
  }

  stdout.writeln();
  stdout.write(renderReport(measurements));
}

ProcessResult _runSync(String executable, List<String> arguments) {
  try {
    return Process.runSync(executable, arguments);
  } on ProcessException {
    return ProcessResult(0, 127, '', 'not found');
  }
}

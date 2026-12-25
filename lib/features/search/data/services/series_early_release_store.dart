import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Owns the SharedPreferences keys that record how many days before their air
/// date a series' episodes count as available: one
/// `series_early_release_days_<tmdbId>` key (an int, the lead in days) per
/// series with the early-release setting on.
///
/// The lead is per-series state, so it is exported in `early_release.csv` (see
/// `lib/core/utils/export_import_serializer.dart`); the store is the single
/// place that touches its raw keys.
class SeriesEarlyReleaseStore {
  SeriesEarlyReleaseStore(this._prefs);

  /// Prefix of every early-release key, followed by the series TMDB id.
  static const String keyPrefix = 'series_early_release_days_';

  final SharedPreferences? _prefs;

  /// Days before their air date that episodes of [tmdbId] count as available,
  /// or 0 (no early release) when the series has no stored setting. A missing
  /// or non-positive stored value reads as 0.
  int get(int tmdbId) {
    final value = _prefs?.getInt('$keyPrefix$tmdbId');
    if (value == null || value <= 0) return 0;
    return value;
  }

  /// Sets the early-release lead of [tmdbId] to [leadDays] days; a value of 0
  /// or less removes the setting.
  Future<void> set(int tmdbId, int leadDays) async {
    if (leadDays <= 0) {
      await _prefs?.remove('$keyPrefix$tmdbId');
    } else {
      await _prefs?.setInt('$keyPrefix$tmdbId', leadDays);
    }
  }

  /// Every early-release lead currently stored, keyed by series id. Entries
  /// whose id cannot be parsed are skipped.
  Map<int, int> getAll() {
    final prefs = _prefs;
    if (prefs == null) return <int, int>{};
    final leads = <int, int>{};
    for (final key in prefs.getKeys()) {
      if (!key.startsWith(keyPrefix)) continue;
      final tmdbId = int.tryParse(key.substring(keyPrefix.length));
      if (tmdbId == null) continue;
      final raw = prefs.get(key);
      if (raw is! int || raw <= 0) continue;
      leads[tmdbId] = raw;
    }
    return leads;
  }

  /// Replaces or merges the stored leads with [leads], according to [mode]:
  ///
  /// - [ImportMode.replace] removes every stored key with the prefix, then
  ///   writes exactly the given entries;
  /// - [ImportMode.append] and [ImportMode.merge] keep the imported lead per
  ///   series when the file carries one, and the local lead otherwise.
  Future<void> replaceOrMerge(
    Map<int, int> leads, {
    required ImportMode mode,
  }) async {
    final prefs = _prefs;
    if (prefs == null) return;
    if (mode == ImportMode.replace) {
      for (final key
          in prefs
              .getKeys()
              .where((key) => key.startsWith(keyPrefix))
              .toList()) {
        await prefs.remove(key);
      }
      for (final entry in leads.entries) {
        await prefs.setInt('$keyPrefix${entry.key}', entry.value);
      }
      return;
    }

    final combined = getAll();
    for (final entry in leads.entries) {
      combined[entry.key] = entry.value;
    }
    for (final entry in combined.entries) {
      await prefs.setInt('$keyPrefix${entry.key}', entry.value);
    }
  }
}

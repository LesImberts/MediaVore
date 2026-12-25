import 'package:intl/intl.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/utils/formatters.dart';
import 'package:mediavore/features/achievements/domain/entities/achievement.dart';

/// Cumulative watch time with a unit that stays readable at any scale, in the
/// language of [l10n]: `16h 40m`, `166h`, `10 days`, `1 year`, `1.5 years`.
String formatWatchTime(AppLocalizations l10n, int minutes) {
  const day = 24 * 60;
  const year = 365 * day;
  if (minutes < day) {
    return minutes == 0 ? '0m' : Formatters.formatRuntime(minutes);
  }
  if (minutes < 10 * day) return '${minutes ~/ 60}h';
  if (minutes < year) return l10n.watchTimeDays(minutes ~/ day);
  final years = minutes / year;
  final whole = years.truncate();
  final isWhole = years == whole;
  final value = isWhole
      ? '$whole'
      : NumberFormat('0.#', l10n.localeName).format(years);
  // intl rounds the count before picking the plural form (1.5 would read as
  // 2). Keep the integer part, plus a fraction when there is one, so French
  // says "1,5 an" and English "1.5 years", as CLDR rules want.
  return l10n.watchTimeYears(isWhole ? whole : whole + 0.1, value);
}

/// Localized progress text of [achievement], e.g. `3/7 jours` for a streak or
/// `16h 40m / 10 jours` for a watch-time milestone.
///
/// Count-based achievements keep their neutral `current/target` label.
String achievementProgressText(Achievement achievement, AppLocalizations l10n) {
  final label = achievement.progressLabel;
  if (label == null || label.isEmpty) return '';
  switch (achievement.progressUnit) {
    case AchievementProgressUnit.watchMinutes:
      final current = achievement.progressCurrent;
      final target = achievement.progressTarget;
      if (current == null || target == null) return label;
      return '${formatWatchTime(l10n, current)} / '
          '${formatWatchTime(l10n, target)}';
    case AchievementProgressUnit.days:
      final current = achievement.progressCurrent;
      final target = achievement.progressTarget;
      if (current == null || target == null) return label;
      return l10n.achievementProgressDays(current, target);
    case AchievementProgressUnit.count:
      return label;
  }
}

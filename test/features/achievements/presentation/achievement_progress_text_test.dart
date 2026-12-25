import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/features/achievements/domain/entities/achievement.dart';
import 'package:mediavore/features/achievements/presentation/achievement_progress_text.dart';
import 'package:mediavore/l10n/generated/app_localizations_en.dart';
import 'package:mediavore/l10n/generated/app_localizations_fr.dart';

void main() {
  final en = AppLocalizationsEn();
  final fr = AppLocalizationsFr();

  group('formatWatchTime', () {
    test('should use hours and minutes below one day', () {
      expect(formatWatchTime(en, 0), '0m');
      expect(formatWatchTime(en, 1000), '16h 40m');
    });

    test('should use whole hours below ten days', () {
      expect(formatWatchTime(en, 6000), '100h');
      expect(formatWatchTime(en, 10000), '166h');
    });

    test('should use localized days below one year', () {
      expect(formatWatchTime(en, 14400), '10 days');
      expect(formatWatchTime(en, 60000), '41 days');
      expect(formatWatchTime(fr, 14400), '10 jours');
      expect(formatWatchTime(fr, 60000), '41 jours');
    });

    test('should use localized years from one year', () {
      expect(formatWatchTime(en, 525600), '1 year');
      expect(formatWatchTime(en, 525600 * 2), '2 years');
      expect(formatWatchTime(en, 525600 * 3 ~/ 2), '1.5 years');
      expect(formatWatchTime(fr, 525600), '1 an');
      expect(formatWatchTime(fr, 525600 * 2), '2 ans');
      expect(formatWatchTime(fr, 525600 * 3 ~/ 2), '1,5 an');
      expect(formatWatchTime(fr, 525600 * 5 ~/ 2), '2,5 ans');
      expect(formatWatchTime(en, 525600 * 5 ~/ 2), '2.5 years');
    });
  });

  group('achievementProgressText', () {
    const watchTime = Achievement(
      id: 'watch',
      title: 'Watch',
      description: 'D',
      iconPath: 'I',
      progressLabel: '1000/14400',
      progressUnit: AchievementProgressUnit.watchMinutes,
      progressCurrent: 1000,
      progressTarget: 14400,
    );
    const streak = Achievement(
      id: 'streak',
      title: 'Streak',
      description: 'D',
      iconPath: 'I',
      progressLabel: '3/7',
      progressUnit: AchievementProgressUnit.days,
      progressCurrent: 3,
      progressTarget: 7,
    );
    const count = Achievement(
      id: 'count',
      title: 'Count',
      description: 'D',
      iconPath: 'I',
      progressLabel: '2/10',
    );

    test('should localize watch-time progress', () {
      expect(achievementProgressText(watchTime, en), '16h 40m / 10 days');
      expect(achievementProgressText(watchTime, fr), '16h 40m / 10 jours');
    });

    test('should localize streak progress in days', () {
      expect(achievementProgressText(streak, en), '3/7 days');
      expect(achievementProgressText(streak, fr), '3/7 jours');
    });

    test(
      'should agree the day unit with the target, not the current count',
      () {
        const zeroOfSeven = Achievement(
          id: 'streak0',
          title: 'Streak',
          description: 'D',
          iconPath: 'I',
          progressLabel: '0/7',
          progressUnit: AchievementProgressUnit.days,
          progressCurrent: 0,
          progressTarget: 7,
        );
        expect(achievementProgressText(zeroOfSeven, fr), '0/7 jours');
        expect(achievementProgressText(zeroOfSeven, en), '0/7 days');
      },
    );

    test('should keep the neutral label for count-based progress', () {
      expect(achievementProgressText(count, en), '2/10');
      expect(achievementProgressText(count, fr), '2/10');
    });

    test('should return an empty string without a label', () {
      const noLabel = Achievement(
        id: 'nolabel',
        title: 'No label',
        description: 'D',
        iconPath: 'I',
        progressUnit: AchievementProgressUnit.watchMinutes,
      );
      expect(achievementProgressText(noLabel, en), '');
    });
  });
}

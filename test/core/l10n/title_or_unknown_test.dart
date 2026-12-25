import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/l10n/generated/app_localizations_en.dart';
import 'package:mediavore/l10n/generated/app_localizations_fr.dart';

void main() {
  final en = AppLocalizationsEn();
  final fr = AppLocalizationsFr();

  group('titleOrUnknown', () {
    test('should return the title unchanged when it is present', () {
      expect(titleOrUnknown('The Matrix', en), 'The Matrix');
    });

    test('should return the localized placeholder for a null title', () {
      expect(titleOrUnknown(null, en), en.commonUnknown);
      expect(titleOrUnknown(null, fr), fr.commonUnknown);
    });

    test('should return the localized placeholder for an empty title', () {
      expect(titleOrUnknown('', en), en.commonUnknown);
      expect(titleOrUnknown('', fr), fr.commonUnknown);
    });

    test('should return the localized placeholder for a blank title', () {
      expect(titleOrUnknown('   ', en), en.commonUnknown);
    });
  });
}

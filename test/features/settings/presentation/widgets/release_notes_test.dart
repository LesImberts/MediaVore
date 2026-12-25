import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/features/settings/presentation/widgets/release_notes.dart';

void main() {
  group('cleanReleaseNotes', () {
    test(
      'should strip the checksum block, comments and commit links from the v1.5.1 body',
      () {
        final body = File(
          'test/fixtures/release_notes/v1.5.1.md',
        ).readAsStringSync();

        final cleaned = cleanReleaseNotes(body);

        // The checksum block (marker comment included) is dropped as a whole,
        // and other HTML comments would render as literal text, so none survive.
        expect(cleaned, isNot(contains('<!--')));
        expect(cleaned, isNot(contains('mediavore-android-sha256')));
        expect(cleaned, isNot(contains('SHA-256')));
        // Commit-hash and compare links are noise for the user.
        expect(cleaned, isNot(contains('/commit/')));
        expect(cleaned, isNot(contains('/compare/')));
        // The user-facing changelog keeps its sections, issue links and title.
        expect(cleaned, contains('### Bug fixes'));
        expect(
          cleaned,
          contains('[#593](https://github.com/Zimberts/MediaVore/issues/593)'),
        );
        expect(cleaned, contains('## 1.5.1 (2026-12-21)'));
        // 2 blank lines between sections collapse into 1.
        expect(cleaned, contains('## 1.5.1 (2026-12-21)\n\n### Bug fixes'));
      },
    );

    test('should return an empty string for a checksum-only body', () {
      expect(
        cleanReleaseNotes(
          '<!-- mediavore-android-sha256 -->\n'
          '### Android APK\n\n'
          'SHA-256 (check with `sha256sum -c mediavore-v1.5.1.apk.sha256`):\n\n'
          '```\n'
          'df6ac26a07267b2b4e217a97c4b896399ef353d3dfef4f34211e00421b44d108 '
          'mediavore-v1.5.1.apk\n'
          '```',
        ),
        isEmpty,
      );
    });

    test('should return an empty string for an empty body', () {
      expect(cleanReleaseNotes(''), isEmpty);
      expect(cleanReleaseNotes('   \n\n  '), isEmpty);
    });

    test('should leave plain text unchanged', () {
      expect(
        cleanReleaseNotes('- Added in-app updates'),
        '- Added in-app updates',
      );
    });

    test('should keep both headings of a features + bug fixes body', () {
      final body = [
        '## Features',
        '',
        '* **search:** faster results',
        '',
        '### Bug fixes',
        '',
        '* **export:** readable filename',
      ].join('\n');

      final cleaned = cleanReleaseNotes(body);

      expect(cleaned, contains('## Features'));
      expect(cleaned, contains('### Bug fixes'));
      expect(cleaned, contains('faster results'));
    });
  });
}

/// Cleans the Markdown body of a GitHub release for the update dialog.
///
/// Release-please bodies are written for the GitHub releases page, not for an
/// in-app dialog: they carry a version heading that links to the tag compare,
/// one commit-hash link per bullet, and (on Android) a checksum block that the
/// app replaces by its own verification. This function drops all of that, keeps
/// PR/issue links, collapses runs of blank lines and trims the result. Returns
/// an empty string when nothing is left.
String cleanReleaseNotes(String body) {
  return body
      // The app verifies the SHA-256 itself: drop the checksum block written
      // by .github/workflows/release.yml, from its marker comment to the end.
      .replaceFirst(_checksumBlock, '')
      // Any other HTML comment (Markdown would render it as literal text).
      .replaceAll(_htmlComment, '')
      // ` ([ab780d9](https://…/commit/…))` links added by release-please.
      .replaceAll(_commitHashLink, '')
      // `## [1.5.1](https://…/compare/…) (2026-12-21)`: keep the tag, drop
      // the compare link.
      .replaceAllMapped(
        _versionHeading,
        (match) => '${match[1]} ${match[2]}${match[3] ?? ''}',
      )
      // 3+ newlines (2+ blank lines) become a single blank line.
      .replaceAll(_blankLineRun, '\n\n')
      .trim();
}

/// Everything from the checksum marker comment to the end of the body.
final RegExp _checksumBlock = RegExp(
  r'<!--[^>]*mediavore-android-sha256[^>]*-->.*',
  dotAll: true,
);

/// A stray HTML comment.
final RegExp _htmlComment = RegExp(r'<!--.*?-->', dotAll: true);

/// ` ([abc1234](https://…/commit/…))`: 7-40 hex chars in the link text, and
/// the link pointing at `/commit/`.
final RegExp _commitHashLink = RegExp(
  r'\s*\(\[[0-9a-f]{7,40}\]\([^)]*/commit/[^)]*\)\)',
  caseSensitive: false,
);

/// A heading whose link points at `/compare/`, e.g. the version heading.
final RegExp _versionHeading = RegExp(
  r'^(#{1,6}) \[([^\]]+)\]\([^)]*/compare/[^)]*\)(.*)$',
  multiLine: true,
);

/// A run of 3+ newlines.
final RegExp _blankLineRun = RegExp(r'\n{3,}');

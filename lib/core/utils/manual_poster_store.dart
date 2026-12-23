import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Stores the images picked for manual media under
/// `<app documents>/manual_posters/` and keeps their paths portable.
///
/// Paths are persisted relative to the documents directory
/// (`manual_posters/poster_<ms>.jpg`): on iOS the absolute path of the app
/// container changes on every update or reinstall, so an absolute path would
/// stop resolving.
class ManualPosterStore {
  ManualPosterStore._();

  static const dirName = 'manual_posters';

  static String? _docsDir;

  /// Caches the documents directory so [resolve] can stay synchronous.
  /// Best-effort: without it, [resolve] returns relative paths unchanged.
  ///
  /// [documentsPath] skips the platform query for callers (the bootstrap) that
  /// already resolved it.
  static Future<void> init({String? documentsPath}) async {
    try {
      _docsDir =
          documentsPath ?? (await getApplicationDocumentsDirectory()).path;
    } catch (e) {
      debugPrint('ManualPosterStore: documents directory unavailable: $e');
    }
  }

  @visibleForTesting
  static set docsDirForTesting(String? path) => _docsDir = path;

  /// The part of [stored] starting at `manual_posters/`, or null when [stored]
  /// is not a file this store manages. Accepts the legacy absolute form too.
  static String? _relative(String? stored) {
    if (stored == null) return null;
    final normalized = stored.trim().replaceAll(r'\', '/');
    if (normalized.startsWith('$dirName/')) return normalized;
    final index = normalized.indexOf('/$dirName/');
    return index == -1 ? null : normalized.substring(index + 1);
  }

  /// Whether [stored] points to a file in `manual_posters/`.
  static bool isManaged(String? stored) => _relative(stored) != null;

  /// Absolute file path for a stored poster path.
  ///
  /// Managed paths are re-anchored on the current documents directory; any
  /// other path (`file://` URI, foreign absolute path) is returned as a plain
  /// file path.
  static String resolve(String stored) {
    final trimmed = stored.trim();
    final relative = _relative(trimmed);
    final docs = _docsDir;
    if (relative != null && docs != null) {
      return [docs, ...relative.split('/')].join(Platform.pathSeparator);
    }
    return trimmed.startsWith('file://')
        ? Uri.parse(trimmed).toFilePath()
        : trimmed;
  }

  /// Copies [sourcePath] into `manual_posters/` and returns the relative path
  /// to persist.
  static Future<String> importPicked(String sourcePath) async {
    if (_docsDir == null) await init();
    final docs = _docsDir;
    if (docs == null) {
      throw const FileSystemException('Documents directory unavailable');
    }
    final dir = Directory('$docs${Platform.pathSeparator}$dirName');
    if (!await dir.exists()) await dir.create(recursive: true);
    final fileName = sourcePath.split(RegExp(r'[/\\]')).last;
    final dotIndex = fileName.lastIndexOf('.');
    final ext = dotIndex > 0 ? fileName.substring(dotIndex) : '';
    final relative =
        '$dirName/poster_${DateTime.now().microsecondsSinceEpoch}$ext';
    await File(sourcePath).copy(resolve(relative));
    return relative;
  }

  /// Deletes [stored] when it is a managed file. Best-effort.
  static Future<void> deleteIfManaged(String? stored) async {
    if (stored == null || !isManaged(stored)) return;
    try {
      final file = File(resolve(stored));
      if (await file.exists()) await file.delete();
    } catch (e) {
      debugPrint('ManualPosterStore: could not delete $stored: $e');
    }
  }
}

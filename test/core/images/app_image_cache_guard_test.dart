import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the "one image cache" invariant: every `CachedNetworkImage` /
/// `CachedNetworkImageProvider` relies on
/// `CachedNetworkImageProvider.defaultCacheManager`, replaced once at startup
/// by `configureImageCache()` in `lib/core/images/app_image_cache.dart`. A
/// call site that passes its own `cacheManager` or instantiates a
/// `DefaultCacheManager` would bypass the 3000-file / 365-day policy of
/// `AppImageCacheManager`.
void main() {
  group('image cache usage in lib', () {
    test(
      'should only instantiate DefaultCacheManager in app_image_cache.dart',
      () {
        final offenders = _libDartFiles().where((file) {
          if (file.path == _appImageCache) return false;
          return _instantiation.hasMatch(_sourceOf(file));
        });

        expect(offenders.map((f) => f.path), isEmpty);
      },
    );

    test('should not pass a cacheManager argument to any image widget', () {
      final offenders = _libDartFiles().where(
        (file) => _cacheManagerArg.hasMatch(_sourceOf(file)),
      );

      expect(offenders.map((f) => f.path), isEmpty);
    });

    test(
      'should only replace the shared cache manager in app_image_cache.dart',
      () {
        final offenders = _libDartFiles().where((file) {
          if (file.path == _appImageCache) return false;
          return _sharedCacheWrite.hasMatch(_sourceOf(file));
        });

        expect(offenders.map((f) => f.path), isEmpty);
      },
    );
  });
}

const String _appImageCache = 'lib/core/images/app_image_cache.dart';

/// `DefaultCacheManager()` — an instantiation, never the
/// `DefaultCacheManager.key` constant used to reuse the existing database.
final RegExp _instantiation = RegExp(r'DefaultCacheManager\(\s*\)');

final RegExp _cacheManagerArg = RegExp(r'\bcacheManager\s*:');

final RegExp _sharedCacheWrite = RegExp(r'defaultCacheManager\s*=');

String _sourceOf(File file) => file.readAsStringSync();

Iterable<File> _libDartFiles() => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where((file) => file.path.endsWith('.dart'));

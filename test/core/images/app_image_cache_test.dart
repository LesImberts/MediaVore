import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/images/app_image_cache.dart';

import '../../helpers/fake_image_cache.dart';

/// Runs [body] in a zone that swallows the async errors a real cache manager
/// raises in tests: constructing one opens the sqflite / path_provider
/// platform channels, which do not exist under `flutter test`. The first
/// touch of `CachedNetworkImageProvider.defaultCacheManager` also builds the
/// default manager through its static initializer, with the same effect.
Future<void> _guarded(Future<void> Function() body) =>
    runZonedGuarded(body, (Object error, StackTrace stack) {})!;

void main() {
  late Directory scratch;
  late FakeImageService service;

  setUp(() {
    scratch = Directory.systemTemp.createTempSync('app_image_cache_test');
    service = FakeImageService();
  });

  tearDown(() async {
    // Never read the getter first: it is left alone by writing the fake.
    await _guarded(() async {
      CachedNetworkImageProvider.defaultCacheManager = fakeImageCacheManager(
        service,
        scratch,
      );
    });
    scratch.deleteSync(recursive: true);
  });

  group('AppImageCacheManager config', () {
    test('should keep 3000 files before eviction', () {
      expect(AppImageCacheManager.maxObjects, 3000);
    });

    test('should keep cached files valid for 365 days', () {
      expect(AppImageCacheManager.stalePeriod, const Duration(days: 365));
    });

    test(
      'should reuse the DefaultCacheManager key to keep existing files',
      () async {
        CacheManager? manager;
        await _guarded(() async {
          manager = AppImageCacheManager();
          // Let any open() error from the missing platform channels surface in
          // the guarded zone instead of the test zone.
          await Future<void>.delayed(Duration.zero);
        });
        expect(manager!.store.storeKey, DefaultCacheManager.key);
        expect(DefaultCacheManager.key, 'libCachedImageData');
      },
    );
  });

  group('AppImageCacheManager instance', () {
    test('should be a singleton', () async {
      CacheManager? first;
      CacheManager? second;
      await _guarded(() async {
        first = AppImageCacheManager();
        second = AppImageCacheManager();
        await Future<void>.delayed(Duration.zero);
      });
      expect(identical(first, second), isTrue);
    });
  });

  group('configureImageCache', () {
    test('should install the app cache as the shared image cache', () async {
      await _guarded(() async {
        configureImageCache();
        await Future<void>.delayed(Duration.zero);
      });
      expect(
        CachedNetworkImageProvider.defaultCacheManager,
        isA<AppImageCacheManager>(),
      );
    });
  });

  group('LongLivedFileService', () {
    test('should forward the url and headers to the inner service', () async {
      final response = _FakeResponse();
      var calls = 0;
      final inner = _FakeInnerService((url, headers) {
        expect(url, 'https://image.tmdb.org/t/p/w185/dune.jpg');
        expect(headers, {'Accept': 'image/*'});
        calls++;
        return response;
      });

      await LongLivedFileService(inner: inner).get(
        'https://image.tmdb.org/t/p/w185/dune.jpg',
        headers: const {'Accept': 'image/*'},
      );

      expect(calls, 1);
    });

    test('should keep a response valid for a year from the download', () async {
      final before = DateTime.now().add(const Duration(days: 364));
      final response = await LongLivedFileService(
        inner: _FakeInnerService((url, headers) => _FakeResponse()),
      ).get('https://image.tmdb.org/t/p/w185/dune.jpg');

      expect(response.validTill.isAfter(before), isTrue);
      expect(
        response.validTill.isBefore(
          DateTime.now().add(const Duration(days: 366)),
        ),
        isTrue,
      );
    });

    test(
      'should return the inner response unchanged for a non-TMDB URL',
      () async {
        final innerResponse = _FakeResponse();
        final response = await LongLivedFileService(
          inner: _FakeInnerService((url, headers) => innerResponse),
        ).get('https://covers.openlibrary.org/b/id/1-L.jpg');

        expect(identical(response, innerResponse), isTrue);
        expect(response.validTill, innerResponse.validTill);
      },
    );

    test(
      'should delegate content, length, status, etag and extension',
      () async {
        final innerResponse = _FakeResponse();
        final response = await LongLivedFileService(
          inner: _FakeInnerService((url, headers) => innerResponse),
        ).get('https://image.tmdb.org/t/p/w185/dune.jpg');

        expect(response.content, same(innerResponse.content));
        expect(response.contentLength, innerResponse.contentLength);
        expect(response.statusCode, innerResponse.statusCode);
        expect(response.eTag, innerResponse.eTag);
        expect(response.fileExtension, innerResponse.fileExtension);
      },
    );
  });
}

class _FakeInnerService extends FileService {
  _FakeInnerService(this.onGet);

  final FileServiceResponse Function(String url, Map<String, String>? headers)
  onGet;

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    return onGet(url, headers);
  }
}

class _FakeResponse implements FileServiceResponse {
  @override
  Stream<List<int>> get content => const Stream.empty();

  @override
  int? get contentLength => 42;

  @override
  int get statusCode => 200;

  @override
  DateTime get validTill => DateTime(2026);

  @override
  String? get eTag => 'etag-1';

  @override
  String get fileExtension => '.jpg';
}

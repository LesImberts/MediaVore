import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// The one image cache of the app: keeps posters on disk between launches.
///
/// Every `CachedNetworkImage` / `CachedNetworkImageProvider` is built without a
/// `cacheManager` argument, so they all use
/// [CachedNetworkImageProvider.defaultCacheManager]. By default that is
/// flutter_cache_manager's [DefaultCacheManager]: 200 files, stale after 30
/// days. A poster exists in several sizes (w92, w185, w342, w500, w780) and
/// Discover, the swipe stack, the cast and the lists add many more, so Home
/// posters were evicted between launches and downloaded again.
///
/// This manager raises the bar to [maxObjects] files valid for [stalePeriod].
/// [configureImageCache] installs it once at startup, so no call site needs a
/// `cacheManager` argument (a guard test enforces that).
class AppImageCacheManager extends CacheManager with ImageCacheManager {
  /// Files kept before the least recently used ones are evicted.
  static const int maxObjects = 3000;

  /// A cached file stays valid without revalidation.
  static const Duration stalePeriod = Duration(days: 365);

  static final AppImageCacheManager _instance = AppImageCacheManager._();

  factory AppImageCacheManager() => _instance;

  /// Same key as [DefaultCacheManager.key] (`libCachedImageData`), so the
  /// files users already have are kept (same database and folder). This is
  /// safe because nothing else instantiates a [DefaultCacheManager] once the
  /// default is replaced: no call site bypasses this manager.
  AppImageCacheManager._()
    : super(
        Config(
          DefaultCacheManager.key,
          maxNrOfCacheObjects: maxObjects,
          stalePeriod: stalePeriod,
          fileService: LongLivedFileService(),
        ),
      );
}

/// [FileService] whose responses stay valid for
/// [AppImageCacheManager.stalePeriod].
///
/// TMDB poster paths (`/<hash>.jpg`) are content-addressed: the bytes of a
/// URL never change, so a file can be trusted for a year without asking the
/// network again. The content itself is downloaded by the wrapped inner
/// [FileService]; everything else is delegated to its response.
class LongLivedFileService extends FileService {
  LongLivedFileService({FileService? inner})
    : _inner = inner ?? HttpFileService();

  final FileService _inner;

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    final response = await _inner.get(url, headers: headers);
    return _LongLivedResponse(response);
  }
}

/// Response of [LongLivedFileService]: a year of validity, with the bytes and
/// the headers of the wrapped [FileServiceResponse].
class _LongLivedResponse implements FileServiceResponse {
  _LongLivedResponse(this.inner);

  final FileServiceResponse inner;

  @override
  Stream<List<int>> get content => inner.content;

  @override
  int? get contentLength => inner.contentLength;

  @override
  int get statusCode => inner.statusCode;

  @override
  DateTime get validTill =>
      DateTime.now().add(AppImageCacheManager.stalePeriod);

  @override
  String? get eTag => inner.eTag;

  @override
  String get fileExtension => inner.fileExtension;
}

/// Makes every `CachedNetworkImage` / `CachedNetworkImageProvider` (including
/// the swiper_page prefetch) use [AppImageCacheManager], without touching each
/// call site.
///
/// Called from `main()` right after `WidgetsFlutterBinding.ensureInitialized()`:
/// tests install their fake cache before `bootstrapServices` and must not be
/// overwritten.
void configureImageCache() {
  CachedNetworkImageProvider.defaultCacheManager = AppImageCacheManager();
}

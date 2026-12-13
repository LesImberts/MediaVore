// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// InjectableConfigGenerator
// **************************************************************************

// ignore_for_file: type=lint
// coverage:ignore-file

// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:dio/dio.dart' as _i361;
import 'package:flutter_secure_storage/flutter_secure_storage.dart' as _i558;
import 'package:get_it/get_it.dart' as _i174;
import 'package:injectable/injectable.dart' as _i526;
import 'package:isar_community/isar.dart' as _i214;
import 'package:shared_preferences/shared_preferences.dart' as _i460;

import '../../features/achievements/data/datasources/achievement_media_source.dart'
    as _i248;
import '../../features/achievements/data/datasources/export_log.dart' as _i1038;
import '../../features/achievements/data/repositories/achievement_repository_impl.dart'
    as _i445;
import '../../features/achievements/domain/repositories/achievement_repository.dart'
    as _i282;
import '../../features/achievements/presentation/providers/achievement_provider.dart'
    as _i393;
import '../../features/books/data/datasources/adaptation_cache.dart' as _i201;
import '../../features/books/data/datasources/book_link_resolver.dart' as _i98;
import '../../features/books/data/datasources/book_local_data_source.dart'
    as _i120;
import '../../features/books/data/datasources/book_remote_data_source.dart'
    as _i906;
import '../../features/books/data/datasources/google_books_data_source.dart'
    as _i1073;
import '../../features/books/data/datasources/wikidata_data_source.dart'
    as _i305;
import '../../features/books/data/repositories/adaptation_repository_impl.dart'
    as _i54;
import '../../features/books/data/repositories/book_library_repository_impl.dart'
    as _i748;
import '../../features/books/data/repositories/book_repository_impl.dart'
    as _i661;
import '../../features/books/domain/repositories/adaptation_repository.dart'
    as _i901;
import '../../features/books/domain/repositories/book_library_repository.dart'
    as _i109;
import '../../features/books/domain/repositories/book_repository.dart' as _i674;
import '../../features/books/domain/services/mixed_saga_resolver.dart' as _i601;
import '../../features/media_details/data/datasources/manual_media_local_data_source.dart'
    as _i642;
import '../../features/media_details/data/datasources/media_list_local_data_source.dart'
    as _i801;
import '../../features/media_details/data/datasources/video_link_resolver.dart'
    as _i321;
import '../../features/search/data/datasources/media_remote_data_source.dart'
    as _i763;
import '../../features/search/data/repositories/media_repository_impl.dart'
    as _i922;
import '../../features/search/domain/repositories/media_repository.dart'
    as _i386;
import '../cache/cache_warmup_policy.dart' as _i356;
import '../cache/media_cache.dart' as _i384;
import '../database/app_database.dart' as _i982;
import '../l10n/locale_service.dart' as _i903;
import '../security/google_books_key_store.dart' as _i608;
import '../security/tmdb_credential_store.dart' as _i1033;
import '../services/app_update_service.dart' as _i379;
import 'asset_definitions_loader.dart' as _i719;
import 'definitions_loader.dart' as _i216;
import 'injection.dart' as _i464;

// initializes the registration of main-scope dependencies inside of GetIt
Future<_i174.GetIt> init(
  _i174.GetIt getIt, {
  String? environment,
  _i526.EnvironmentFilter? environmentFilter,
}) async {
  final gh = _i526.GetItHelper(getIt, environment, environmentFilter);
  final registerModule = _$RegisterModule();
  final databaseModule = _$DatabaseModule();
  await gh.factoryAsync<_i460.SharedPreferences>(
    () => registerModule.sharedPreferences,
    preResolve: true,
  );
  await gh.singletonAsync<_i214.Isar>(
    () => databaseModule.isar,
    preResolve: true,
  );
  gh.singleton<_i361.Dio>(() => registerModule.dio);
  gh.singleton<bool>(() => registerModule.autoInit);
  gh.singleton<_i558.FlutterSecureStorage>(() => registerModule.secureStorage);
  gh.lazySingleton<_i384.MediaCache>(() => _i384.MediaCache(gh<_i214.Isar>()));
  gh.lazySingleton<_i120.BookLocalDataSource>(
    () => _i120.BookLocalDataSource(gh<_i214.Isar>()),
  );
  gh.lazySingleton<_i801.MediaListLocalDataSource>(
    () => _i801.MediaListLocalDataSource(gh<_i214.Isar>()),
  );
  gh.singleton<_i361.Dio>(
    () => registerModule.wikidataDio,
    instanceName: 'wikidata',
  );
  gh.singleton<_i361.Dio>(
    () => registerModule.videoLinkDio,
    instanceName: 'video-link',
  );
  gh.lazySingleton<_i216.DefinitionsLoader>(
    () => _i719.AssetDefinitionsLoader(),
  );
  await gh.singletonAsync<_i1033.TmdbCredentialStore>(
    () => registerModule.tmdbCredentialStore(
      gh<_i558.FlutterSecureStorage>(),
      gh<_i460.SharedPreferences>(),
    ),
    preResolve: true,
  );
  gh.lazySingleton<_i248.AchievementMediaSource>(
    () => _i248.CachedAchievementMediaSource(
      gh<_i384.MediaCache>(),
      gh<_i642.ManualMediaLocalDataSource>(),
    ),
  );
  gh.singleton<_i361.Dio>(
    () => registerModule.githubDio,
    instanceName: 'github',
  );
  gh.lazySingleton<_i906.BookRemoteDataSource>(
    () => _i906.BookRemoteDataSource(gh<_i361.Dio>()),
  );
  gh.lazySingleton<_i109.BookLibraryRepository>(
    () => _i748.BookLibraryRepositoryImpl(gh<_i214.Isar>()),
  );
  gh.lazySingleton<_i321.VideoLinkResolver>(
    () => _i321.VideoLinkResolver(gh<_i361.Dio>(instanceName: 'video-link')),
  );
  gh.lazySingleton<_i1038.ExportLog>(
    () => _i1038.PrefsExportLog(gh<_i460.SharedPreferences>()),
  );
  gh.lazySingleton<_i305.WikidataDataSource>(
    () => _i305.WikidataDataSource(gh<_i361.Dio>(instanceName: 'wikidata')),
  );
  gh.lazySingleton<_i379.AppUpdateService>(
    () => _i379.AppUpdateService(gh<_i361.Dio>(instanceName: 'github')),
  );
  await gh.singletonAsync<_i608.GoogleBooksKeyStore>(
    () => registerModule.googleBooksKeyStore(gh<_i558.FlutterSecureStorage>()),
    preResolve: true,
  );
  gh.lazySingleton<_i356.CacheWarmupPolicy>(
    () => _i356.CacheWarmupPolicy(gh<_i460.SharedPreferences>()),
  );
  gh.lazySingleton<_i903.LocaleService>(
    () => _i903.LocaleService(gh<_i460.SharedPreferences>()),
  );
  gh.lazySingleton<_i201.AdaptationCache>(
    () => _i201.AdaptationCache(gh<_i460.SharedPreferences>()),
  );
  gh.lazySingleton<_i642.ManualMediaLocalDataSource>(
    () => _i642.ManualMediaLocalDataSource(
      gh<_i214.Isar>(),
      gh<_i460.SharedPreferences>(),
    ),
  );
  gh.lazySingleton<_i282.AchievementRepository>(
    () => _i445.AchievementRepositoryImpl(
      gh<_i214.Isar>(),
      gh<_i801.MediaListLocalDataSource>(),
      definitionsLoader: gh<_i216.DefinitionsLoader>(),
      mediaSource: gh<_i248.AchievementMediaSource>(),
      exportLog: gh<_i1038.ExportLog>(),
      prefs: gh<_i460.SharedPreferences>(),
      bookSource: gh<_i120.BookLocalDataSource>(),
    ),
  );
  gh.lazySingleton<_i763.MediaRemoteDataSource>(
    () => _i763.MediaRemoteDataSource(
      dio: gh<_i361.Dio>(),
      credentials: gh<_i1033.TmdbCredentialStore>(),
      locale: gh<_i903.LocaleService>(),
    ),
  );
  gh.lazySingleton<_i393.AchievementProvider>(
    () => _i393.AchievementProvider(gh<_i282.AchievementRepository>()),
  );
  gh.lazySingleton<_i1073.GoogleBooksDataSource>(
    () => _i1073.GoogleBooksDataSource(
      dio: gh<_i361.Dio>(),
      keyStore: gh<_i608.GoogleBooksKeyStore>(),
    ),
  );
  gh.lazySingleton<_i674.BookRepository>(
    () => _i661.BookRepositoryImpl(
      remoteDataSource: gh<_i906.BookRemoteDataSource>(),
      googleBooksDataSource: gh<_i1073.GoogleBooksDataSource>(),
    ),
  );
  gh.lazySingleton<_i98.BookLinkResolver>(
    () => _i98.BookLinkResolver(
      gh<_i361.Dio>(instanceName: 'video-link'),
      gh<_i674.BookRepository>(),
    ),
  );
  gh.lazySingleton<_i901.AdaptationRepository>(
    () => _i54.AdaptationRepositoryImpl(
      wikidataDataSource: gh<_i305.WikidataDataSource>(),
      cache: gh<_i201.AdaptationCache>(),
      libraryRepository: gh<_i109.BookLibraryRepository>(),
      localeService: gh<_i903.LocaleService>(),
    ),
  );
  gh.lazySingleton<_i386.MediaRepository>(
    () => _i922.MediaRepositoryImpl(
      remoteDataSource: gh<_i763.MediaRemoteDataSource>(),
      localDataSource: gh<_i801.MediaListLocalDataSource>(),
      cache: gh<_i384.MediaCache>(),
      manualMediaDataSource: gh<_i642.ManualMediaLocalDataSource>(),
      bookDataSource: gh<_i120.BookLocalDataSource>(),
      warmupPolicy: gh<_i356.CacheWarmupPolicy>(),
      localeService: gh<_i903.LocaleService>(),
      credentialStore: gh<_i1033.TmdbCredentialStore>(),
      prefs: gh<_i460.SharedPreferences>(),
      autoInit: gh<bool>(),
    ),
  );
  gh.lazySingleton<_i601.MixedSagaResolver>(
    () => _i601.MixedSagaResolver(
      libraryRepository: gh<_i109.BookLibraryRepository>(),
      adaptationRepository: gh<_i901.AdaptationRepository>(),
      mediaRepository: gh<_i386.MediaRepository>(),
    ),
  );
  return getIt;
}

class _$RegisterModule extends _i464.RegisterModule {}

class _$DatabaseModule extends _i982.DatabaseModule {}

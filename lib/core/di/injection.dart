import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get_it/get_it.dart';
import 'package:injectable/injectable.dart';
import 'package:mediavore/core/network/tmdb_dio.dart';
import 'package:mediavore/core/network/wikidata_dio.dart';
import 'package:mediavore/core/security/google_books_key_store.dart';
import 'package:mediavore/core/security/tmdb_credential_store.dart';
import 'package:mediavore/core/services/app_update_service.dart';
import 'package:mediavore/core/utils/startup_trace.dart';
import 'package:mediavore/features/media_details/data/datasources/video_link_resolver.dart';
import 'package:shared_preferences/shared_preferences.dart';

final GetIt locator = GetIt.instance;

@InjectableInit(preferRelativeImports: true, asExtension: false)
void configureDependencies() {}

@module
abstract class RegisterModule {
  @singleton
  Dio get dio => createTmdbDio();
  @singleton
  @Named(githubDioName)
  Dio get githubDio => createGitHubDio();
  @singleton
  @Named(wikidataDioName)
  Dio get wikidataDio => createWikidataDio();
  @singleton
  @Named(videoLinkDioName)
  Dio get videoLinkDio => createVideoLinkDio();
  @singleton
  bool get autoInit => true;

  @preResolve
  Future<SharedPreferences> get sharedPreferences =>
      StartupTrace.instance.span('prefs', SharedPreferences.getInstance);

  @singleton
  FlutterSecureStorage get secureStorage => const FlutterSecureStorage();

  @preResolve
  @singleton
  Future<TmdbCredentialStore> tmdbCredentialStore(
    FlutterSecureStorage secureStorage,
    SharedPreferences prefs,
  ) => StartupTrace.instance.span(
    'tmdb_store',
    () => TmdbCredentialStore.load(secureStorage: secureStorage, prefs: prefs),
  );

  @preResolve
  @singleton
  Future<GoogleBooksKeyStore> googleBooksKeyStore(
    FlutterSecureStorage secureStorage,
  ) => StartupTrace.instance.span(
    'books_store',
    () => GoogleBooksKeyStore.load(secureStorage: secureStorage),
  );
}

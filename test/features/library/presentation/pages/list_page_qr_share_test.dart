import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/widgets/app_message.dart';
import 'package:mediavore/features/library/presentation/pages/list_page.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mediavore/features/settings/presentation/providers/settings_provider.dart';
import 'package:mediavore/l10n/generated/app_localizations.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';

import '../../../../helpers/mocks.dart';

/// Path provider rooted in a disposable directory: the QR PNG is written there.
class _TempPathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _TempPathProvider(this.path);

  final String path;

  @override
  Future<String?> getTemporaryPath() async => path;
}

void main() {
  late MockMediaRepository mockRepo;
  late MockSharedPreferences mockPrefs;
  late SearchProvider searchProvider;
  late SettingsProvider settingsProvider;
  late Directory tmp;
  final shareCalls = <MethodCall>[];

  setUpAll(() {
    registerFallbackValue(MediaType.movie);
    registerFallbackValue(
      const MediaItem(id: 0, title: '', overview: '', releaseDate: ''),
    );
  });

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('p629_qr_');
    addTearDown(() => tmp.deleteSync(recursive: true));

    final originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TempPathProvider(tmp.path);
    addTearDown(() => PathProviderPlatform.instance = originalPathProvider);

    shareCalls.clear();
    testerBinding().defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/share'),
      (call) async {
        shareCalls.add(call);
        return 'ok';
      },
    );
    addTearDown(() {
      testerBinding().defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/share'),
        null,
      );
    });

    mockRepo = MockMediaRepository();
    mockPrefs = MockSharedPreferences();
    when(() => mockPrefs.getString(any())).thenReturn(null);
    when(() => mockPrefs.getInt(any())).thenReturn(null);
    when(() => mockPrefs.getBool(any())).thenReturn(null);
    when(() => mockPrefs.getDouble(any())).thenReturn(null);
    when(() => mockPrefs.getStringList(any())).thenReturn(null);
    when(() => mockPrefs.setString(any(), any())).thenAnswer((_) async => true);
    when(() => mockPrefs.setInt(any(), any())).thenAnswer((_) async => true);
    when(() => mockPrefs.setBool(any(), any())).thenAnswer((_) async => true);
    when(() => mockPrefs.setDouble(any(), any())).thenAnswer((_) async => true);

    when(() => mockRepo.getAllListNames()).thenAnswer((_) async => []);
    when(() => mockRepo.getWatchlistEntries()).thenAnswer((_) async => []);
    when(() => mockRepo.getLikedEntries()).thenAnswer((_) async => []);
    when(() => mockRepo.getSeenItems()).thenAnswer((_) async => []);
    when(() => mockRepo.getListEntries(any())).thenAnswer((_) async => []);
    when(
      () => mockRepo.getListPreviews(any(), limit: any(named: 'limit')),
    ).thenAnswer((_) async => []);
    when(() => mockRepo.getCacheSize()).thenAnswer((_) async => 0);
    when(() => mockRepo.getSeenDbSize()).thenAnswer((_) async => 0);
    when(() => mockRepo.getNotifiedItems()).thenAnswer((_) async => []);
    when(
      () => mockRepo.watchNotifiedItems(),
    ).thenAnswer((_) => const Stream.empty());

    searchProvider = SearchProvider(mockRepo);
    settingsProvider = SettingsProvider(mockPrefs, FakeTmdbCredentialStore());
  });

  Widget buildTestWidget({required String initialList}) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SearchProvider>.value(value: searchProvider),
        ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('fr'),
        theme: AppPalette.paper.toThemeData(),
        home: AppMessageHost(
          child: Scaffold(body: ListPage(initialList: initialList)),
        ),
      ),
    );
  }

  testWidgets(
    'sharing the QR code writes a sanitized file name and shares it',
    (tester) async {
      // A `/` in the list name must not become a sub-directory: the QR PNG
      // file name is sanitized like the history file name (#629).
      await tester.pumpWidget(buildTestWidget(initialList: 'Face/Off'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('lists_more_actions')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Partager la liste'));
      await tester.pumpAndSettle();

      // The RepaintBoundary is rasterized to a real PNG; run it outside the
      // fake-async zone of the test.
      await tester.runAsync(() async {
        await tester.tap(find.text("Partager l'image du QR code"));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(shareCalls, hasLength(1));
      final files = (shareCalls.single.arguments as Map)['paths'] as List;
      expect(files, hasLength(1));
      expect(files.single, endsWith('mediavore_qr_Face_Off.png'));
      final written = File('${tmp.path}/mediavore_qr_Face_Off.png');
      expect(written.existsSync(), isTrue);
      expect(written.lengthSync(), greaterThan(0));
    },
  );
}

TestWidgetsFlutterBinding testerBinding() {
  return TestWidgetsFlutterBinding.ensureInitialized();
}

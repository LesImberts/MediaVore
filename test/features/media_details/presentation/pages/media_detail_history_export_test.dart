import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/di/injection.dart';
import 'package:mediavore/core/domain/entities/media_details.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/domain/entities/seen_item.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/widgets/app_message.dart';
import 'package:mediavore/features/media_details/presentation/pages/media_detail_page.dart';
import 'package:mediavore/features/media_details/presentation/widgets/detail/media_detail_header.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mediavore/features/settings/presentation/providers/settings_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';

import '../../../../helpers/fake_file_picker.dart';
import '../../../../helpers/mocks.dart';

/// Path provider rooted in a disposable directory, so the history file write
/// lands in a real temp folder.
class _TempPathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _TempPathProvider(this.path);

  final String path;

  @override
  Future<String?> getTemporaryPath() async => path;
}

/// Picker whose [saveFile] returns only after the bottom sheet closed ("the
/// user is in the system dialog"), then reports the file as saved.
class _SlowPicker extends FakeFilePickerPlatform {
  final done = Completer<void>();

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    List<String>? allowedExtensions,
    void Function(FilePickerStatus)? onFileSaving,
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    savedFileName = fileName;
    await done.future;
    return Uri.file(fileName);
  }
}

/// Picker whose [saveFile] fails only once the sheet has closed: the page
/// must report the failure on its own context, not the sheet's.
class _FailingPicker extends FakeFilePickerPlatform {
  final done = Completer<void>();

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    List<String>? allowedExtensions,
    void Function(FilePickerStatus)? onFileSaving,
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    savedFileName = fileName;
    await done.future;
    throw Exception('disk full');
  }
}

void main() {
  // A `/` makes the raw title an invalid file name ("Face/Off" otherwise
  // becomes a sub-folder), #629.
  const film = MediaItem(
    id: 1,
    title: 'Face/Off',
    releaseDate: '1997-06-27',
    overview: 'x',
  );

  late MockMediaRepository repo;
  late Directory tmp;
  late SettingsProvider settings;
  final shareCalls = <MethodCall>[];

  setUpAll(() {
    registerFallbackValue(MediaType.movie);
    registerFallbackValue(FakeMediaItem());
  });

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('p629_');
    addTearDown(() => tmp.deleteSync(recursive: true));

    final originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TempPathProvider(tmp.path);
    addTearDown(() => PathProviderPlatform.instance = originalPathProvider);

    final originalFilePicker = FilePickerPlatform.instance;
    addTearDown(() => FilePickerPlatform.instance = originalFilePicker);

    repo = MockMediaRepository();
    final prefs = MockSharedPreferences();
    when(() => prefs.getInt(any())).thenReturn(null);
    when(() => prefs.getDouble(any())).thenReturn(null);
    when(() => prefs.getBool(any())).thenReturn(null);
    when(() => repo.getAllListNames()).thenAnswer((_) async => ['watchlist']);
    when(() => repo.getWatchlistEntries()).thenAnswer((_) async => []);
    when(() => repo.getListEntries(any())).thenAnswer((_) async => []);
    when(
      () => repo.getListPreviews(any(), limit: any(named: 'limit')),
    ).thenAnswer((_) async => []);
    when(() => repo.getListMediaItems(any())).thenAnswer((_) async => []);
    final seen = [
      SeenItem(
        id: 1,
        tmdbId: 1,
        type: MediaType.movie,
        title: 'Face/Off',
        seenDate: DateTime(2024),
      ),
    ];
    when(() => repo.getSeenItems()).thenAnswer((_) async => seen);
    when(() => repo.getSeenStatus(any(), any())).thenAnswer((_) async => seen);
    when(() => repo.getLikedEntries()).thenAnswer((_) async => []);
    when(() => repo.getNotifiedItems()).thenAnswer((_) async => []);
    when(() => repo.getQuickAddItems()).thenAnswer((_) async => []);
    when(() => repo.getCacheSize()).thenAnswer((_) async => 0);
    when(() => repo.getSeenDbSize()).thenAnswer((_) async => 0);
    when(
      () => repo.watchNotifiedItems(),
    ).thenAnswer((_) => const Stream.empty());
    when(
      () => repo.getMediaDetails(1, type: any(named: 'type')),
    ).thenAnswer((_) async => MediaDetails(item: film, cast: const []));
    locator.registerSingleton<MediaRepository>(repo);
    addTearDown(locator.reset);
    settings = SettingsProvider(prefs, FakeTmdbCredentialStore());
  });

  /// Opens the media detail page, then the export-history bottom sheet.
  Future<void> openExportSheet(WidgetTester tester) async {
    shareCalls.clear();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/share'),
      (call) async {
        shareCalls.add(call);
        return 'ok';
      },
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SearchProvider>.value(
            value: SearchProvider(repo),
          ),
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => AppMessageHost(child: child!),
          home: const MediaDetailPage(item: film),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(MediaDetailHeader.moreKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export history for this item'));
    await tester.pumpAndSettle();
  }

  testWidgets('should share the history under a safe file name', (
    tester,
  ) async {
    await openExportSheet(tester);

    // The file write is real I/O: let it run on the real event loop.
    await tester.runAsync(() async {
      await tester.tap(find.text('Share via System'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(shareCalls, hasLength(1));
    final files = (shareCalls.single.arguments as Map)['paths'] as List;
    expect(files, hasLength(1));
    expect(files.single, endsWith('mediavore_Face_Off_history.json'));
    final written = File('${tmp.path}/mediavore_Face_Off_history.json');
    expect(written.existsSync(), isTrue);
    expect(written.readAsStringSync(), contains('"title":"Face/Off"'));
  });

  testWidgets(
    'should report a successful save after the system dialog closes',
    (tester) async {
      final picker = _SlowPicker();
      FilePickerPlatform.instance = picker;
      await openExportSheet(tester);

      await tester.tap(find.text('Save to device'));
      await tester
          .pumpAndSettle(); // sheet closed, dialog "open" (picker pending)
      expect(picker.savedFileName, 'mediavore_Face_Off_history.json');

      picker.done.complete();
      await tester.pumpAndSettle();

      expect(find.text('File saved successfully'), findsOneWidget);
    },
  );

  testWidgets('should report a failed save when the picker throws', (
    tester,
  ) async {
    final picker = _FailingPicker();
    FilePickerPlatform.instance = picker;
    await openExportSheet(tester);

    await tester.tap(find.text('Save to device'));
    await tester
        .pumpAndSettle(); // sheet closed while the system dialog is open
    picker.done.complete();
    await tester.pumpAndSettle();

    expect(find.textContaining('Save failed'), findsOneWidget);
  });

  testWidgets('should report a failed share', (tester) async {
    await openExportSheet(tester);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/share'),
      (call) async => throw PlatformException(code: 'boom'),
    );

    await tester.runAsync(() async {
      await tester.tap(find.text('Share via System'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Could not share the history'), findsOneWidget);
  });
}

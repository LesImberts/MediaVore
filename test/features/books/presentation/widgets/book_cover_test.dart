import 'dart:io' as io;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/features/books/presentation/widgets/book_cover.dart';

import '../../../../helpers/fake_image_cache.dart';
import '../../../../helpers/pump_app.dart';

const _missingCover =
    'https://covers.openlibrary.org/b/isbn/9780000000002-L.jpg?default=false';
const _realCover =
    'https://covers.openlibrary.org/b/isbn/9780140328721-L.jpg?default=false';

/// Answers 404 for [_missingCover], as Open Library does with
/// `default=false`, and a transparent PNG for any other URL.
class _OpenLibraryImageService extends FakeImageService {
  @override
  Future<FileServiceResponse> get(String url, {Map<String, String>? headers}) {
    if (url == _missingCover) {
      requests.add(Uri.parse(url));
      throw HttpExceptionWithStatus(404, 'Not found', uri: Uri.parse(url));
    }
    return super.get(url, headers: headers);
  }
}

Future<void> _pumpCover(WidgetTester tester, String url) async {
  await tester.pumpWidget(
    testApp(BookCover(title: 'Untitled book', coverUrl: url)),
  );
  // The cache manager reads and writes real files: let them finish.
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}

/// Lets the cache manager's delayed cleanup timer fire before the test ends.
Future<void> _flushCacheTimers(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 11));

void main() {
  late io.Directory directory;

  setUpAll(() {
    directory = io.Directory.systemTemp.createTempSync('book_cover_test');
    CachedNetworkImageProvider.defaultCacheManager = fakeImageCacheManager(
      _OpenLibraryImageService(),
      directory,
    );
  });

  tearDownAll(() {
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });

  group('BookCover', () {
    testWidgets('should show the title when the cover answers 404', (
      tester,
    ) async {
      await _pumpCover(tester, _missingCover);

      expect(find.text('Untitled book'), findsOneWidget);
      await _flushCacheTimers(tester);
    });

    testWidgets('should hide the title once the cover image loads', (
      tester,
    ) async {
      await _pumpCover(tester, _realCover);

      expect(find.text('Untitled book'), findsNothing);
      await _flushCacheTimers(tester);
    });
  });
}

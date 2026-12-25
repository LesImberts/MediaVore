import 'package:injectable/injectable.dart';
import 'package:isar_community/isar.dart';
import 'package:mediavore/core/cache/cached_media.dart';
import 'package:mediavore/core/di/startup_prefetch.dart';
import 'package:mediavore/core/utils/startup_trace.dart';
import 'package:mediavore/features/achievements/data/models/achievement_model.dart';
import 'package:mediavore/features/books/data/models/book_model.dart';
import 'package:mediavore/features/books/data/models/book_read_model.dart';
import 'package:mediavore/features/media_details/data/models/liked_item.dart';
import 'package:mediavore/features/media_details/data/models/manual_media_model.dart';
import 'package:mediavore/features/media_details/data/models/media_list_item.dart';
import 'package:mediavore/features/media_details/data/models/notified_item_model.dart';
import 'package:mediavore/features/media_details/data/models/quick_add_item_model.dart';
import 'package:mediavore/features/media_details/data/models/quick_add_opt_out_model.dart';
import 'package:mediavore/features/media_details/data/models/seen_item_model.dart';
import 'package:mediavore/features/media_details/data/models/swipe_decision_model.dart';
import 'package:mediavore/features/media_details/data/models/user_list.dart';
import 'package:path_provider/path_provider.dart';

/// The app documents directory path, traced for measurement. Shared by the
/// [DatabaseModule.isar] fallback and the startup prefetch.
Future<String> loadDocumentsDirectoryPath() async {
  final directory = await StartupTrace.instance.span(
    'documents_dir',
    getApplicationDocumentsDirectory,
  );
  return directory.path;
}

/// Opens the Isar database in [directory] (the app documents path), traced
/// for measurement. Shared by the [DatabaseModule.isar] fallback and the
/// startup prefetch.
Future<Isar> openAppIsar(String directory) => StartupTrace.instance.span(
  'isar_open',
  () => Isar.open([
    UserListSchema,
    MediaListItemSchema,
    SeenItemModelSchema,
    LikedItemSchema,
    NotifiedItemModelSchema,
    QuickAddItemModelSchema,
    QuickAddOptOutModelSchema,
    SwipeDecisionModelSchema,
    CachedMediaSchema,
    CachedActorProfileSchema,
    CachedSeasonSchema,
    AchievementModelSchema,
    ManualMediaModelSchema,
    BookModelSchema,
    BookReadModelSchema,
  ], directory: directory),
);

@module
abstract class DatabaseModule {
  @preResolve
  @singleton
  Future<Isar> get isar async {
    final prefetch = StartupPrefetch.active;
    if (prefetch != null) return prefetch.isar;
    return openAppIsar(await loadDocumentsDirectoryPath());
  }
}

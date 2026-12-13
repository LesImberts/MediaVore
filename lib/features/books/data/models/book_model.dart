import 'package:isar_community/isar.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';

part 'book_model.g.dart';

/// Isar collection of the books tracked in the user's library.
///
/// `(source, sourceId)` is unique: the same work is never stored twice.
@collection
class BookModel {
  Id id = Isar.autoIncrement;

  @Index(unique: true, composite: [CompositeIndex('sourceId')])
  late String source;

  late String sourceId;

  /// Non-unique: the same ISBN can already exist under several sources.
  @Index()
  String? isbn13;

  late String title;

  List<String> authors = [];

  List<String> authorIds = [];

  String? coverUrl;

  int? firstPublishYear;

  int? pageCount;

  bool pageCountIsManual = false;

  @Index()
  @Enumerated(EnumType.name)
  BookStatus status = BookStatus.toRead;

  int currentPage = 0;

  late DateTime addedAt;

  late DateTime updatedAt;

  String? seriesName;

  double? seriesPosition;

  List<String> subjects = [];

  /// Linked TMDB titles, encoded as `id:type`.
  List<String> linkedMedia = [];
}

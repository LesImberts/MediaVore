import 'package:isar_community/isar.dart';
import 'package:mediavore/core/domain/entities/manual_media.dart';

part 'manual_media_model.g.dart';

/// Embedded episode of a manual video series (always season 1).
///
/// Embedded into [ManualMediaModel], so it does not get its own collection nor
/// schema registration.
@embedded
class ManualEpisodeModel {
  /// Episodes keep their 1-based number; renumbering happens on the entities.
  final int? episodeNumber;

  final String? title;

  final String? sourceUrl;

  final int? runtime;

  final String? releaseDate;

  final String? thumbnailUrl;

  ManualEpisodeModel({
    this.episodeNumber,
    this.title,
    this.sourceUrl,
    this.runtime,
    this.releaseDate,
    this.thumbnailUrl,
  });

  static ManualEpisodeModel fromEntity(ManualEpisode episode) =>
      ManualEpisodeModel(
        episodeNumber: episode.episodeNumber,
        title: episode.title,
        sourceUrl: episode.sourceUrl,
        runtime: episode.runtime,
        releaseDate: episode.releaseDate,
        thumbnailUrl: episode.thumbnailUrl,
      );

  ManualEpisode toEntity() => ManualEpisode(
    episodeNumber: episodeNumber ?? 0,
    title: title,
    sourceUrl: sourceUrl,
    runtime: runtime,
    releaseDate: releaseDate,
    thumbnailUrl: thumbnailUrl,
  );
}

/// Isar collection for manually created media items absent from TMDB.
///
/// Each entry has a negative [localId] (`< 0`) so it never collides with
/// positive TMDB IDs in shared tables (`SeenItemModel`, `MediaListItem`,
/// `LikedItem`).
@collection
class ManualMediaModel {
  Id? isarId;

  @Index(unique: true)
  final int localId;

  @enumerated
  final ManualMediaKind kind;

  final String title;

  final String? originalTitle;

  final String? overview;

  final String? releaseDate;

  final int? runtime;

  /// Number of episodes per season (1-indexed: element 0 is Season 1).
  final List<int>? seasons;

  final String? posterPath;

  final List<String>? genres;

  final List<String>? originCountries;

  final String? sourceUrl;

  final String? sourceProvider;

  final DateTime createdAt;

  final DateTime updatedAt;

  /// Episodes of a video series (always season 1); null for other kinds.
  final List<ManualEpisodeModel>? episodes;

  ManualMediaModel({
    this.isarId,
    required this.localId,
    required this.kind,
    required this.title,
    this.originalTitle,
    this.overview,
    this.releaseDate,
    this.runtime,
    this.seasons,
    this.posterPath,
    this.genres,
    this.originCountries,
    this.sourceUrl,
    this.sourceProvider,
    required this.createdAt,
    required this.updatedAt,
    this.episodes,
  });

  ManualMedia toEntity() => ManualMedia(
    localId: localId,
    kind: kind,
    title: title,
    originalTitle: originalTitle,
    overview: overview,
    releaseDate: releaseDate,
    runtime: runtime,
    seasons: seasons,
    posterPath: posterPath,
    genres: genres,
    originCountries: originCountries,
    sourceUrl: sourceUrl,
    sourceProvider: sourceProvider,
    createdAt: createdAt,
    updatedAt: updatedAt,
    episodes: episodes?.map((e) => e.toEntity()).toList(growable: false),
  );

  factory ManualMediaModel.fromEntity(ManualMedia entity) => ManualMediaModel(
    localId: entity.localId,
    kind: entity.kind,
    title: entity.title,
    originalTitle: entity.originalTitle,
    overview: entity.overview,
    releaseDate: entity.releaseDate,
    runtime: entity.runtime,
    seasons: entity.seasons,
    posterPath: entity.posterPath,
    genres: entity.genres,
    originCountries: entity.originCountries,
    sourceUrl: entity.sourceUrl,
    sourceProvider: entity.sourceProvider,
    createdAt: entity.createdAt,
    updatedAt: entity.updatedAt,
    episodes: entity.episodes
        ?.map(ManualEpisodeModel.fromEntity)
        .toList(growable: false),
  );
}

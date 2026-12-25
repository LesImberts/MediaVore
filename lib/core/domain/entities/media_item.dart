import 'package:equatable/equatable.dart';
import 'package:mediavore/core/utils/genres.dart';
import 'package:mediavore/core/utils/json_maps.dart';

enum MediaType { movie, tv, person, unknown }

class TVSeason extends Equatable {
  final int id;
  final int seasonNumber;
  final int episodeCount;
  final String? name;

  const TVSeason({
    required this.id,
    required this.seasonNumber,
    required this.episodeCount,
    this.name,
  });

  factory TVSeason.fromJson(Map<String, dynamic> json) {
    return TVSeason(
      id: (json['id'] ?? 0) as int,
      seasonNumber: (json['season_number'] ?? 0) as int,
      episodeCount: (json['episode_count'] ?? 0) as int,
      name: json['name'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'season_number': seasonNumber,
      'episode_count': episodeCount,
      'name': name,
    };
  }

  @override
  List<Object?> get props => [id, seasonNumber, episodeCount, name];
}

class MediaItem extends Equatable {
  final int id;
  final String title;

  /// Title in the original language (TMDB `original_title` for a movie,
  /// `original_name` for a series). Null when TMDB did not report it.
  final String? originalTitle;
  final String? posterPath;
  final String overview;
  final String releaseDate;
  final MediaType mediaType;
  final int? numberOfSeasons;
  final int? numberOfEpisodes;
  final String? status;
  final List<String>? genres;
  final List<int>? genreIds;
  final double? voteAverage;

  /// Number of TMDB votes behind [voteAverage].
  final int? voteCount;

  /// ISO 3166-1 codes of the countries of origin (TMDB `origin_country`, or
  /// `production_countries` when absent). Null when TMDB did not report them.
  final List<String>? originCountries;

  /// ISO 639-1 code of the original language (TMDB `original_language`;
  /// `xx` = no linguistic content). Null when TMDB did not report it.
  final String? originalLanguage;
  final int? runtime;
  final List<TVSeason>? seasons;
  final String? nextEpisodeAirDate;
  final int? nextEpisodeNumber;
  final int? nextSeasonNumber;
  final String? lastEpisodeAirDate;
  final int? lastEpisodeNumber;
  final int? lastSeasonNumber;
  final int? collectionId;
  final String? collectionName;

  const MediaItem({
    required this.id,
    required this.title,
    this.originalTitle,
    this.posterPath,
    required this.overview,
    required this.releaseDate,
    this.mediaType = MediaType.movie,
    this.numberOfSeasons,
    this.numberOfEpisodes,
    this.status,
    this.genres,
    this.genreIds,
    this.voteAverage,
    this.voteCount,
    this.originCountries,
    this.originalLanguage,
    this.runtime,
    this.seasons,
    this.nextEpisodeAirDate,
    this.nextEpisodeNumber,
    this.nextSeasonNumber,
    this.lastEpisodeAirDate,
    this.lastEpisodeNumber,
    this.lastSeasonNumber,
    this.collectionId,
    this.collectionName,
  });

  factory MediaItem.fromJson(Map<String, dynamic> json) {
    final mediaTypeStr = json['media_type'] as String?;
    final mediaType = _parseMediaType(mediaTypeStr);

    List<String>? genresList;
    List<int>? genreIdsList;
    if (json['genre_ids'] != null && json['genre_ids'] is List) {
      genreIdsList = (json['genre_ids'] as List)
          .whereType<num>()
          .map((n) => n.toInt())
          .toList();
    }
    if (json['genres'] != null && json['genres'] is List) {
      genresList = [];
      final parsedIds = <int>[];
      for (final g in (json['genres'] as List)) {
        if (g is String) {
          genresList.add(g);
        } else if (g is Map) {
          final name = g['name'];
          if (name is String) genresList.add(name);
          final id = g['id'];
          if (id is num) parsedIds.add(id.toInt());
        }
      }
      if (genreIdsList == null && parsedIds.isNotEmpty) {
        genreIdsList = parsedIds;
      }
    }

    List<TVSeason>? seasonsList;
    if (json['seasons'] != null && json['seasons'] is List) {
      seasonsList = [];
      for (final s in (json['seasons'] as List)) {
        if (s is Map) {
          seasonsList.add(TVSeason.fromJson(Map<String, dynamic>.from(s)));
        }
      }
    }

    String? nextAirDate;
    int? nextEpNum;
    int? nextSeasNum;
    final nextEpisode = jsonObject(json['next_episode_to_air']);
    if (nextEpisode != null) {
      nextAirDate = nextEpisode['air_date'] as String?;
      nextEpNum = nextEpisode['episode_number'] as int?;
      nextSeasNum = nextEpisode['season_number'] as int?;
    }

    String? lastAirDate;
    int? lastEpNum;
    int? lastSeasNum;
    final lastEpisode = jsonObject(json['last_episode_to_air']);
    if (lastEpisode != null) {
      lastAirDate = lastEpisode['air_date'] as String?;
      lastEpNum = lastEpisode['episode_number'] as int?;
      lastSeasNum = lastEpisode['season_number'] as int?;
    }

    return MediaItem(
      id: (json['id'] ?? 0) as int,
      title: (json['title'] ?? json['name'] ?? '') as String,
      originalTitle:
          (json['original_title'] ?? json['original_name']) as String?,
      posterPath: json['poster_path'] as String?,
      overview: (json['overview'] ?? '') as String,
      releaseDate:
          (json['release_date'] ?? json['first_air_date'] ?? '') as String,
      mediaType: mediaType,
      numberOfSeasons: json['number_of_seasons'] as int?,
      numberOfEpisodes: json['number_of_episodes'] as int?,
      status: json['status'] as String?,
      genres: genresList,
      genreIds: genreIdsList,
      voteAverage: (json['vote_average'] as num?)?.toDouble(),
      voteCount: (json['vote_count'] as num?)?.toInt(),
      originCountries: _parseOriginCountries(json),
      originalLanguage: json['original_language'] as String?,
      runtime: _parseRuntime(json),
      seasons: seasonsList,
      nextEpisodeAirDate: nextAirDate,
      nextEpisodeNumber: nextEpNum,
      nextSeasonNumber: nextSeasNum,
      lastEpisodeAirDate: lastAirDate,
      lastEpisodeNumber: lastEpNum,
      lastSeasonNumber: lastSeasNum,
      collectionId: jsonObject(json['belongs_to_collection'])?['id'] as int?,
      collectionName:
          jsonObject(json['belongs_to_collection'])?['name'] as String?,
    );
  }

  static MediaType _parseMediaType(String? type) {
    switch (type) {
      case 'movie':
        return MediaType.movie;
      case 'tv':
        return MediaType.tv;
      case 'person':
        return MediaType.person;
      default:
        return MediaType.unknown;
    }
  }

  /// `origin_country` (list of codes), else the codes of
  /// `production_countries` (list of `{iso_3166_1, name}`).
  static List<String>? _parseOriginCountries(Map<String, dynamic> json) {
    final origin = json['origin_country'];
    if (origin is List) {
      final list = [
        for (final c in origin)
          if (c is String && c.isNotEmpty) c,
      ];
      if (list.isNotEmpty) return list;
    }
    final production = json['production_countries'];
    if (production is List) {
      final list = [
        for (final c in production)
          if (c is Map &&
              c['iso_3166_1'] is String &&
              (c['iso_3166_1'] as String).isNotEmpty)
            c['iso_3166_1'] as String,
      ];
      if (list.isNotEmpty) return list;
    }
    if (origin is List || production is List) {
      return const [];
    }
    return null;
  }

  /// Resolves the runtime in minutes from either a movie's `runtime` field or
  /// a TV series' `episode_run_time` list (TMDB returns a list for series).
  static int? _parseRuntime(Map<String, dynamic> json) {
    final movieRuntime = json['runtime'];
    if (movieRuntime is int) return movieRuntime;
    if (movieRuntime is num) return movieRuntime.toInt();

    final episodeRunTimes = json['episode_run_time'];
    if (episodeRunTimes is List && episodeRunTimes.isNotEmpty) {
      for (final value in episodeRunTimes) {
        if (value is int) return value;
        if (value is num) return value.toInt();
      }
    }
    return null;
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'original_title': originalTitle,
      'poster_path': posterPath,
      'overview': overview,
      'release_date': releaseDate,
      'media_type': mediaType.name,
      'number_of_seasons': numberOfSeasons,
      'number_of_episodes': numberOfEpisodes,
      'status': status,
      'genres': genres,
      'genre_ids': genreIds,
      'vote_average': voteAverage,
      'vote_count': voteCount,
      'origin_country': originCountries,
      'original_language': originalLanguage,
      'runtime': runtime,
      'seasons': seasons?.map((s) => s.toJson()).toList(),
      'next_episode_to_air': nextEpisodeAirDate != null
          ? {
              'air_date': nextEpisodeAirDate,
              'episode_number': nextEpisodeNumber,
              'season_number': nextSeasonNumber,
            }
          : null,
      'last_episode_to_air': lastEpisodeAirDate != null
          ? {
              'air_date': lastEpisodeAirDate,
              'episode_number': lastEpisodeNumber,
              'season_number': lastSeasonNumber,
            }
          : null,
      'belongs_to_collection': (collectionId != null || collectionName != null)
          ? {'id': collectionId, 'name': collectionName}
          : null,
    };
  }

  MediaItem copyWith({
    int? id,
    String? title,
    String? originalTitle,
    String? posterPath,
    String? overview,
    String? releaseDate,
    MediaType? mediaType,
    int? numberOfSeasons,
    int? numberOfEpisodes,
    String? status,
    List<String>? genres,
    List<int>? genreIds,
    double? voteAverage,
    int? voteCount,
    List<String>? originCountries,
    String? originalLanguage,
    int? runtime,
    List<TVSeason>? seasons,
    String? nextEpisodeAirDate,
    int? nextEpisodeNumber,
    int? nextSeasonNumber,
    String? lastEpisodeAirDate,
    int? lastEpisodeNumber,
    int? lastSeasonNumber,
    int? collectionId,
    String? collectionName,
  }) {
    return MediaItem(
      id: id ?? this.id,
      title: title ?? this.title,
      originalTitle: originalTitle ?? this.originalTitle,
      posterPath: posterPath ?? this.posterPath,
      overview: overview ?? this.overview,
      releaseDate: releaseDate ?? this.releaseDate,
      mediaType: mediaType ?? this.mediaType,
      numberOfSeasons: numberOfSeasons ?? this.numberOfSeasons,
      numberOfEpisodes: numberOfEpisodes ?? this.numberOfEpisodes,
      status: status ?? this.status,
      genres: genres ?? this.genres,
      genreIds: genreIds ?? this.genreIds,
      voteAverage: voteAverage ?? this.voteAverage,
      voteCount: voteCount ?? this.voteCount,
      originCountries: originCountries ?? this.originCountries,
      originalLanguage: originalLanguage ?? this.originalLanguage,
      runtime: runtime ?? this.runtime,
      seasons: seasons ?? this.seasons,
      nextEpisodeAirDate: nextEpisodeAirDate ?? this.nextEpisodeAirDate,
      nextEpisodeNumber: nextEpisodeNumber ?? this.nextEpisodeNumber,
      nextSeasonNumber: nextSeasonNumber ?? this.nextSeasonNumber,
      lastEpisodeAirDate: lastEpisodeAirDate ?? this.lastEpisodeAirDate,
      lastEpisodeNumber: lastEpisodeNumber ?? this.lastEpisodeNumber,
      lastSeasonNumber: lastSeasonNumber ?? this.lastSeasonNumber,
      collectionId: collectionId ?? this.collectionId,
      collectionName: collectionName ?? this.collectionName,
    );
  }

  /// Whether this item came from a TMDB details payload (`/movie|tv/{id}`),
  /// which always reports `status`; TMDB list rows (`/similar`,
  /// `/recommendations`, `/search`, `/trending`) never do.
  ///
  /// The cache uses this to tell a full item (safe to replace the cached one
  /// wholesale) from a partial one (must not erase detail fields). Do not use
  /// [isComplete] for this: it only checks `originCountries`, `voteCount` and
  /// `originalLanguage`, which real TMDB list rows do contain.
  bool get hasFullDetails => status != null;

  /// A copy of `this` where every field that is null here takes the value of
  /// [older] (all nullable fields), and the non-nullable [overview] and
  /// [releaseDate] take [older]'s value when empty. Fields of `this` that are
  /// set always win, so a partial TMDB list row merged over a full cached item
  /// keeps the cache's details (seasons, status, episode counts, next/last
  /// episodes…) while picking up the row's new values.
  ///
  /// [older] must describe the same media ([older.id] and [older.mediaType]).
  MediaItem withMissingFieldsFrom(MediaItem older) {
    assert(older.id == id, 'withMissingFieldsFrom requires the same id');
    assert(
      older.mediaType == mediaType,
      'withMissingFieldsFrom requires the same media type',
    );
    return MediaItem(
      id: id,
      title: title,
      originalTitle: originalTitle ?? older.originalTitle,
      posterPath: posterPath ?? older.posterPath,
      overview: overview.isEmpty ? older.overview : overview,
      releaseDate: releaseDate.isEmpty ? older.releaseDate : releaseDate,
      mediaType: mediaType,
      numberOfSeasons: numberOfSeasons ?? older.numberOfSeasons,
      numberOfEpisodes: numberOfEpisodes ?? older.numberOfEpisodes,
      status: status ?? older.status,
      genres: genres ?? older.genres,
      genreIds: genreIds ?? older.genreIds,
      voteAverage: voteAverage ?? older.voteAverage,
      voteCount: voteCount ?? older.voteCount,
      originCountries: originCountries ?? older.originCountries,
      originalLanguage: originalLanguage ?? older.originalLanguage,
      runtime: runtime ?? older.runtime,
      seasons: seasons ?? older.seasons,
      nextEpisodeAirDate: nextEpisodeAirDate ?? older.nextEpisodeAirDate,
      nextEpisodeNumber: nextEpisodeNumber ?? older.nextEpisodeNumber,
      nextSeasonNumber: nextSeasonNumber ?? older.nextSeasonNumber,
      lastEpisodeAirDate: lastEpisodeAirDate ?? older.lastEpisodeAirDate,
      lastEpisodeNumber: lastEpisodeNumber ?? older.lastEpisodeNumber,
      lastSeasonNumber: lastSeasonNumber ?? older.lastSeasonNumber,
      collectionId: collectionId ?? older.collectionId,
      collectionName: collectionName ?? older.collectionName,
    );
  }

  /// Whether metadata required for diversity achievements and stats
  /// (origin countries, vote count, original language) is present.
  /// Pre-v1.3.0 cache entries lack these fields.
  bool get isComplete =>
      originCountries != null && voteCount != null && originalLanguage != null;

  /// True when this item was added manually by the user (negative local ID).
  bool get isManual => id < 0;

  bool get canBeNotified {
    if (isManual) return false;
    if (mediaType == MediaType.tv) {
      return status != 'Ended' && status != 'Canceled';
    } else if (mediaType == MediaType.movie) {
      if (releaseDate.isEmpty) {
        return true;
      }
      try {
        final date = DateTime.parse(releaseDate);
        return date.isAfter(DateTime.now());
      } catch (_) {
        return true; // Malformed or missing date
      }
    }
    return false;
  }

  /// Returns all genre IDs resolved either from [genreIds] or by matching
  /// names in [genres] via [GenreUtils].
  Set<int> get resolvedGenreIds {
    if (genreIds != null && genreIds!.isNotEmpty) {
      return genreIds!.toSet();
    }
    if (genres != null && genres!.isNotEmpty) {
      return genres!.map(GenreUtils.getGenreIdByName).whereType<int>().toSet();
    }
    return const {};
  }

  /// Extracts the 4-digit release year from [releaseDate], or `null` if unavailable.
  int? get releaseYearNumber {
    if (releaseDate.length >= 4) {
      return int.tryParse(releaseDate.substring(0, 4));
    }
    return null;
  }

  @override
  List<Object?> get props => [
    id,
    title,
    originalTitle,
    posterPath,
    overview,
    releaseDate,
    mediaType,
    numberOfSeasons,
    numberOfEpisodes,
    status,
    genres,
    genreIds,
    voteAverage,
    voteCount,
    originCountries,
    originalLanguage,
    runtime,
    seasons,
    nextEpisodeAirDate,
    nextEpisodeNumber,
    nextSeasonNumber,
    lastEpisodeAirDate,
    lastEpisodeNumber,
    lastSeasonNumber,
    collectionId,
    collectionName,
  ];
}

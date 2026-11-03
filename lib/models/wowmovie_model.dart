/// Single Movie or TV Series Item from WowMovie / TMDB API
class WowMovieItem {
  final int id;
  final String title;
  final String? originalTitle;
  final String? overview;
  final String? posterPath;
  final String? backdropPath;
  final double rating;
  final int voteCount;
  final String? releaseDate;
  final String mediaType; // 'movie' or 'tv'
  final List<int> genreIds;
  final List<String> genres;
  final int? runtime;
  final String? originalLanguage;
  final int? numberOfSeasons;
  final int? numberOfEpisodes;

  const WowMovieItem({
    required this.id,
    required this.title,
    this.originalTitle,
    this.overview,
    this.posterPath,
    this.backdropPath,
    this.rating = 0.0,
    this.voteCount = 0,
    this.releaseDate,
    this.mediaType = 'movie',
    this.genreIds = const [],
    this.genres = const [],
    this.runtime,
    this.originalLanguage,
    this.numberOfSeasons,
    this.numberOfEpisodes,
  });

  bool get isTv => mediaType == 'tv';

  String get posterUrl => posterPath != null && posterPath!.isNotEmpty
      ? 'https://image.tmdb.org/t/p/w500$posterPath'
      : '';

  String get posterUrlOriginal => posterPath != null && posterPath!.isNotEmpty
      ? 'https://image.tmdb.org/t/p/original$posterPath'
      : '';

  String get backdropUrl => backdropPath != null && backdropPath!.isNotEmpty
      ? 'https://image.tmdb.org/t/p/w780$backdropPath'
      : '';

  String get backdropUrlOriginal =>
      backdropPath != null && backdropPath!.isNotEmpty
      ? 'https://image.tmdb.org/t/p/original$backdropPath'
      : '';

  String get year {
    if (releaseDate == null || releaseDate!.isEmpty) return '';
    return releaseDate!.split('-').first;
  }

  String get displayRating => rating > 0 ? rating.toStringAsFixed(1) : 'N/A';

  String get formattedDuration {
    if (runtime == null || runtime! <= 0) return '';
    final h = runtime! ~/ 60;
    final m = runtime! % 60;
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }

  factory WowMovieItem.fromJson(
    Map<String, dynamic> json, {
    String? defaultMediaType,
  }) {
    final mType =
        (json['media_type'] ??
                defaultMediaType ??
                (json['name'] != null ? 'tv' : 'movie'))
            .toString();
    final titleStr = (json['title'] ?? json['name'] ?? '').toString();
    final origTitleStr = (json['original_title'] ?? json['original_name'])
        ?.toString();
    final rDate = (json['release_date'] ?? json['first_air_date'])?.toString();

    List<int> gIds = [];
    if (json['genre_ids'] is List) {
      gIds = (json['genre_ids'] as List)
          .map((e) => (e as num).toInt())
          .toList();
    }

    List<String> gNames = [];
    if (json['genres'] is List) {
      gNames = (json['genres'] as List)
          .map((e) => e is Map ? (e['name'] ?? '').toString() : e.toString())
          .where((s) => s.isNotEmpty)
          .toList();
    }

    return WowMovieItem(
      id: (json['id'] as num).toInt(),
      title: titleStr.isNotEmpty ? titleStr : 'Untitled',
      originalTitle: origTitleStr,
      overview: json['overview']?.toString(),
      posterPath: json['poster_path']?.toString(),
      backdropPath: json['backdrop_path']?.toString(),
      rating: ((json['vote_average'] ?? 0.0) as num).toDouble(),
      voteCount: ((json['vote_count'] ?? 0) as num).toInt(),
      releaseDate: rDate,
      mediaType: mType,
      genreIds: gIds,
      genres: gNames,
      runtime: json['runtime'] != null
          ? (json['runtime'] as num).toInt()
          : null,
      originalLanguage: json['original_language']?.toString(),
      numberOfSeasons: json['number_of_seasons'] != null
          ? (json['number_of_seasons'] as num).toInt()
          : null,
      numberOfEpisodes: json['number_of_episodes'] != null
          ? (json['number_of_episodes'] as num).toInt()
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'original_title': originalTitle,
      'overview': overview,
      'poster_path': posterPath,
      'backdrop_path': backdropPath,
      'vote_average': rating,
      'vote_count': voteCount,
      'release_date': releaseDate,
      'media_type': mediaType,
      'genre_ids': genreIds,
      'genres': genres,
      'runtime': runtime,
      'original_language': originalLanguage,
      'number_of_seasons': numberOfSeasons,
      'number_of_episodes': numberOfEpisodes,
    };
  }
}

/// TV Series Episode Model
class WowMovieEpisode {
  final int id;
  final int episodeNumber;
  final int seasonNumber;
  final String name;
  final String overview;
  final String? stillPath;
  final String? airDate;
  final double voteAverage;
  final int? runtime;

  const WowMovieEpisode({
    required this.id,
    required this.episodeNumber,
    required this.seasonNumber,
    required this.name,
    required this.overview,
    this.stillPath,
    this.airDate,
    this.voteAverage = 0.0,
    this.runtime,
  });

  String get stillUrl => stillPath != null && stillPath!.isNotEmpty
      ? 'https://image.tmdb.org/t/p/w300$stillPath'
      : '';

  factory WowMovieEpisode.fromJson(Map<String, dynamic> json) {
    return WowMovieEpisode(
      id: (json['id'] as num?)?.toInt() ?? 0,
      episodeNumber: (json['episode_number'] as num?)?.toInt() ?? 1,
      seasonNumber: (json['season_number'] as num?)?.toInt() ?? 1,
      name: (json['name'] ?? 'Episode ${(json['episode_number'] ?? 1)}')
          .toString(),
      overview: (json['overview'] ?? '').toString(),
      stillPath: json['still_path']?.toString(),
      airDate: json['air_date']?.toString(),
      voteAverage: ((json['vote_average'] ?? 0.0) as num).toDouble(),
      runtime: json['runtime'] != null
          ? (json['runtime'] as num).toInt()
          : null,
    );
  }
}

/// Multi-Server Playback Provider definition for WowMovie
class WowMovieServer {
  final String key;
  final String name;
  final String badge;
  final String description;
  final String Function(int id, {int season, int episode, bool isTv})
  getEmbedUrl;

  const WowMovieServer({
    required this.key,
    required this.name,
    required this.badge,
    required this.description,
    required this.getEmbedUrl,
  });
}

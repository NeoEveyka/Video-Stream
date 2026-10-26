import '../models/link_model.dart';

/// Data Model for a FrameXTV Movie or TV Show Item (backed by TMDB)
class FrameXTVItem {
  final int id;
  final String title;
  final String overview;
  final String? posterPath;
  final String? backdropPath;
  final String? releaseDate;
  final double voteAverage;
  final String mediaType; // 'movie' or 'tv'
  final List<int> genreIds;
  final List<String> genres;
  final int? runtime;
  final int? numberOfSeasons;
  final int? numberOfEpisodes;
  final String? tagline;
  final String? status;
  final List<FrameXTVSeason> seasons;
  final List<FrameXTVCastMember> cast;
  final List<FrameXTVItem> recommendations;

  const FrameXTVItem({
    required this.id,
    required this.title,
    this.overview = '',
    this.posterPath,
    this.backdropPath,
    this.releaseDate,
    this.voteAverage = 0.0,
    this.mediaType = 'movie',
    this.genreIds = const [],
    this.genres = const [],
    this.runtime,
    this.numberOfSeasons,
    this.numberOfEpisodes,
    this.tagline,
    this.status,
    this.seasons = const [],
    this.cast = const [],
    this.recommendations = const [],
  });

  bool get isMovie => mediaType == 'movie';
  bool get isTv => mediaType == 'tv';

  String get posterUrl {
    if (posterPath == null || posterPath!.isEmpty) {
      return 'https://via.placeholder.com/300x450.png?text=No+Poster';
    }
    if (posterPath!.startsWith('http')) return posterPath!;
    return 'https://image.tmdb.org/t/p/w500$posterPath';
  }

  String get backdropUrl {
    if (backdropPath == null || backdropPath!.isEmpty) {
      return posterUrl;
    }
    if (backdropPath!.startsWith('http')) return backdropPath!;
    return 'https://image.tmdb.org/t/p/w1280$backdropPath';
  }

  String get year {
    if (releaseDate == null || releaseDate!.length < 4) return '';
    return releaseDate!.substring(0, 4);
  }

  String get ratingFormatted {
    if (voteAverage <= 0) return 'NR';
    return voteAverage.toStringAsFixed(1);
  }

  String get formattedRuntime {
    if (runtime == null || runtime! <= 0) return '';
    final hours = runtime! ~/ 60;
    final mins = runtime! % 60;
    if (hours > 0 && mins > 0) return '${hours}h ${mins}m';
    if (hours > 0) return '${hours}h';
    return '${mins}m';
  }

  factory FrameXTVItem.fromJson(Map<String, dynamic> json, {String? defaultMediaType}) {
    String resolvedTitle = (json['title'] ?? json['name'] ?? json['original_title'] ?? json['original_name'] ?? 'Untitled').toString();
    String type = (json['media_type'] ?? defaultMediaType ?? (json.containsKey('name') ? 'tv' : 'movie')).toString();

    List<int> gIds = [];
    if (json['genre_ids'] is List) {
      gIds = (json['genre_ids'] as List).map((e) => (e is int) ? e : int.tryParse(e.toString()) ?? 0).toList();
    }

    List<String> gNames = [];
    if (json['genres'] is List) {
      for (final g in json['genres']) {
        if (g is Map && g.containsKey('name')) {
          gNames.add(g['name'].toString());
        }
      }
    }

    int? duration;
    if (json['runtime'] is int) {
      duration = json['runtime'];
    } else if (json['episode_run_time'] is List && (json['episode_run_time'] as List).isNotEmpty) {
      duration = int.tryParse(json['episode_run_time'][0].toString());
    }

    List<FrameXTVSeason> seasonsList = [];
    if (json['seasons'] is List) {
      for (final s in json['seasons']) {
        if (s is Map) {
          seasonsList.add(FrameXTVSeason.fromJson(Map<String, dynamic>.from(s)));
        }
      }
    }

    List<FrameXTVCastMember> castList = [];
    if (json['credits'] != null && json['credits'] is Map && json['credits']['cast'] is List) {
      for (final c in (json['credits']['cast'] as List).take(25)) {
        if (c is Map) {
          castList.add(FrameXTVCastMember.fromJson(Map<String, dynamic>.from(c)));
        }
      }
    }

    List<FrameXTVItem> recList = [];
    final currentId = json['id'] is int ? json['id'] : int.tryParse(json['id']?.toString() ?? '0') ?? 0;
    final seenIds = <int>{if (currentId > 0) currentId};

    void extractRecs(dynamic data) {
      if (data != null && data is Map && data['results'] is List) {
        for (final r in data['results']) {
          if (r is Map) {
            final recMap = Map<String, dynamic>.from(r);
            final recId = recMap['id'] is int ? recMap['id'] : int.tryParse(recMap['id']?.toString() ?? '0') ?? 0;
            if (recId > 0 && !seenIds.contains(recId)) {
              seenIds.add(recId);
              recList.add(FrameXTVItem.fromJson(recMap, defaultMediaType: type));
            }
          }
        }
      }
    }

    extractRecs(json['recommendations']);
    extractRecs(json['similar']);

    return FrameXTVItem(
      id: currentId,
      title: resolvedTitle,
      overview: (json['overview'] ?? '').toString(),
      posterPath: json['poster_path']?.toString(),
      backdropPath: json['backdrop_path']?.toString(),
      releaseDate: (json['release_date'] ?? json['first_air_date'])?.toString(),
      voteAverage: (json['vote_average'] is num)
          ? (json['vote_average'] as num).toDouble()
          : double.tryParse(json['vote_average']?.toString() ?? '0') ?? 0.0,
      mediaType: type,
      genreIds: gIds,
      genres: gNames,
      runtime: duration,
      numberOfSeasons: json['number_of_seasons'] is int ? json['number_of_seasons'] : null,
      numberOfEpisodes: json['number_of_episodes'] is int ? json['number_of_episodes'] : null,
      tagline: json['tagline']?.toString(),
      status: json['status']?.toString(),
      seasons: seasonsList,
      cast: castList,
      recommendations: recList,
    );
  }

  String get embedUrl => isMovie
      ? 'https://framextv.cc/embed/movie/$id'
      : 'https://framextv.cc/embed/tv/$id/1/1';

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'overview': overview,
      'poster_path': posterPath,
      'backdrop_path': backdropPath,
      'release_date': releaseDate,
      'vote_average': voteAverage,
      'media_type': mediaType,
      'genre_ids': genreIds,
      'genres': genres.map((g) => {'name': g}).toList(),
      'runtime': runtime,
      'number_of_seasons': numberOfSeasons,
      'number_of_episodes': numberOfEpisodes,
      'tagline': tagline,
      'status': status,
    };
  }

  /// Converts this media item into a CNEVOZ LinkModel to save to Vault or Library
  LinkModel toLinkModel({String userId = 'guest'}) {
    return LinkModel(
      id: 'framextv_$id',
      userId: userId,
      originalUrl: embedUrl,
      title: title,
      category: isMovie ? 'Movies' : 'Series',
      thumbnailUrl: posterUrl,
      createdAt: DateTime.now(),
      description: overview,
    );
  }
}

/// Cast & Character / Voice Cast model for FrameXTV
class FrameXTVCastMember {
  final int id;
  final String name;
  final String character;
  final String? profilePath;

  const FrameXTVCastMember({
    required this.id,
    required this.name,
    required this.character,
    this.profilePath,
  });

  String get profileUrl {
    if (profilePath == null || profilePath!.isEmpty) return '';
    if (profilePath!.startsWith('http')) return profilePath!;
    return 'https://image.tmdb.org/t/p/w185$profilePath';
  }

  factory FrameXTVCastMember.fromJson(Map<String, dynamic> json) {
    return FrameXTVCastMember(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      name: (json['name'] ?? json['original_name'] ?? 'Unknown').toString(),
      character: (json['character'] ?? '').toString(),
      profilePath: json['profile_path']?.toString(),
    );
  }
}

/// Episode data model for FrameXTV TV series
class FrameXTVEpisode {
  final int id;
  final int episodeNumber;
  final int seasonNumber;
  final String name;
  final String overview;
  final String? stillPath;
  final String? airDate;
  final double voteAverage;
  final int? runtime;

  const FrameXTVEpisode({
    required this.id,
    required this.episodeNumber,
    required this.seasonNumber,
    required this.name,
    this.overview = '',
    this.stillPath,
    this.airDate,
    this.voteAverage = 0.0,
    this.runtime,
  });

  String get stillUrl {
    if (stillPath == null || stillPath!.isEmpty) {
      return 'https://via.placeholder.com/300x169.png?text=No+Preview';
    }
    if (stillPath!.startsWith('http')) return stillPath!;
    return 'https://image.tmdb.org/t/p/w500$stillPath';
  }

  String get formattedRuntime {
    if (runtime == null || runtime! <= 0) return '';
    final hours = runtime! ~/ 60;
    final mins = runtime! % 60;
    if (hours > 0) return '${hours}h ${mins}m';
    return '${mins}m';
  }

  factory FrameXTVEpisode.fromJson(Map<String, dynamic> json, int seasonNum) {
    return FrameXTVEpisode(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id'].toString()) ?? 0,
      episodeNumber: json['episode_number'] is int ? json['episode_number'] : int.tryParse(json['episode_number'].toString()) ?? 1,
      seasonNumber: seasonNum,
      name: (json['name'] ?? 'Episode ${json['episode_number']}').toString(),
      overview: (json['overview'] ?? '').toString(),
      stillPath: json['still_path']?.toString(),
      airDate: json['air_date']?.toString(),
      voteAverage: (json['vote_average'] is num)
          ? (json['vote_average'] as num).toDouble()
          : double.tryParse(json['vote_average']?.toString() ?? '0') ?? 0.0,
      runtime: json['runtime'] is int ? json['runtime'] : int.tryParse(json['runtime']?.toString() ?? ''),
    );
  }
}

/// Season data model for FrameXTV TV series
class FrameXTVSeason {
  final int id;
  final int seasonNumber;
  final String name;
  final int episodeCount;
  final String? posterPath;
  final String? overview;
  final String? airDate;

  const FrameXTVSeason({
    required this.id,
    required this.seasonNumber,
    required this.name,
    required this.episodeCount,
    this.posterPath,
    this.overview,
    this.airDate,
  });

  String get posterUrl {
    if (posterPath == null || posterPath!.isEmpty) return '';
    if (posterPath!.startsWith('http')) return posterPath!;
    return 'https://image.tmdb.org/t/p/w500$posterPath';
  }

  factory FrameXTVSeason.fromJson(Map<String, dynamic> json) {
    return FrameXTVSeason(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id'].toString()) ?? 0,
      seasonNumber: json['season_number'] is int ? json['season_number'] : int.tryParse(json['season_number'].toString()) ?? 1,
      name: (json['name'] ?? 'Season ${json['season_number']}').toString(),
      episodeCount: json['episode_count'] is int ? json['episode_count'] : int.tryParse(json['episode_count'].toString()) ?? 0,
      posterPath: json['poster_path']?.toString(),
      overview: json['overview']?.toString(),
      airDate: json['air_date']?.toString(),
    );
  }
}

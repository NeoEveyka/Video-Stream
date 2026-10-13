
/// Data Model representing an item (Movie, TV Series, Anime, Cartoon) in GaiaFlix catalog
class GaiaFlixItem {
  final int id;
  final String title;
  final String? originalTitle;
  final String? overview;
  final String? posterPath;
  final String? backdropPath;
  final String mediaType; // 'movie' or 'tv'
  final String? releaseDate;
  final double voteAverage;
  final int voteCount;
  final double popularity;
  final List<int> genreIds;
  final bool isJapaneseAnime;
  final bool isCartoon;

  const GaiaFlixItem({
    required this.id,
    required this.title,
    this.originalTitle,
    this.overview,
    this.posterPath,
    this.backdropPath,
    this.mediaType = 'movie',
    this.releaseDate,
    this.voteAverage = 0.0,
    this.voteCount = 0,
    this.popularity = 0.0,
    this.genreIds = const [],
    this.isJapaneseAnime = false,
    this.isCartoon = false,
  });

  bool get isMovie => mediaType == 'movie';
  bool get isTv => mediaType == 'tv';

  String get displayTitle => title.isNotEmpty ? title : (originalTitle ?? 'Untitled');

  String get year {
    if (releaseDate == null || releaseDate!.isEmpty) return '';
    final parts = releaseDate!.split('-');
    return parts.isNotEmpty ? parts[0] : '';
  }

  String get posterUrl {
    if (posterPath == null || posterPath!.isEmpty) return '';
    if (posterPath!.startsWith('http')) return posterPath!;
    return 'https://image.tmdb.org/t/p/w500$posterPath';
  }

  String get backdropUrl {
    if (backdropPath == null || backdropPath!.isEmpty) return posterUrl;
    if (backdropPath!.startsWith('http')) return backdropPath!;
    return 'https://image.tmdb.org/t/p/w1280$backdropPath';
  }

  String get ratingFormatted => voteAverage > 0 ? voteAverage.toStringAsFixed(1) : 'NR';

  factory GaiaFlixItem.fromJson(Map<String, dynamic> json, {String defaultMediaType = 'movie'}) {
    final title = (json['title'] ?? json['name'] ?? '').toString();
    final origTitle = (json['original_title'] ?? json['original_name'] ?? '').toString();
    final mType = (json['media_type'] ?? defaultMediaType).toString();
    final rDate = (json['release_date'] ?? json['first_air_date'] ?? '').toString();

    List<int> gIds = [];
    if (json['genre_ids'] != null && json['genre_ids'] is List) {
      gIds = (json['genre_ids'] as List).map((e) => int.tryParse(e.toString()) ?? 0).where((e) => e > 0).toList();
    } else if (json['genres'] != null && json['genres'] is List) {
      gIds = (json['genres'] as List).map((e) => int.tryParse(e['id']?.toString() ?? '0') ?? 0).where((e) => e > 0).toList();
    }

    return GaiaFlixItem(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id'].toString()) ?? 0,
      title: title,
      originalTitle: origTitle,
      overview: (json['overview'] ?? '').toString(),
      posterPath: json['poster_path']?.toString(),
      backdropPath: json['backdrop_path']?.toString(),
      mediaType: mType,
      releaseDate: rDate,
      voteAverage: (json['vote_average'] is num) ? (json['vote_average'] as num).toDouble() : double.tryParse(json['vote_average']?.toString() ?? '0') ?? 0.0,
      voteCount: json['vote_count'] is int ? json['vote_count'] : int.tryParse(json['vote_count']?.toString() ?? '0') ?? 0,
      popularity: (json['popularity'] is num) ? (json['popularity'] as num).toDouble() : double.tryParse(json['popularity']?.toString() ?? '0') ?? 0.0,
      genreIds: gIds,
      isJapaneseAnime: json['isJapaneseAnime'] == true,
      isCartoon: json['isCartoon'] == true,
    );
  }
}

/// Detailed Model for Movie / Series including seasons, cast, genres, etc.
class GaiaFlixDetail {
  final int id;
  final String title;
  final String overview;
  final String? posterPath;
  final String? backdropPath;
  final String mediaType;
  final String releaseDate;
  final int runtime; // in minutes
  final List<String> genres;
  final double voteAverage;
  final String status;
  final String? tagline;
  final List<GaiaFlixSeason> seasons;
  final List<GaiaFlixCastMember> cast;
  final List<GaiaFlixItem> recommendations;

  const GaiaFlixDetail({
    required this.id,
    required this.title,
    required this.overview,
    this.posterPath,
    this.backdropPath,
    required this.mediaType,
    required this.releaseDate,
    this.runtime = 0,
    this.genres = const [],
    this.voteAverage = 0.0,
    this.status = '',
    this.tagline,
    this.seasons = const [],
    this.cast = const [],
    this.recommendations = const [],
  });

  bool get isMovie => mediaType == 'movie';
  bool get isTv => mediaType == 'tv';

  String get posterUrl {
    if (posterPath == null || posterPath!.isEmpty) return '';
    if (posterPath!.startsWith('http')) return posterPath!;
    return 'https://image.tmdb.org/t/p/w500$posterPath';
  }

  String get backdropUrl {
    if (backdropPath == null || backdropPath!.isEmpty) return posterUrl;
    if (backdropPath!.startsWith('http')) return backdropPath!;
    return 'https://image.tmdb.org/t/p/w1280$backdropPath';
  }

  String get ratingFormatted => voteAverage > 0 ? voteAverage.toStringAsFixed(1) : 'NR';

  String get formattedRuntime {
    if (runtime <= 0) return '';
    final hours = runtime ~/ 60;
    final mins = runtime % 60;
    if (hours > 0) return '${hours}h ${mins}m';
    return '${mins}m';
  }

  String get year {
    if (releaseDate.isEmpty) return '';
    final parts = releaseDate.split('-');
    return parts.isNotEmpty ? parts[0] : '';
  }

  factory GaiaFlixDetail.fromJson(Map<String, dynamic> json, String mediaType) {
    final title = (json['title'] ?? json['name'] ?? '').toString();
    final rDate = (json['release_date'] ?? json['first_air_date'] ?? '').toString();

    List<String> genreList = [];
    if (json['genres'] != null && json['genres'] is List) {
      genreList = (json['genres'] as List)
          .map((g) => (g['name'] ?? '').toString())
          .where((s) => s.isNotEmpty)
          .toList();
    }

    List<GaiaFlixSeason> seasonsList = [];
    if (json['seasons'] != null && json['seasons'] is List) {
      seasonsList = (json['seasons'] as List)
          .map((s) => GaiaFlixSeason.fromJson(s))
          .where((s) => s.seasonNumber > 0)
          .toList();
    }

    List<GaiaFlixCastMember> castList = [];
    if (json['credits'] != null && json['credits']['cast'] != null) {
      final castRaw = json['credits']['cast'] as List;
      castList = castRaw.take(15).map((c) => GaiaFlixCastMember.fromJson(c)).toList();
    }

    List<GaiaFlixItem> recsList = [];
    if (json['recommendations'] != null && json['recommendations']['results'] != null) {
      final recsRaw = json['recommendations']['results'] as List;
      recsList = recsRaw.take(10).map((r) => GaiaFlixItem.fromJson(r, defaultMediaType: mediaType)).toList();
    }

    int duration = 0;
    if (json['runtime'] is int) {
      duration = json['runtime'];
    } else if (json['episode_run_time'] != null && (json['episode_run_time'] as List).isNotEmpty) {
      duration = int.tryParse(json['episode_run_time'][0].toString()) ?? 0;
    }

    return GaiaFlixDetail(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id'].toString()) ?? 0,
      title: title,
      overview: (json['overview'] ?? '').toString(),
      posterPath: json['poster_path']?.toString(),
      backdropPath: json['backdrop_path']?.toString(),
      mediaType: mediaType,
      releaseDate: rDate,
      runtime: duration,
      genres: genreList,
      voteAverage: (json['vote_average'] is num) ? (json['vote_average'] as num).toDouble() : 0.0,
      status: (json['status'] ?? '').toString(),
      tagline: json['tagline']?.toString(),
      seasons: seasonsList,
      cast: castList,
      recommendations: recsList,
    );
  }
}

/// Model for a TV series Season
class GaiaFlixSeason {
  final int id;
  final int seasonNumber;
  final String name;
  final int episodeCount;
  final String? posterPath;
  final String? overview;

  const GaiaFlixSeason({
    required this.id,
    required this.seasonNumber,
    required this.name,
    this.episodeCount = 0,
    this.posterPath,
    this.overview,
  });

  factory GaiaFlixSeason.fromJson(Map<String, dynamic> json) {
    return GaiaFlixSeason(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id'].toString()) ?? 0,
      seasonNumber: json['season_number'] is int ? json['season_number'] : int.tryParse(json['season_number'].toString()) ?? 0,
      name: (json['name'] ?? 'Season ${json['season_number']}').toString(),
      episodeCount: json['episode_count'] is int ? json['episode_count'] : int.tryParse(json['episode_count'].toString()) ?? 0,
      posterPath: json['poster_path']?.toString(),
      overview: json['overview']?.toString(),
    );
  }
}

/// Model for an Episode
class GaiaFlixEpisode {
  final int id;
  final int episodeNumber;
  final int seasonNumber;
  final String name;
  final String overview;
  final String? stillPath;
  final String? airDate;
  final double voteAverage;

  const GaiaFlixEpisode({
    required this.id,
    required this.episodeNumber,
    required this.seasonNumber,
    required this.name,
    required this.overview,
    this.stillPath,
    this.airDate,
    this.voteAverage = 0.0,
  });

  String get stillUrl {
    if (stillPath == null || stillPath!.isEmpty) return '';
    if (stillPath!.startsWith('http')) return stillPath!;
    return 'https://image.tmdb.org/t/p/w500$stillPath';
  }

  factory GaiaFlixEpisode.fromJson(Map<String, dynamic> json) {
    return GaiaFlixEpisode(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id'].toString()) ?? 0,
      episodeNumber: json['episode_number'] is int ? json['episode_number'] : int.tryParse(json['episode_number'].toString()) ?? 0,
      seasonNumber: json['season_number'] is int ? json['season_number'] : int.tryParse(json['season_number'].toString()) ?? 1,
      name: (json['name'] ?? 'Episode ${json['episode_number']}').toString(),
      overview: (json['overview'] ?? '').toString(),
      stillPath: json['still_path']?.toString(),
      airDate: json['air_date']?.toString(),
      voteAverage: (json['vote_average'] is num) ? (json['vote_average'] as num).toDouble() : 0.0,
    );
  }
}

/// Model for Cast & Crew
class GaiaFlixCastMember {
  final int id;
  final String name;
  final String character;
  final String? profilePath;

  const GaiaFlixCastMember({
    required this.id,
    required this.name,
    required this.character,
    this.profilePath,
  });

  String get profileUrl {
    if (profilePath == null || profilePath!.isEmpty) return '';
    return 'https://image.tmdb.org/t/p/w185$profilePath';
  }

  factory GaiaFlixCastMember.fromJson(Map<String, dynamic> json) {
    return GaiaFlixCastMember(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id'].toString()) ?? 0,
      name: (json['name'] ?? '').toString(),
      character: (json['character'] ?? '').toString(),
      profilePath: json['profile_path']?.toString(),
    );
  }
}

/// Model for Live Sports Event from BinTV
class GaiaFlixSportsEvent {
  final String id;
  final String title;
  final String category;
  final String poster;
  final String status;
  final bool isLive;
  final String? homeTeam;
  final String? awayTeam;
  final List<GaiaFlixSportsStream> sources;

  const GaiaFlixSportsEvent({
    required this.id,
    required this.title,
    required this.category,
    this.poster = '',
    this.status = 'live',
    this.isLive = true,
    this.homeTeam,
    this.awayTeam,
    this.sources = const [],
  });

  factory GaiaFlixSportsEvent.fromJson(Map<String, dynamic> json, {String fallbackStatus = 'live'}) {
    final title = (json['name'] ?? json['title'] ?? '').toString().trim();
    final st = (json['status'] ?? fallbackStatus).toString();
    final isLv = st.toLowerCase() == 'live';

    String? home;
    String? away;
    final versus = title.split(RegExp(r'\s+(?:vs\.?|v|@)\s+', caseSensitive: false));
    if (versus.length == 2) {
      home = versus[0].trim();
      away = versus[1].trim();
    }

    List<GaiaFlixSportsStream> streams = [];
    if (json['streams'] != null && json['streams'] is List) {
      final list = json['streams'] as List;
      for (int i = 0; i < list.length; i++) {
        final s = list[i];
        final url = (s['url'] ?? '').toString();
        if (url.isNotEmpty) {
          streams.add(GaiaFlixSportsStream(
            embedUrl: url,
            name: (s['name'] ?? 'Feed ${i + 1}').toString(),
            language: (s['language'] ?? 'English').toString(),
            hd: RegExp(r'(?:hd|4k|1080|720)', caseSensitive: false).hasMatch(s['name']?.toString() ?? ''),
            streamNo: i + 1,
          ));
        }
      }
    }

    return GaiaFlixSportsEvent(
      id: (json['id'] ?? '').toString(),
      title: title,
      category: (json['category'] ?? 'Sports').toString(),
      poster: (json['poster'] ?? '').toString(),
      status: st,
      isLive: isLv,
      homeTeam: home,
      awayTeam: away,
      sources: streams,
    );
  }
}

/// Model for a live sports stream source
class GaiaFlixSportsStream {
  final String embedUrl;
  final String name;
  final String language;
  final bool hd;
  final int streamNo;

  const GaiaFlixSportsStream({
    required this.embedUrl,
    required this.name,
    this.language = 'English',
    this.hd = false,
    this.streamNo = 1,
  });
}

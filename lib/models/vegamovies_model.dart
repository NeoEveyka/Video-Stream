/// Model classes for VegaMovies scraper plugin & Go Server stream integration
class VegaMovieItem {
  final String id;
  final String title;
  final String url;
  final String posterUrl;
  final String date;
  final String category;

  const VegaMovieItem({
    required this.id,
    required this.title,
    required this.url,
    required this.posterUrl,
    this.date = '',
    this.category = 'Movie',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'url': url,
        'posterUrl': posterUrl,
        'date': date,
        'category': category,
      };

  factory VegaMovieItem.fromJson(Map<String, dynamic> json) => VegaMovieItem(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        url: json['url']?.toString() ?? '',
        posterUrl: json['posterUrl']?.toString() ?? '',
        date: json['date']?.toString() ?? '',
        category: json['category']?.toString() ?? 'Movie',
      );
}

class VegaEpisode {
  final String seasonNumber;
  final String episodeNumber;
  final String title;
  final String fileToken;
  final String playableUrl;

  const VegaEpisode({
    required this.seasonNumber,
    required this.episodeNumber,
    required this.title,
    this.fileToken = '',
    this.playableUrl = '',
  });

  Map<String, dynamic> toJson() => {
        'season_number': seasonNumber,
        'episode_number': episodeNumber,
        'title': title,
        'file_token': fileToken,
        'playable_url': playableUrl,
      };

  factory VegaEpisode.fromJson(Map<String, dynamic> json) => VegaEpisode(
        seasonNumber: json['season_number']?.toString() ?? '',
        episodeNumber: json['episode_number']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        fileToken: json['file_token']?.toString() ?? '',
        playableUrl: json['playable_url']?.toString() ?? '',
      );
}

class VegaSeason {
  final String seasonNumber;
  final String title;
  final List<VegaEpisode> episodes;

  const VegaSeason({
    required this.seasonNumber,
    required this.title,
    required this.episodes,
  });

  Map<String, dynamic> toJson() => {
        'season_number': seasonNumber,
        'title': title,
        'episodes': episodes.map((e) => e.toJson()).toList(),
      };

  factory VegaSeason.fromJson(Map<String, dynamic> json) => VegaSeason(
        seasonNumber: json['season_number']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        episodes: (json['episodes'] as List<dynamic>? ?? [])
            .map((e) => VegaEpisode.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class VegaMovieQualityLink {
  final String quality;
  final String size;
  final String downloadUrl;
  final String buttonText;
  final String format;

  const VegaMovieQualityLink({
    required this.quality,
    required this.size,
    required this.downloadUrl,
    this.buttonText = 'Download',
    this.format = 'MKV',
  });

  Map<String, dynamic> toJson() => {
        'quality': quality,
        'size': size,
        'downloadUrl': downloadUrl,
        'buttonText': buttonText,
        'format': format,
      };

  factory VegaMovieQualityLink.fromJson(Map<String, dynamic> json) =>
      VegaMovieQualityLink(
        quality: json['quality']?.toString() ?? '',
        size: json['size']?.toString() ?? '',
        downloadUrl: json['downloadUrl']?.toString() ?? '',
        buttonText: json['buttonText']?.toString() ?? 'Download',
        format: json['format']?.toString() ?? 'MKV',
      );
}

class VegaMovieDetail {
  final VegaMovieItem movie;
  final String synopsis;
  final String imdbRating;
  final String releaseYear;
  final String language;
  final String runtime;
  final String quality;
  final List<String> genres;
  final List<String> screenshots;
  final List<VegaMovieQualityLink> qualityLinks;
  final String? directStreamUrl;
  final Map<String, String>? streamQualities;
  final Map<String, String>? streamHeaders;
  final List<VegaSeason> seasons;

  const VegaMovieDetail({
    required this.movie,
    this.synopsis = '',
    this.imdbRating = '',
    this.releaseYear = '',
    this.language = '',
    this.runtime = '',
    this.quality = '',
    this.genres = const [],
    this.screenshots = const [],
    this.qualityLinks = const [],
    this.directStreamUrl,
    this.streamQualities,
    this.streamHeaders,
    this.seasons = const [],
  });

  bool get isSeries => seasons.isNotEmpty || movie.category.toLowerCase().contains('series') || movie.title.toLowerCase().contains('season');
  bool get hasDirectStream => directStreamUrl != null && directStreamUrl!.isNotEmpty;
}

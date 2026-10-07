/// Model classes for VegaMovies scraper plugin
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
  });
}

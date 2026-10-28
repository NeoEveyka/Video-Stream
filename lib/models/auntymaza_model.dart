import '../models/link_model.dart';

/// Model for a single AuntyMaza Video Item
class AuntyMazaVideoItem {
  final String id;
  final String title;
  final String url;
  final String posterUrl;
  final String duration;
  final String quality;
  final String views;
  final String rating;
  final List<String> categories;
  final List<String> tags;
  final String directStreamUrl;

  const AuntyMazaVideoItem({
    required this.id,
    required this.title,
    required this.url,
    required this.posterUrl,
    this.duration = '',
    this.quality = 'HD',
    this.views = '',
    this.rating = '',
    this.categories = const [],
    this.tags = const [],
    this.directStreamUrl = '',
  });

  AuntyMazaVideoItem copyWith({
    String? id,
    String? title,
    String? url,
    String? posterUrl,
    String? duration,
    String? quality,
    String? views,
    String? rating,
    List<String>? categories,
    List<String>? tags,
    String? directStreamUrl,
  }) {
    return AuntyMazaVideoItem(
      id: id ?? this.id,
      title: title ?? this.title,
      url: url ?? this.url,
      posterUrl: posterUrl ?? this.posterUrl,
      duration: duration ?? this.duration,
      quality: quality ?? this.quality,
      views: views ?? this.views,
      rating: rating ?? this.rating,
      categories: categories ?? this.categories,
      tags: tags ?? this.tags,
      directStreamUrl: directStreamUrl ?? this.directStreamUrl,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'url': url,
        'posterUrl': posterUrl,
        'duration': duration,
        'quality': quality,
        'views': views,
        'rating': rating,
        'categories': categories,
        'tags': tags,
        'directStreamUrl': directStreamUrl,
      };

  factory AuntyMazaVideoItem.fromJson(Map<String, dynamic> json) =>
      AuntyMazaVideoItem(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? 'AuntyMaza Video',
        url: json['url']?.toString() ?? '',
        posterUrl: json['posterUrl']?.toString() ?? '',
        duration: json['duration']?.toString() ?? '',
        quality: json['quality']?.toString() ?? 'HD',
        views: json['views']?.toString() ?? '',
        rating: json['rating']?.toString() ?? '',
        categories: (json['categories'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        tags: (json['tags'] as List?)?.map((e) => e.toString()).toList() ??
            const [],
        directStreamUrl: json['directStreamUrl']?.toString() ?? '',
      );

  LinkModel toLinkModel(String userId, {String? streamUrl, String? description}) {
    final effectiveStream = (streamUrl != null && streamUrl.isNotEmpty && streamUrl != url)
        ? streamUrl
        : (directStreamUrl.isNotEmpty && directStreamUrl != url ? directStreamUrl : null);
    return LinkModel(
      id: id.isNotEmpty
          ? 'auntymaza_$id'
          : 'auntymaza_${DateTime.now().millisecondsSinceEpoch}',
      userId: userId,
      title: title.isNotEmpty ? title : 'AuntyMaza Video',
      description: description ?? 'AuntyMaza Stream • $duration • $views',
      originalUrl: url,
      extractedMp4Url: effectiveStream != null && effectiveStream.isNotEmpty ? effectiveStream : null,
      thumbnailUrl: posterUrl,
      category: '18+ / Adult',
      duration: duration.isNotEmpty ? duration : null,
      createdAt: DateTime.now(),
      extractedAt: (effectiveStream != null && effectiveStream.isNotEmpty) ? DateTime.now() : null,
    );
  }
}

/// Detailed Model for AuntyMaza video post
class AuntyMazaVideoDetail {
  final AuntyMazaVideoItem video;
  final String streamUrl;
  final String embedUrl;
  final String description;
  final String uploadDate;
  final List<String> tags;
  final List<String> categories;
  final List<AuntyMazaVideoItem> relatedVideos;
  final List<String> downloadLinks;

  const AuntyMazaVideoDetail({
    required this.video,
    this.streamUrl = '',
    this.embedUrl = '',
    this.description = '',
    this.uploadDate = '',
    this.tags = const [],
    this.categories = const [],
    this.relatedVideos = const [],
    this.downloadLinks = const [],
  });

  bool get hasDirectStream => streamUrl.isNotEmpty;
}

/// AuntyMaza Category Model
class AuntyMazaCategory {
  final String slug;
  final String title;
  final String url;
  final String thumbnailUrl;
  final int count;

  const AuntyMazaCategory({
    required this.slug,
    required this.title,
    required this.url,
    this.thumbnailUrl = '',
    this.count = 0,
  });

  static const List<AuntyMazaCategory> defaultCategories = [
    AuntyMazaCategory(
      slug: 'all',
      title: 'All Videos',
      url: 'https://auntymaza.co.im/',
    ),
    AuntyMazaCategory(
      slug: 'best-indian-porn-videos',
      title: 'Best Indian',
      url: 'https://auntymaza.co.im/category/best-indian-porn-videos/',
    ),
    AuntyMazaCategory(
      slug: 'viral-mms-porn',
      title: 'Viral MMS',
      url: 'https://auntymaza.co.im/category/viral-mms-porn/',
    ),
    AuntyMazaCategory(
      slug: 'doggy-fuck',
      title: 'Doggy Style',
      url: 'https://auntymaza.co.im/category/doggy-fuck/',
    ),
    AuntyMazaCategory(
      slug: 'latest-web-series',
      title: 'Web Series',
      url: 'https://auntymaza.co.im/category/latest-web-series/',
    ),
    AuntyMazaCategory(
      slug: 'desi-mms-video',
      title: 'Desi MMS',
      url: 'https://auntymaza.co.im/category/desi-mms-video/',
    ),
    AuntyMazaCategory(
      slug: 'desi-porn-videos',
      title: 'Desi Porn',
      url: 'https://auntymaza.co.im/category/desi-porn-videos/',
    ),
    AuntyMazaCategory(
      slug: 'actress-porn-video',
      title: 'Actress Hot',
      url: 'https://auntymaza.co.im/category/actress-porn-video/',
    ),
    AuntyMazaCategory(
      slug: 'mature',
      title: 'Mature Bhabhi',
      url: 'https://auntymaza.co.im/category/mature/',
    ),
    AuntyMazaCategory(
      slug: 'model-sex-video',
      title: 'Model Hot',
      url: 'https://auntymaza.co.im/category/model-sex-video/',
    ),
    AuntyMazaCategory(
      slug: 'lesbian',
      title: 'Lesbian',
      url: 'https://auntymaza.co.im/category/lesbian/',
    ),
    AuntyMazaCategory(
      slug: 'ibamovies',
      title: 'Ibamovies',
      url: 'https://auntymaza.co.im/category/ibamovies/',
    ),
  ];
}

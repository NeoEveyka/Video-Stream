import '../models/link_model.dart';

/// Model for a single PimpBunny Video Item
class PimpbunnyVideoItem {
  final String id;
  final String title;
  final String url;
  final String posterUrl;
  final String previewVideoUrl;
  final String duration;
  final String quality;
  final String views;
  final String rating;
  final String uploader;
  final String directStreamUrl;
  final Map<String, String>? qualities;
  final List<String> categories;
  final List<String> tags;

  const PimpbunnyVideoItem({
    required this.id,
    required this.title,
    required this.url,
    required this.posterUrl,
    this.previewVideoUrl = '',
    this.duration = '',
    this.quality = 'HD',
    this.views = '',
    this.rating = '',
    this.uploader = '',
    this.directStreamUrl = '',
    this.qualities,
    this.categories = const [],
    this.tags = const [],
  });

  PimpbunnyVideoItem copyWith({
    String? id,
    String? title,
    String? url,
    String? posterUrl,
    String? previewVideoUrl,
    String? duration,
    String? quality,
    String? views,
    String? rating,
    String? uploader,
    String? directStreamUrl,
    Map<String, String>? qualities,
    List<String>? categories,
    List<String>? tags,
  }) {
    return PimpbunnyVideoItem(
      id: id ?? this.id,
      title: title ?? this.title,
      url: url ?? this.url,
      posterUrl: posterUrl ?? this.posterUrl,
      previewVideoUrl: previewVideoUrl ?? this.previewVideoUrl,
      duration: duration ?? this.duration,
      quality: quality ?? this.quality,
      views: views ?? this.views,
      rating: rating ?? this.rating,
      uploader: uploader ?? this.uploader,
      directStreamUrl: directStreamUrl ?? this.directStreamUrl,
      qualities: qualities ?? this.qualities,
      categories: categories ?? this.categories,
      tags: tags ?? this.tags,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'url': url,
        'posterUrl': posterUrl,
        'previewVideoUrl': previewVideoUrl,
        'duration': duration,
        'quality': quality,
        'views': views,
        'rating': rating,
        'uploader': uploader,
        'directStreamUrl': directStreamUrl,
        'qualities': qualities,
        'categories': categories,
        'tags': tags,
      };

  factory PimpbunnyVideoItem.fromJson(Map<String, dynamic> json) =>
      PimpbunnyVideoItem(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? 'PimpBunny Video',
        url: json['url']?.toString() ?? '',
        posterUrl: json['posterUrl']?.toString() ?? '',
        previewVideoUrl: json['previewVideoUrl']?.toString() ?? '',
        duration: json['duration']?.toString() ?? '',
        quality: json['quality']?.toString() ?? 'HD',
        views: json['views']?.toString() ?? '',
        rating: json['rating']?.toString() ?? '',
        uploader: json['uploader']?.toString() ?? '',
        directStreamUrl: json['directStreamUrl']?.toString() ?? '',
        qualities: json['qualities'] != null
            ? Map<String, String>.from(json['qualities'] as Map)
            : null,
        categories: (json['categories'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        tags: (json['tags'] as List?)?.map((e) => e.toString()).toList() ??
            const [],
      );

  LinkModel toLinkModel(String userId, {String? streamUrl, String? description}) {
    final effectiveStream = (streamUrl != null && streamUrl.isNotEmpty && streamUrl != url)
        ? streamUrl
        : (directStreamUrl.isNotEmpty && directStreamUrl != url ? directStreamUrl : null);
    return LinkModel(
      id: id.isNotEmpty ? 'pimpbunny_$id' : 'pimpbunny_${DateTime.now().millisecondsSinceEpoch}',
      userId: userId,
      title: title.isNotEmpty ? title : 'PimpBunny Video',
      description: description ?? 'PimpBunny Stream • $duration • $views${uploader.isNotEmpty ? ' • $uploader' : ''}',
      originalUrl: url,
      extractedMp4Url: (effectiveStream != null && effectiveStream.isNotEmpty) ? effectiveStream : null,
      thumbnailUrl: posterUrl,
      category: '18+ / Adult',
      duration: duration.isNotEmpty ? duration : null,
      createdAt: DateTime.now(),
      extractedAt: (effectiveStream != null && effectiveStream.isNotEmpty) ? DateTime.now() : null,
    );
  }
}

/// Detailed Model for PimpBunny video post
class PimpbunnyVideoDetail {
  final PimpbunnyVideoItem video;
  final String streamUrl;
  final Map<String, String> qualities;
  final String description;
  final String uploader;
  final String views;
  final String rating;
  final String duration;
  final List<String> tags;
  final List<String> categories;
  final List<PimpbunnyVideoItem> relatedVideos;

  const PimpbunnyVideoDetail({
    required this.video,
    this.streamUrl = '',
    this.qualities = const {},
    this.description = '',
    this.uploader = '',
    this.views = '',
    this.rating = '',
    this.duration = '',
    this.tags = const [],
    this.categories = const [],
    this.relatedVideos = const [],
  });

  bool get hasDirectStream => streamUrl.isNotEmpty;
}

/// PimpBunny Category Model
class PimpbunnyCategory {
  final String slug;
  final String title;
  final String filter;

  const PimpbunnyCategory({
    required this.slug,
    required this.title,
    this.filter = '',
  });

  static const List<PimpbunnyCategory> defaultCategories = [
    PimpbunnyCategory(slug: '', title: 'All Videos', filter: ''),
    PimpbunnyCategory(slug: 'trending', title: 'Trending', filter: 'trending'),
    PimpbunnyCategory(slug: 'most-viewed', title: 'Most Viewed', filter: 'video_viewed'),
    PimpbunnyCategory(slug: 'top-rated', title: 'Best Rated', filter: 'rating'),
    PimpbunnyCategory(slug: 'exclusive', title: 'Exclusive'),
    PimpbunnyCategory(slug: '4k', title: '4K UHD'),
    PimpbunnyCategory(slug: 'bbc', title: 'BBC'),
    PimpbunnyCategory(slug: 'milf', title: 'MILF'),
    PimpbunnyCategory(slug: 'big-boobs', title: 'Big Boobs'),
    PimpbunnyCategory(slug: 'blowjob', title: 'Blowjob'),
    PimpbunnyCategory(slug: 'anal', title: 'Anal'),
    PimpbunnyCategory(slug: 'lesbian', title: 'Lesbian'),
    PimpbunnyCategory(slug: 'threesome', title: 'Threesome'),
    PimpbunnyCategory(slug: 'deep-throat', title: 'Deep Throat'),
    PimpbunnyCategory(slug: 'cosplay', title: 'Cosplay'),
    PimpbunnyCategory(slug: 'asian', title: 'Asian'),
    PimpbunnyCategory(slug: 'pawg', title: 'PAWG'),
    PimpbunnyCategory(slug: 'double-penetration', title: 'Double Penetration'),
    PimpbunnyCategory(slug: 'fetish', title: 'Fetish'),
    PimpbunnyCategory(slug: 'striptease', title: 'Striptease'),
    PimpbunnyCategory(slug: 'seduction', title: 'Seduction'),
    PimpbunnyCategory(slug: 'masturbation', title: 'Masturbation'),
    PimpbunnyCategory(slug: 'sex', title: 'Sex'),
    PimpbunnyCategory(slug: 'bunnies', title: 'Bunnies'),
  ];
}

import '../models/link_model.dart';

/// Model for a single Pornhub Video Item
class PornhubVideoItem {
  final String id;
  final String title;
  final String url;
  final String posterUrl;
  final String duration;
  final String quality;
  final String views;
  final String rating;
  final String uploader;
  final String directStreamUrl;
  final Map<String, String>? qualities;
  final List<String> categories;
  final List<String> tags;

  const PornhubVideoItem({
    required this.id,
    required this.title,
    required this.url,
    required this.posterUrl,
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

  PornhubVideoItem copyWith({
    String? id,
    String? title,
    String? url,
    String? posterUrl,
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
    return PornhubVideoItem(
      id: id ?? this.id,
      title: title ?? this.title,
      url: url ?? this.url,
      posterUrl: posterUrl ?? this.posterUrl,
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

  factory PornhubVideoItem.fromJson(Map<String, dynamic> json) =>
      PornhubVideoItem(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? 'Pornhub Video',
        url: json['url']?.toString() ?? '',
        posterUrl: json['posterUrl']?.toString() ?? '',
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

  LinkModel toLinkModel(
    String userId, {
    String? streamUrl,
    String? description,
    String? uploadDate,
  }) {
    final effectiveStream = (streamUrl != null && streamUrl.isNotEmpty && streamUrl != url)
        ? streamUrl
        : (directStreamUrl.isNotEmpty && directStreamUrl != url ? directStreamUrl : null);
    final parts = <String>[
      'Pornhub',
      if (duration.isNotEmpty) duration,
      if (views.isNotEmpty) views,
      if (uploader.isNotEmpty) uploader,
    ];
    return LinkModel(
      id: id.isNotEmpty ? 'pornhub_$id' : 'pornhub_${DateTime.now().millisecondsSinceEpoch}',
      userId: userId,
      userName: uploader.isNotEmpty ? uploader : 'Pornhub',
      title: title.isNotEmpty ? title : 'Pornhub Video',
      description: (description != null && description.trim().isNotEmpty)
          ? description
          : parts.join(' • '),
      originalUrl: url,
      extractedMp4Url: (effectiveStream != null && effectiveStream.isNotEmpty) ? effectiveStream : null,
      thumbnailUrl: posterUrl,
      category: categories.isNotEmpty ? categories.first : '18+ / Adult',
      views: LinkModel.parseCompactCount(views),
      duration: duration.isNotEmpty ? duration : null,
      videoUploadDate: (uploadDate != null && uploadDate.trim().isNotEmpty) ? uploadDate.trim() : null,
      createdAt: DateTime.now(),
      extractedAt: (effectiveStream != null && effectiveStream.isNotEmpty) ? DateTime.now() : null,
    );
  }
}

/// Detailed Model for Pornhub video post
class PornhubVideoDetail {
  final PornhubVideoItem video;
  final String streamUrl;
  final Map<String, String> qualities;
  final String description;
  final String uploader;
  final String views;
  final String rating;
  final String duration;
  final List<String> tags;
  final List<String> categories;
  final List<PornhubVideoItem> relatedVideos;

  const PornhubVideoDetail({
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

/// Pornhub Category Model
class PornhubCategory {
  final String slug;
  final String title;
  final String filter;

  const PornhubCategory({
    required this.slug,
    required this.title,
    this.filter = '',
  });

  static const List<PornhubCategory> defaultCategories = [
    PornhubCategory(slug: '', title: 'All Videos', filter: ''),
    PornhubCategory(slug: 'trending', title: 'Trending', filter: 'ht'),
    PornhubCategory(slug: 'most-viewed', title: 'Most Viewed', filter: 'mv'),
    PornhubCategory(slug: 'top-rated', title: 'Top Rated', filter: 'tr'),
    PornhubCategory(slug: 'indian', title: 'Indian'),
    PornhubCategory(slug: 'desi', title: 'Desi'),
    PornhubCategory(slug: 'hd', title: 'HD 1080p'),
    PornhubCategory(slug: 'amateur', title: 'Amateur'),
    PornhubCategory(slug: 'verified-amateurs', title: 'Verified Amateurs'),
    PornhubCategory(slug: 'pov', title: 'POV'),
    PornhubCategory(slug: 'blowjob', title: 'Blowjob'),
    PornhubCategory(slug: 'lesbian', title: 'Lesbian'),
    PornhubCategory(slug: 'milf', title: 'MILF'),
    PornhubCategory(slug: 'teen', title: 'Teen'),
    PornhubCategory(slug: 'threesome', title: 'Threesome'),
    PornhubCategory(slug: 'anal', title: 'Anal'),
    PornhubCategory(slug: 'mature', title: 'Mature'),
    PornhubCategory(slug: 'japanese', title: 'Japanese'),
  ];
}


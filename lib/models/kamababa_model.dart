import '../models/link_model.dart';
import '../services/watch_history_service.dart';

/// Model for a single KamaBaba Video Card / Item
class KamaBabaVideoItem {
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

  const KamaBabaVideoItem({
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

  KamaBabaVideoItem copyWith({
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
    return KamaBabaVideoItem(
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

  factory KamaBabaVideoItem.fromJson(Map<String, dynamic> json) =>
      KamaBabaVideoItem(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? 'KamaBaba Video',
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

  LinkModel toLinkModel(
    String userId, {
    String? streamUrl,
    String? description,
    String? uploadDate,
  }) {
    final effectiveStream = (streamUrl != null && streamUrl.isNotEmpty)
        ? streamUrl
        : (directStreamUrl.isNotEmpty ? directStreamUrl : url);
    final parts = <String>[
      'KamaBaba',
      if (duration.isNotEmpty) duration,
      if (views.isNotEmpty) '$views views',
    ];
    return LinkModel(
      id: id.isNotEmpty ? 'kamababa_$id' : 'kamababa_${DateTime.now().millisecondsSinceEpoch}',
      userId: userId,
      userName: 'KamaBaba',
      title: title.isNotEmpty ? title : 'KamaBaba Video',
      description: (description != null && description.trim().isNotEmpty)
          ? description
          : parts.join(' • '),
      originalUrl: url,
      extractedMp4Url: effectiveStream.isNotEmpty ? effectiveStream : null,
      thumbnailUrl: posterUrl,
      category: categories.isNotEmpty ? categories.first : 'Desi',
      views: LinkModel.parseCompactCount(views),
      duration: duration.isNotEmpty ? duration : null,
      videoUploadDate: (uploadDate != null && uploadDate.trim().isNotEmpty) ? uploadDate.trim() : null,
      createdAt: DateTime.now(),
      extractedAt: effectiveStream.isNotEmpty ? DateTime.now() : null,
    );
  }

  WatchEntry toWatchEntry({int positionMs = 0, int totalDurationMs = 0, String? streamUrl}) {
    final effectiveStream = (streamUrl != null && streamUrl.isNotEmpty)
        ? streamUrl
        : (directStreamUrl.isNotEmpty ? directStreamUrl : url);
    return WatchEntry(
      linkId: id.isNotEmpty ? 'kamababa_$id' : 'kamababa_${DateTime.now().millisecondsSinceEpoch}',
      watchedAt: DateTime.now(),
      title: title.isNotEmpty ? title : 'KamaBaba Video',
      thumbnailUrl: posterUrl,
      originalUrl: url,
      extractedMp4Url: effectiveStream,
      category: categories.isNotEmpty ? categories.first : 'KamaBaba',
      positionMs: positionMs,
      totalDurationMs: totalDurationMs,
      isTemp: false,
    );
  }
}

/// Detailed Model for a Single KamaBaba Video with Direct Streams & Related Videos
class KamaBabaVideoDetail {
  final KamaBabaVideoItem video;
  final String streamUrl;
  final String embedUrl;
  final String description;
  final String uploadDate;
  final String author;
  final List<String> tags;
  final List<String> categories;
  final List<KamaBabaVideoItem> relatedVideos;

  const KamaBabaVideoDetail({
    required this.video,
    required this.streamUrl,
    this.embedUrl = '',
    this.description = '',
    this.uploadDate = '',
    this.author = 'KamaBaba',
    this.tags = const [],
    this.categories = const [],
    this.relatedVideos = const [],
  });

  bool get hasDirectStream => streamUrl.isNotEmpty && streamUrl.startsWith('http');
}

/// Model for KamaBaba Category
class KamaBabaCategory {
  final String slug;
  final String title;
  final String url;
  final String thumbnailUrl;
  final String count;

  const KamaBabaCategory({
    required this.slug,
    required this.title,
    required this.url,
    this.thumbnailUrl = '',
    this.count = '',
  });

  Map<String, dynamic> toJson() => {
        'slug': slug,
        'title': title,
        'url': url,
        'thumbnailUrl': thumbnailUrl,
        'count': count,
      };

  factory KamaBabaCategory.fromJson(Map<String, dynamic> json) =>
      KamaBabaCategory(
        slug: json['slug']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        url: json['url']?.toString() ?? '',
        thumbnailUrl: json['thumbnailUrl']?.toString() ?? '',
        count: json['count']?.toString() ?? '',
      );
}

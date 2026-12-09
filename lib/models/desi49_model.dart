import '../models/link_model.dart';

/// Model for a single Desi49 Video Item
class Desi49VideoItem {
  final String id;
  final String title;
  final String url;
  final String posterUrl;
  final String duration;
  final String quality;
  final String views;
  final List<String> categories;
  final List<String> tags;
  final String directStreamUrl;

  const Desi49VideoItem({
    required this.id,
    required this.title,
    required this.url,
    required this.posterUrl,
    this.duration = '',
    this.quality = 'HD',
    this.views = '',
    this.categories = const [],
    this.tags = const [],
    this.directStreamUrl = '',
  });

  Desi49VideoItem copyWith({
    String? id,
    String? title,
    String? url,
    String? posterUrl,
    String? duration,
    String? quality,
    String? views,
    List<String>? categories,
    List<String>? tags,
    String? directStreamUrl,
  }) {
    return Desi49VideoItem(
      id: id ?? this.id,
      title: title ?? this.title,
      url: url ?? this.url,
      posterUrl: posterUrl ?? this.posterUrl,
      duration: duration ?? this.duration,
      quality: quality ?? this.quality,
      views: views ?? this.views,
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
        'categories': categories,
        'tags': tags,
        'directStreamUrl': directStreamUrl,
      };

  factory Desi49VideoItem.fromJson(Map<String, dynamic> json) =>
      Desi49VideoItem(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? 'Desi49 Video',
        url: json['url']?.toString() ?? '',
        posterUrl: json['posterUrl']?.toString() ?? '',
        duration: json['duration']?.toString() ?? '',
        quality: json['quality']?.toString() ?? 'HD',
        views: json['views']?.toString() ?? '',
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
    final effectiveStream = (streamUrl != null && streamUrl.isNotEmpty && streamUrl != url)
        ? streamUrl
        : (directStreamUrl.isNotEmpty && directStreamUrl != url ? directStreamUrl : null);
    final parts = <String>[
      'Desi49',
      if (duration.isNotEmpty) duration,
      if (views.isNotEmpty) views,
    ];
    return LinkModel(
      id: id.isNotEmpty ? 'desi49_$id' : 'desi49_${DateTime.now().millisecondsSinceEpoch}',
      userId: userId,
      userName: 'Desi49',
      title: title.isNotEmpty ? title : 'Desi49 Video',
      description: (description != null && description.trim().isNotEmpty)
          ? description
          : parts.join(' • '),
      originalUrl: url,
      extractedMp4Url: effectiveStream != null && effectiveStream.isNotEmpty ? effectiveStream : null,
      thumbnailUrl: posterUrl,
      category: categories.isNotEmpty ? categories.first : 'Desi49',
      views: LinkModel.parseCompactCount(views),
      duration: duration.isNotEmpty ? duration : null,
      videoUploadDate: (uploadDate != null && uploadDate.trim().isNotEmpty) ? uploadDate.trim() : null,
      createdAt: DateTime.now(),
      extractedAt: (effectiveStream != null && effectiveStream.isNotEmpty) ? DateTime.now() : null,
    );
  }
}

/// Detailed Model for Desi49 video post
class Desi49VideoDetail {
  final Desi49VideoItem video;
  final String streamUrl;
  final String embedUrl;
  final String description;
  final String uploadDate;
  final List<String> tags;
  final List<String> categories;
  final List<Desi49VideoItem> relatedVideos;

  const Desi49VideoDetail({
    required this.video,
    this.streamUrl = '',
    this.embedUrl = '',
    this.description = '',
    this.uploadDate = '',
    this.tags = const [],
    this.categories = const [],
    this.relatedVideos = const [],
  });

  bool get hasDirectStream => streamUrl.isNotEmpty;
}

/// Desi49 Category Model
class Desi49Category {
  final String slug;
  final String title;
  final String url;
  final String thumbnailUrl;
  final int count;

  const Desi49Category({
    required this.slug,
    required this.title,
    required this.url,
    this.thumbnailUrl = '',
    this.count = 0,
  });
}

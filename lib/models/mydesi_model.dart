import '../models/link_model.dart';

/// Model for a single Mydesi Video Item
class MydesiVideoItem {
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

  const MydesiVideoItem({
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

  MydesiVideoItem copyWith({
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
    return MydesiVideoItem(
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

  factory MydesiVideoItem.fromJson(Map<String, dynamic> json) =>
      MydesiVideoItem(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? 'Mydesi Video',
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
      'MyDesi',
      if (duration.isNotEmpty) duration,
      if (views.isNotEmpty) views,
    ];
    return LinkModel(
      id: id.isNotEmpty ? 'mydesi_$id' : 'mydesi_${DateTime.now().millisecondsSinceEpoch}',
      userId: userId,
      userName: 'MyDesi',
      title: title.isNotEmpty ? title : 'Mydesi Video',
      description: (description != null && description.trim().isNotEmpty)
          ? description
          : parts.join(' • '),
      originalUrl: url,
      extractedMp4Url: effectiveStream != null && effectiveStream.isNotEmpty ? effectiveStream : null,
      thumbnailUrl: posterUrl,
      category: categories.isNotEmpty ? categories.first : 'MyDesi',
      views: LinkModel.parseCompactCount(views),
      duration: duration.isNotEmpty ? duration : null,
      videoUploadDate: (uploadDate != null && uploadDate.trim().isNotEmpty) ? uploadDate.trim() : null,
      createdAt: DateTime.now(),
      extractedAt: (effectiveStream != null && effectiveStream.isNotEmpty) ? DateTime.now() : null,
    );
  }
}

/// Detailed Model for Mydesi video post
class MydesiVideoDetail {
  final MydesiVideoItem video;
  final String streamUrl;
  final String embedUrl;
  final String description;
  final String uploadDate;
  final List<String> tags;
  final List<String> categories;
  final List<MydesiVideoItem> relatedVideos;

  const MydesiVideoDetail({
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

/// Mydesi Category Model
class MydesiCategory {
  final String slug;
  final String title;
  final String url;
  final String thumbnailUrl;
  final int count;

  const MydesiCategory({
    required this.slug,
    required this.title,
    required this.url,
    this.thumbnailUrl = '',
    this.count = 0,
  });
}

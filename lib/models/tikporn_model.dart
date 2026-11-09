import '../models/link_model.dart';

/// Model for a single TikPorn video item (TikTok-style short vertical video)
class TikPornVideoItem {
  final String id;
  final String title;
  final String url;
  final String posterUrl;
  final String duration;
  final String username;
  final String? extractedMp4Url;
  final String caption;
  final int likes;
  final int views;
  final List<String> categories;
  final List<String> tags;
  final String creatorSlug;
  final String creatorAvatarUrl;

  const TikPornVideoItem({
    required this.id,
    required this.title,
    required this.url,
    required this.posterUrl,
    this.duration = '',
    this.username = 'TikPorn User',
    this.extractedMp4Url,
    this.caption = '',
    this.likes = 0,
    this.views = 0,
    this.categories = const [],
    this.tags = const [],
    this.creatorSlug = '',
    this.creatorAvatarUrl = '',
  });

  TikPornVideoItem copyWith({
    String? id,
    String? title,
    String? url,
    String? posterUrl,
    String? duration,
    String? username,
    String? extractedMp4Url,
    String? caption,
    int? likes,
    int? views,
    List<String>? categories,
    List<String>? tags,
    String? creatorSlug,
    String? creatorAvatarUrl,
  }) {
    return TikPornVideoItem(
      id: id ?? this.id,
      title: title ?? this.title,
      url: url ?? this.url,
      posterUrl: posterUrl ?? this.posterUrl,
      duration: duration ?? this.duration,
      username: username ?? this.username,
      extractedMp4Url: extractedMp4Url ?? this.extractedMp4Url,
      caption: caption ?? this.caption,
      likes: likes ?? this.likes,
      views: views ?? this.views,
      categories: categories ?? this.categories,
      tags: tags ?? this.tags,
      creatorSlug: creatorSlug ?? this.creatorSlug,
      creatorAvatarUrl: creatorAvatarUrl ?? this.creatorAvatarUrl,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'url': url,
    'posterUrl': posterUrl,
    'duration': duration,
    'username': username,
    'extractedMp4Url': extractedMp4Url,
    'caption': caption,
    'likes': likes,
    'views': views,
    'categories': categories,
    'tags': tags,
    'creatorSlug': creatorSlug,
    'creatorAvatarUrl': creatorAvatarUrl,
  };

  factory TikPornVideoItem.fromJson(Map<String, dynamic> json) =>
      TikPornVideoItem(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? 'TikPorn Video',
        url: json['url']?.toString() ?? '',
        posterUrl: json['posterUrl']?.toString() ?? '',
        duration: json['duration']?.toString() ?? '',
        username: json['username']?.toString() ?? 'TikPorn User',
        extractedMp4Url: json['extractedMp4Url']?.toString(),
        caption: json['caption']?.toString() ?? '',
        likes: (json['likes'] as num?)?.toInt() ?? 0,
        views: (json['views'] as num?)?.toInt() ?? 0,
        categories: (json['categories'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        tags: (json['tags'] as List?)?.map((e) => e.toString()).toList() ??
            const [],
        creatorSlug: json['creatorSlug']?.toString() ?? '',
        creatorAvatarUrl: json['creatorAvatarUrl']?.toString() ?? '',
      );

  /// Convert to LinkModel for playback in VideoPlayerScreen
  LinkModel toLinkModel(String userId) {
    return LinkModel(
      id: 'tikporn_$id',
      userId: userId,
      userName: username,
      title: title.isNotEmpty ? title : 'TikPorn Reel',
      description: caption.isNotEmpty ? caption : title,
      originalUrl: url,
      extractedMp4Url: extractedMp4Url != null && extractedMp4Url!.isNotEmpty
          ? extractedMp4Url!
          : null,
      thumbnailUrl: posterUrl,
      category: '18+ / Adult',
      duration: duration.isNotEmpty ? duration : null,
      isPortrait: true,
      createdAt: DateTime.now(),
      extractedAt: (extractedMp4Url != null && extractedMp4Url!.isNotEmpty)
          ? DateTime.now()
          : null,
    );
  }
}

/// Detailed model for TikPorn video after extraction
class TikPornVideoDetail {
  final TikPornVideoItem video;
  final String streamUrl;
  final String caption;
  final String username;
  final int likes;
  final int views;
  final String duration;
  final List<String> tags;
  final List<String> categories;
  final List<TikPornVideoItem> relatedVideos;

  const TikPornVideoDetail({
    required this.video,
    this.streamUrl = '',
    this.caption = '',
    this.username = 'TikPorn User',
    this.likes = 0,
    this.views = 0,
    this.duration = '',
    this.tags = const [],
    this.categories = const [],
    this.relatedVideos = const [],
  });

  bool get hasDirectStream => streamUrl.isNotEmpty;
}

/// Model representing a Top Pornstar / Verified Creator for TikPorn Header Stories
class TikPornModelItem {
  final String id;
  final String name;
  final String avatarUrl;
  final String basePath;
  final int videoCount;
  final bool isVerified;

  const TikPornModelItem({
    required this.id,
    required this.name,
    required this.avatarUrl,
    required this.basePath,
    this.videoCount = 0,
    this.isVerified = true,
  });

  factory TikPornModelItem.fromJson(Map<String, dynamic> json) {
    return TikPornModelItem(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Model',
      avatarUrl: json['image']?.toString() ?? json['avatarUrl']?.toString() ?? '',
      basePath: json['basePath']?.toString() ?? '',
      videoCount: (json['videoCount'] as num?)?.toInt() ?? 0,
      isVerified: json['verified'] == true || true,
    );
  }
}

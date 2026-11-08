/// Models for HotPic.cc systematic album and media extraction
class HotPicAlbumItem {
  final String id;
  final String title;
  final String url;
  final String coverUrl;
  final bool hasVideo;
  final int photosCount;
  final int videosCount;
  final String likes;
  final String views;
  final String uploader;
  final String date;
  final List<String> tags;
  final String videoUrl;
  final bool isLocked;
  final String? lockReason;
  final int? releaseTimestamp;

  const HotPicAlbumItem({
    required this.id,
    required this.title,
    required this.url,
    required this.coverUrl,
    this.hasVideo = false,
    this.photosCount = 0,
    this.videosCount = 0,
    this.likes = '0',
    this.views = '0',
    this.uploader = '',
    this.date = '',
    this.tags = const [],
    this.videoUrl = '',
    this.isLocked = false,
    this.lockReason,
    this.releaseTimestamp,
  });

  HotPicAlbumItem copyWith({
    String? id,
    String? title,
    String? url,
    String? coverUrl,
    bool? hasVideo,
    int? photosCount,
    int? videosCount,
    String? likes,
    String? views,
    String? uploader,
    String? date,
    List<String>? tags,
    String? videoUrl,
    bool? isLocked,
    String? lockReason,
    int? releaseTimestamp,
  }) {
    return HotPicAlbumItem(
      id: id ?? this.id,
      title: title ?? this.title,
      url: url ?? this.url,
      coverUrl: coverUrl ?? this.coverUrl,
      hasVideo: hasVideo ?? this.hasVideo,
      photosCount: photosCount ?? this.photosCount,
      videosCount: videosCount ?? this.videosCount,
      likes: likes ?? this.likes,
      views: views ?? this.views,
      uploader: uploader ?? this.uploader,
      date: date ?? this.date,
      tags: tags ?? this.tags,
      videoUrl: videoUrl ?? this.videoUrl,
      isLocked: isLocked ?? this.isLocked,
      lockReason: lockReason ?? this.lockReason,
      releaseTimestamp: releaseTimestamp ?? this.releaseTimestamp,
    );
  }

  factory HotPicAlbumItem.fromJson(Map<String, dynamic> json) {
    return HotPicAlbumItem(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'HotPic Album',
      url: json['url']?.toString() ?? '',
      coverUrl: json['coverUrl']?.toString() ?? '',
      hasVideo: json['hasVideo'] == true,
      photosCount: (json['photosCount'] as num?)?.toInt() ?? 0,
      videosCount: (json['videosCount'] as num?)?.toInt() ?? 0,
      likes: json['likes']?.toString() ?? '0',
      views: json['views']?.toString() ?? '0',
      uploader: json['uploader']?.toString() ?? '',
      date: json['date']?.toString() ?? '',
      tags: (json['tags'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      videoUrl: json['videoUrl']?.toString() ?? '',
      isLocked: json['isLocked'] == true,
      lockReason: json['lockReason']?.toString(),
      releaseTimestamp: (json['releaseTimestamp'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'url': url,
    'coverUrl': coverUrl,
    'hasVideo': hasVideo,
    'photosCount': photosCount,
    'videosCount': videosCount,
    'likes': likes,
    'views': views,
    'uploader': uploader,
    'date': date,
    'tags': tags,
    'videoUrl': videoUrl,
    'isLocked': isLocked,
    'lockReason': lockReason,
    'releaseTimestamp': releaseTimestamp,
  };
}

class HotPicMediaItem {
  final String id;
  final String title;
  final bool isVideo;
  final String contentUrl; // Direct .mp4 or direct image URL
  final String thumbnailUrl;
  final String pageUrl;
  final String albumId;

  const HotPicMediaItem({
    required this.id,
    required this.title,
    required this.isVideo,
    required this.contentUrl,
    required this.thumbnailUrl,
    this.pageUrl = '',
    this.albumId = '',
  });

  factory HotPicMediaItem.fromJson(Map<String, dynamic> json) {
    return HotPicMediaItem(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Media Item',
      isVideo: json['isVideo'] == true,
      contentUrl: json['contentUrl']?.toString() ?? '',
      thumbnailUrl: json['thumbnailUrl']?.toString() ?? '',
      pageUrl: json['pageUrl']?.toString() ?? '',
      albumId: json['albumId']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'isVideo': isVideo,
    'contentUrl': contentUrl,
    'thumbnailUrl': thumbnailUrl,
    'pageUrl': pageUrl,
    'albumId': albumId,
  };
}

class HotPicAlbumDetail {
  final HotPicAlbumItem album;
  final List<HotPicMediaItem> items;
  final List<String> tags;
  final String description;

  const HotPicAlbumDetail({
    required this.album,
    required this.items,
    this.tags = const [],
    this.description = '',
  });

  List<HotPicMediaItem> get videos => items.where((i) => i.isVideo).toList();
  List<HotPicMediaItem> get images => items.where((i) => !i.isVideo).toList();
  int get videoCount => videos.length;
  int get imageCount => images.length;
  int get totalCount => items.length;
  bool get isLocked => album.isLocked;
  String? get lockReason => album.lockReason;
  int? get releaseTimestamp => album.releaseTimestamp;
}

class HotPicUserFolder {
  final String username;
  final String coverUrl;
  final int videoCount;
  final String latestTitle;
  final List<HotPicAlbumItem> videos;

  const HotPicUserFolder({
    required this.username,
    required this.coverUrl,
    required this.videoCount,
    this.latestTitle = '',
    this.videos = const [],
  });
}

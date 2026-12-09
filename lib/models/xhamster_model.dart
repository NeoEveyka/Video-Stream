import '../models/link_model.dart';

/// Model for a single xHamster Video Item
class XHamsterVideoItem {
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

  const XHamsterVideoItem({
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

  XHamsterVideoItem copyWith({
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
    return XHamsterVideoItem(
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

  factory XHamsterVideoItem.fromJson(Map<String, dynamic> json) =>
      XHamsterVideoItem(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? 'xHamster Video',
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
      'xHamster',
      if (duration.isNotEmpty) duration,
      if (views.isNotEmpty) views,
      if (uploader.isNotEmpty) uploader,
    ];
    return LinkModel(
      id: id.isNotEmpty ? 'xhamster_$id' : 'xhamster_${DateTime.now().millisecondsSinceEpoch}',
      userId: userId,
      userName: uploader.isNotEmpty ? uploader : 'xHamster',
      title: title.isNotEmpty ? title : 'xHamster Video',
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

/// Detailed Model for xHamster video post
class XHamsterVideoDetail {
  final XHamsterVideoItem video;
  final String streamUrl;
  final Map<String, String> qualities;
  final String description;
  final String uploader;
  final String views;
  final String rating;
  final String duration;
  final List<String> tags;
  final List<String> categories;
  final List<XHamsterVideoItem> relatedVideos;

  const XHamsterVideoDetail({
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

/// xHamster Category Model
class XHamsterCategory {
  final String slug;
  final String title;
  final String filter;

  const XHamsterCategory({
    required this.slug,
    required this.title,
    this.filter = '',
  });

  static const List<XHamsterCategory> defaultCategories = [
    XHamsterCategory(slug: '', title: 'All / Latest', filter: ''),
    XHamsterCategory(slug: 'best', title: 'Best Videos', filter: 'best'),
    XHamsterCategory(slug: 'trending', title: 'Trending', filter: 'trending'),
    XHamsterCategory(slug: 'indian', title: 'Indian', filter: 'indian'),
    XHamsterCategory(slug: 'desi', title: 'Desi', filter: 'desi'),
    XHamsterCategory(slug: '4k', title: '4K UHD', filter: '4k'),
    XHamsterCategory(slug: 'hd', title: 'HD 1080p', filter: 'hd'),
    XHamsterCategory(slug: 'amateur', title: 'Amateur', filter: 'amateur'),
    XHamsterCategory(slug: 'pov', title: 'POV', filter: 'pov'),
    XHamsterCategory(slug: 'blowjob', title: 'Blowjob', filter: 'blowjob'),
    XHamsterCategory(slug: 'lesbian', title: 'Lesbian', filter: 'lesbian'),
    XHamsterCategory(slug: 'milf', title: 'MILF', filter: 'milf'),
    XHamsterCategory(slug: 'teen', title: 'Teen', filter: 'teen'),
    XHamsterCategory(slug: 'threesome', title: 'Threesome', filter: 'threesome'),
    XHamsterCategory(slug: 'anal', title: 'Anal', filter: 'anal'),
    XHamsterCategory(slug: 'mature', title: 'Mature', filter: 'mature'),
    XHamsterCategory(slug: 'japanese', title: 'Japanese', filter: 'japanese'),
    XHamsterCategory(slug: 'hardcore', title: 'Hardcore', filter: 'hardcore'),
  ];
}

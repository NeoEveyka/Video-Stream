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
  final List<String> uploaders;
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
    this.uploaders = const [],
    this.directStreamUrl = '',
    this.qualities,
    this.categories = const [],
    this.tags = const [],
  });

  /// Sanitizes thumbnail URL ensuring full https://pimpbunny.com domain and encoded spaces
  static String sanitizePoster(String rawUrl) {
    if (rawUrl.isEmpty || rawUrl.startsWith('data:image')) return '';
    var url = rawUrl.trim().replaceAll('&amp;', '&');
    // Guard against MP4 preview videos mistakenly treated as poster images
    if (url.endsWith('.mp4') || url.contains('.mp4?')) return '';
    if (url.startsWith('//')) {
      url = 'https:$url';
    } else if (url.startsWith('/')) {
      url = 'https://pimpbunny.com$url';
    }
    if (url.contains(' ')) {
      url = url.replaceAll(' ', '%20');
    }
    if (url.contains('format=avif')) {
      url = url.replaceAll('format=avif', 'format=webp');
    }
    if (url.contains('/cdn-cgi/image/')) {
      url = url.replaceAllMapped(
        RegExp(r'(width=)(\d+)'),
        (m) => (int.tryParse(m.group(2) ?? '0') ?? 0) < 1200 ? '${m.group(1)}1200' : m.group(0)!,
      );
      url = url.replaceAllMapped(
        RegExp(r'(quality=)(\d+)'),
        (m) => (int.tryParse(m.group(2) ?? '0') ?? 0) < 95 ? '${m.group(1)}95' : m.group(0)!,
      );
    } else if (url.contains('quality=')) {
      url = url.replaceAllMapped(
        RegExp(r'(quality=)(\d+)'),
        (m) => (int.tryParse(m.group(2) ?? '0') ?? 0) < 95 ? '${m.group(1)}95' : m.group(0)!,
      );
    }
    return url;
  }

  /// Returns all detected creators/models as an individual list of clean names.
  static bool isBlacklistedArtist(String name) {
    final lower = name.toLowerCase().trim();
    return lower == 'models' ||
        lower == 'all models' ||
        lower == 'verified' ||
        lower == 'open to collab' ||
        lower == 'collab' ||
        lower == 'male' ||
        lower == 'categories' ||
        lower == 'videos' ||
        lower == 'trending' ||
        lower == 'most viewed' ||
        lower == 'best rated';
  }

  List<String> get uploaderList {
    if (uploaders.isNotEmpty) {
      return uploaders.where((s) => !isBlacklistedArtist(s)).toList();
    }
    if (uploader.trim().isEmpty) return const [];
    return uploader
        .split(RegExp(r'[,/|&]|\band\b', caseSensitive: false))
        .map((s) => s.replaceAll(RegExp(r'\s*Verified\s*$', caseSensitive: false), '').trim())
        .where((s) => s.isNotEmpty && s.length > 1 && !isBlacklistedArtist(s))
        .toSet()
        .toList();
  }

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
    List<String>? uploaders,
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
      uploaders: uploaders ?? this.uploaders,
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
    final creatorName = uploaderList.isNotEmpty ? uploaderList.first : (uploader.isNotEmpty ? uploader : 'PimpBunny');
    return LinkModel(
      id: id.isNotEmpty ? 'pimpbunny_$id' : 'pimpbunny_${DateTime.now().millisecondsSinceEpoch}',
      userId: userId,
      userName: creatorName,
      title: title.isNotEmpty ? title : 'PimpBunny Video',
      description: description ?? 'PimpBunny Stream • $duration • $views${uploader.isNotEmpty ? ' • $uploader' : ''}',
      originalUrl: url,
      extractedMp4Url: (effectiveStream != null && effectiveStream.isNotEmpty) ? effectiveStream : null,
      thumbnailUrl: sanitizePoster(posterUrl),
      category: '18+ / Adult',
      views: LinkModel.parseCompactCount(views),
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
  final List<String> uploaders;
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
    this.uploaders = const [],
    this.views = '',
    this.rating = '',
    this.duration = '',
    this.tags = const [],
    this.categories = const [],
    this.relatedVideos = const [],
  });

  bool get hasDirectStream => streamUrl.isNotEmpty;
  String get title => video.title;
  String get posterUrl => video.posterUrl;

  /// Returns all creators for this detail page (prioritizing detail uploaders over video item).
  List<String> get uploaderList {
    if (uploaders.isNotEmpty) {
      return uploaders.where((s) => !PimpbunnyVideoItem.isBlacklistedArtist(s)).toList();
    }
    if (video.uploaders.isNotEmpty) {
      return video.uploaders.where((s) => !PimpbunnyVideoItem.isBlacklistedArtist(s)).toList();
    }
    if (uploader.trim().isNotEmpty) {
      return uploader
          .split(RegExp(r'[,/|&]|\band\b', caseSensitive: false))
          .map((s) => s.replaceAll(RegExp(r'\s*Verified\s*$', caseSensitive: false), '').trim())
          .where((s) => s.isNotEmpty && s.length > 1 && !PimpbunnyVideoItem.isBlacklistedArtist(s))
          .toSet()
          .toList();
    }
    return video.uploaderList;
  }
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


/// Model for PimpBunny OnlyFans Creator / Model Profile
class PimpbunnyCreatorItem {
  final String id;
  final String name;
  final String rank;
  final String avatarUrl;
  final String videosCount;
  final String viewsCount;
  final String pageUrl;
  final bool isVerified;
  final String category; // 'all', 'verified', 'collab', 'male'

  const PimpbunnyCreatorItem({
    required this.id,
    required this.name,
    this.rank = '',
    this.avatarUrl = '',
    this.videosCount = '',
    this.viewsCount = '',
    this.pageUrl = '',
    this.isVerified = true,
    this.category = 'all',
  });

  /// Name stripped of emojis, Arabic/special symbols, and promotional tags for video queries
  String get searchName {
    var clean = name;
    if (clean.contains('|')) {
      clean = clean.split('|').first;
    }
    clean = clean.replaceAll(RegExp(r'RANKED\s+#\d+.*', caseSensitive: false), '');
    clean = clean.replaceAll(RegExp(r'[^\w\s\-]'), ' ');
    clean = clean.trim();
    return clean.isNotEmpty ? clean : name.trim();
  }

  factory PimpbunnyCreatorItem.fromJson(Map<String, dynamic> json) =>
      PimpbunnyCreatorItem(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        rank: json['rank']?.toString() ?? '',
        avatarUrl: json['avatarUrl']?.toString() ?? '',
        videosCount: json['videosCount']?.toString() ?? '',
        viewsCount: json['viewsCount']?.toString() ?? '',
        pageUrl: json['pageUrl']?.toString() ?? '',
        isVerified: json['isVerified'] == true,
        category: json['category']?.toString() ?? 'all',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'rank': rank,
        'avatarUrl': avatarUrl,
        'videosCount': videosCount,
        'viewsCount': viewsCount,
        'pageUrl': pageUrl,
        'isVerified': isVerified,
        'category': category,
      };

  /// Preloaded top verified OnlyFans creators from https://pimpbunny.com/onlyfans-creators/
  static const List<PimpbunnyCreatorItem> defaultTopCreators = [
    PimpbunnyCreatorItem(
      id: 'dainty-wilder',
      rank: '#1',
      name: 'Dainty Wilder',
      videosCount: '305 videos',
      viewsCount: '20M',
      avatarUrl: 'https://pimpbunny.com/contents/models/173/s1_Dainty%20Wilder-r.jpg?format=webp&quality=95',
      pageUrl: 'https://pimpbunny.com/onlyfans-creators/dainty-wilder-exclusive-new-leaks/',
      isVerified: true,
      category: 'verified',
    ),
    PimpbunnyCreatorItem(
      id: 'ella-alexandra',
      rank: '#2',
      name: 'Ella Alexandra',
      videosCount: '117 videos',
      viewsCount: '20M',
      avatarUrl: 'https://pimpbunny.com/contents/models/4380/s1_Ellaalexandraxo%202.jpg?format=webp&quality=95',
      pageUrl: 'https://pimpbunny.com/onlyfans-creators/ella-alexandra-leaked/',
      isVerified: true,
      category: 'verified',
    ),
    PimpbunnyCreatorItem(
      id: 'malika',
      rank: '#3',
      name: 'Malika',
      videosCount: '105 videos',
      viewsCount: '18M',
      avatarUrl: 'https://media.onlyfinder.com/cdn-cgi/image/width=400,quality=80,format=auto/9e/9e8fc53d-24e4-47f4-97f1-0d3db633d453/malikafaris-onlyfans.webp?format=webp&quality=95',
      pageUrl: 'https://pimpbunny.com/onlyfans-creators/',
      isVerified: true,
      category: 'verified',
    ),
    PimpbunnyCreatorItem(
      id: 'lucy-grace',
      rank: '#4',
      name: 'Lucy Grace',
      videosCount: '132 videos',
      viewsCount: '17M',
      avatarUrl: 'https://media.onlyfinder.com/cdn-cgi/image/width=400,quality=80,format=auto/9e/9e110b8f-6e7e-492f-9629-7dc50535eee2/lucygracexoo-onlyfans.webp?format=webp&quality=95',
      pageUrl: 'https://pimpbunny.com/onlyfans-creators/',
      isVerified: true,
      category: 'verified',
    ),
    PimpbunnyCreatorItem(
      id: 'sophieraiin',
      rank: '#5',
      name: 'SophieRaiin',
      videosCount: '105 videos',
      viewsCount: '18M',
      avatarUrl: 'https://pimpbunny.com/contents/models/173/s1_Dainty%20Wilder-r.jpg?format=webp&quality=95',
      pageUrl: 'https://pimpbunny.com/onlyfans-creators/',
      isVerified: true,
      category: 'verified',
    ),
    PimpbunnyCreatorItem(
      id: 'skylar-mae',
      rank: '#6',
      name: 'Skylar Mae',
      videosCount: '151 videos',
      viewsCount: '16M',
      avatarUrl: 'https://media.onlyfinder.com/cdn-cgi/image/width=400,quality=80,format=auto/ad/adeef24f-b23d-4f57-87c3-9b5b2ed66752/skylarfreexo-onlyfans.webp?format=webp&quality=95',
      pageUrl: 'https://pimpbunny.com/onlyfans-creators/',
      isVerified: true,
      category: 'verified',
    ),
    PimpbunnyCreatorItem(
      id: 'amira-basheer',
      rank: '#7',
      name: 'Amira Basheer',
      videosCount: '229 videos',
      viewsCount: '16M',
      avatarUrl: 'https://media.onlyfinder.com/cdn-cgi/image/width=400,quality=80,format=auto/41/4115b0b2-197c-4605-8e9d-8083a438cdaa/amirabasheer-onlyfans.webp?format=webp&quality=95',
      pageUrl: 'https://pimpbunny.com/onlyfans-creators/',
      isVerified: true,
      category: 'verified',
    ),
    PimpbunnyCreatorItem(
      id: 'caryn-beaumont',
      rank: '#8',
      name: 'Caryn Beaumont',
      videosCount: '219 videos',
      viewsCount: '16M',
      avatarUrl: 'https://pimpbunny.com/contents/models/2528/s1_CarynBeaumont.jpg?format=webp&quality=95',
      pageUrl: 'https://pimpbunny.com/onlyfans-creators/caryn-beaumont-exclusive-new-leaks/',
      isVerified: true,
      category: 'verified',
    ),
    PimpbunnyCreatorItem(
      id: 'shirin',
      rank: '#9',
      name: 'Shirin',
      videosCount: '259 videos',
      viewsCount: '13M',
      avatarUrl: 'https://media.onlyfinder.com/cdn-cgi/image/width=400,quality=80,format=auto/f6/f687b327-44d6-4a24-b083-18bf2891c05f/shirin.diary-onlyfans.webp?format=webp&quality=95',
      pageUrl: 'https://pimpbunny.com/onlyfans-creators/',
      isVerified: true,
      category: 'verified',
    ),
    PimpbunnyCreatorItem(
      id: 'lexy',
      rank: '#10',
      name: 'LEXY',
      videosCount: '191 videos',
      viewsCount: '12M',
      avatarUrl: 'https://media.onlyfinder.com/cdn-cgi/image/width=400,quality=80,format=auto/a6/a6437a56-6437-4cfb-8634-2012d4e0403c/lexyy_grey-onlyfans.webp?format=webp&quality=95',
      pageUrl: 'https://pimpbunny.com/onlyfans-creators/',
      isVerified: true,
      category: 'verified',
    ),
    PimpbunnyCreatorItem(
      id: 'comatozze',
      rank: '#11',
      name: 'Comatozze',
      videosCount: '95 videos',
      viewsCount: '12M',
      avatarUrl: 'https://pimpbunny.com/contents/models/6135/s1_Comatozze_Revisedver.jpg?format=webp&quality=95',
      pageUrl: 'https://pimpbunny.com/models/comatozze/',
      isVerified: true,
      category: 'verified',
    ),
    PimpbunnyCreatorItem(
      id: 'mika',
      rank: '#12',
      name: 'Mika',
      videosCount: '97 videos',
      viewsCount: '12M',
      avatarUrl: 'https://media.onlyfinder.com/cdn-cgi/image/width=400,quality=80,format=auto/c6/c6b7d41f-ce83-4bfa-806e-8289afdc1f88/talia_iman-onlyfans.webp?format=webp&quality=95',
      pageUrl: 'https://pimpbunny.com/onlyfans-creators/',
      isVerified: true,
      category: 'verified',
    ),
  ];
}

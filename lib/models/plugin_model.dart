import '../models/link_model.dart';
import '../services/watch_history_service.dart';

/// Supported types of plugins in CNEVOZ / Stream ecosystem
enum PluginType {
  websiteScraper,
  videoExtractor,
  iptv,
  moviesScraper,
  customSource;

  static PluginType fromString(String? val) {
    switch (val?.toLowerCase()) {
      case 'website_scraper':
      case 'websitescraper':
        return PluginType.websiteScraper;
      case 'video_extractor':
      case 'videoextractor':
      case 'extractor':
        return PluginType.videoExtractor;
      case 'iptv':
      case 'livetv':
        return PluginType.iptv;
      case 'movies_scraper':
      case 'moviesscraper':
      case 'movie':
        return PluginType.moviesScraper;
      default:
        return PluginType.customSource;
    }
  }

  String toFormattedString() {
    switch (this) {
      case PluginType.websiteScraper:
        return 'website_scraper';
      case PluginType.videoExtractor:
        return 'video_extractor';
      case PluginType.iptv:
        return 'iptv';
      case PluginType.moviesScraper:
        return 'movies_scraper';
      case PluginType.customSource:
        return 'custom_source';
    }
  }

  String get displayName {
    switch (this) {
      case PluginType.websiteScraper:
        return 'Website Scraper';
      case PluginType.videoExtractor:
        return 'Video Extractor';
      case PluginType.iptv:
        return 'Live TV / IPTV';
      case PluginType.moviesScraper:
        return 'HD Movies & Series';
      case PluginType.customSource:
        return 'Custom Source';
    }
  }
}

/// Metadata and declarative rules of a single Plugin
class PluginModel {
  final String id;
  final String name;
  final String version;
  final String description;
  final String author;
  final PluginType type;
  final String iconUrl;
  final String downloadUrl;
  final String sourceUrl;
  final List<String> supportedDomains;
  final bool isEnabled;
  final bool isInstalled;
  final bool isVerified;
  final bool isFeatured;
  final bool isBlacklisted;
  final DateTime? installedAt;
  final Map<String, dynamic> config;

  const PluginModel({
    required this.id,
    required this.name,
    required this.version,
    this.description = '',
    this.author = 'Community',
    required this.type,
    this.iconUrl = '',
    this.downloadUrl = '',
    this.sourceUrl = '',
    this.supportedDomains = const [],
    this.isEnabled = true,
    this.isInstalled = false,
    this.isVerified = false,
    this.isFeatured = false,
    this.isBlacklisted = false,
    this.installedAt,
    this.config = const {},
  });

  bool get isScraper =>
      type == PluginType.websiteScraper || type == PluginType.moviesScraper;
  bool get isExtractor => type == PluginType.videoExtractor;
  bool get isIptv => type == PluginType.iptv;
  bool get isHotPic => id == 'com.community.hotpic' || id.contains('hotpic');
  bool get isVegaMovies => id == 'in.stream.vegamovies' || id.contains('vegamovie');
  bool get isGaiaFlix => id == 'in.stream.gaiaflix' || id.contains('gaiaflix');
  bool get isFrameXTV => id == 'in.stream.framextv' || id.contains('framextv');
  bool get isKamaBaba => id == 'com.community.kamababa' || id.contains('kamababa');
  bool get isDesi49 => id == 'com.community.desi49' || id.contains('desi49');
  bool get isMydesi => id == 'com.community.mydesi' || id.contains('mydesi');
  bool get isPornhub => id == 'com.community.pornhub' || id.contains('pornhub');
  bool get isXHamster => id == 'com.community.xhamster' || id.contains('xhamster');
  bool get isPimpbunny => id == 'com.community.pimpbunny' || id.contains('pimpbunny');
  bool get isTikPorn => id == 'com.community.tikporn' || id.contains('tikporn');
  bool get isPWStudy => id == 'in.stream.pwstudy' || id.contains('pwstudy') || id.contains('pw_study');
  bool get isHdhub => id == 'in.stream.hdhub4u' || id.contains('hdhub');
  bool get isArchiveOrg => id == 'org.community.archiveorg' || id.contains('archive');
  bool get isDailyMotion => id == 'com.community.dailymotion' || id.contains('dailymotion');
  bool get isWowMovie => id == 'in.stream.wowmovie' || id.contains('wowmovie');

  /// Indicates if this plugin serves 18+ / Adult NSFW content
  bool get is18Plus =>
      isHotPic ||
      isKamaBaba ||
      isDesi49 ||
      isMydesi ||
      isPornhub ||
      isXHamster ||
      isPimpbunny ||
      isTikPorn ||
      config['isAdult'] == true ||
      config['is18Plus'] == true ||
      name.toLowerCase().contains('18+') ||
      name.toLowerCase().contains('adult');

  /// Indicates if this plugin is a movies & web series scraper/provider
  bool get isMoviesScraper =>
      type == PluginType.moviesScraper ||
      isVegaMovies ||
      isGaiaFlix ||
      isFrameXTV ||
      isWowMovie ||
      isHdhub;

  /// High-level unified category group for tabs and section displays
  String get categoryGroup {
    if (is18Plus) return '18+ Adult';
    if (isPWStudy) return 'Study';
    if (isMoviesScraper) return 'Movies & Series';
    if (isIptv) return 'Live TV';
    if (isExtractor) return 'Extractors';
    if (isArchiveOrg || isScraper) return 'Scrapers';
    return 'Community';
  }

  /// User-friendly compact display name for category tabs & badges
  String get cleanDisplayName {
    if (isHdhub) return 'HDHub4u';
    if (isIptv) return 'Live TV';
    if (isVegaMovies) return 'VegaMovies';
    if (isGaiaFlix) return 'GaiaFlix';
    if (isFrameXTV) return 'FrameXTV';
    if (isHotPic) return 'HotPic';
    if (isKamaBaba) return 'KamaBaba';
    if (isDesi49) return 'Desi49';
    if (isMydesi) return 'Mydesi';
    if (isPornhub) return 'Pornhub';
    if (isXHamster) return 'xHamster';
    if (isPimpbunny) return 'PimpBunny';
    if (isTikPorn) return 'TikPorn';
    if (isPWStudy) return 'PW Study';
    if (isArchiveOrg) return 'Archive.org';
    if (isDailyMotion) return 'Dailymotion';
    if (isWowMovie) return 'WowMovie';
    final parts = name.split(RegExp(r'[\s\(\-\&]'));
    if (parts.isNotEmpty && parts.first.length >= 3) {
      return parts.first;
    }
    return name;
  }

  PluginModel copyWith({
    String? id,
    String? name,
    String? version,
    String? description,
    String? author,
    PluginType? type,
    String? iconUrl,
    String? downloadUrl,
    String? sourceUrl,
    List<String>? supportedDomains,
    bool? isEnabled,
    bool? isInstalled,
    bool? isVerified,
    bool? isFeatured,
    bool? isBlacklisted,
    DateTime? installedAt,
    Map<String, dynamic>? config,
  }) {
    return PluginModel(
      id: id ?? this.id,
      name: name ?? this.name,
      version: version ?? this.version,
      description: description ?? this.description,
      author: author ?? this.author,
      type: type ?? this.type,
      iconUrl: iconUrl ?? this.iconUrl,
      downloadUrl: downloadUrl ?? this.downloadUrl,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      supportedDomains: supportedDomains ?? this.supportedDomains,
      isEnabled: isEnabled ?? this.isEnabled,
      isInstalled: isInstalled ?? this.isInstalled,
      isVerified: isVerified ?? this.isVerified,
      isFeatured: isFeatured ?? this.isFeatured,
      isBlacklisted: isBlacklisted ?? this.isBlacklisted,
      installedAt: installedAt ?? this.installedAt,
      config: config ?? this.config,
    );
  }

  factory PluginModel.fromJson(Map<String, dynamic> json) {
    List<String> domains = [];
    if (json['supportedDomains'] is List) {
      domains = (json['supportedDomains'] as List)
          .map((e) => e.toString().toLowerCase().trim())
          .toList();
    } else if (json['domains'] is List) {
      domains = (json['domains'] as List)
          .map((e) => e.toString().toLowerCase().trim())
          .toList();
    }

    final cfg = json['config'] is Map
        ? Map<String, dynamic>.from(json['config'])
        : <String, dynamic>{};

    // If domains were declared in config, merge them
    if (domains.isEmpty && cfg['domains'] is List) {
      domains = (cfg['domains'] as List)
          .map((e) => e.toString().toLowerCase().trim())
          .toList();
    }

    return PluginModel(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Unnamed Plugin',
      version: json['version']?.toString() ?? '1.0.0',
      description: json['description']?.toString() ?? '',
      author: json['author']?.toString() ?? 'Community',
      type: PluginType.fromString(json['type']?.toString()),
      iconUrl: json['iconUrl']?.toString() ?? json['icon']?.toString() ?? '',
      downloadUrl: json['downloadUrl']?.toString() ?? '',
      sourceUrl: json['sourceUrl']?.toString() ?? '',
      supportedDomains: domains,
      isEnabled: json.containsKey('isEnabled')
          ? (json['isEnabled'] == true)
          : (json.containsKey('enabled') ? json['enabled'] == true : true),
      isInstalled: json['isInstalled'] == true,
      isVerified: json['isVerified'] == true,
      isFeatured: json['isFeatured'] == true,
      isBlacklisted: json['isBlacklisted'] == true,
      installedAt: json['installedAt'] != null
          ? DateTime.tryParse(json['installedAt'].toString())
          : null,
      config: cfg,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'version': version,
      'description': description,
      'author': author,
      'type': type.toFormattedString(),
      'iconUrl': iconUrl,
      'downloadUrl': downloadUrl,
      'sourceUrl': sourceUrl,
      'supportedDomains': supportedDomains,
      'isEnabled': isEnabled,
      'isInstalled': isInstalled,
      'isVerified': isVerified,
      'isFeatured': isFeatured,
      'isBlacklisted': isBlacklisted,
      'installedAt': installedAt?.toIso8601String(),
      'config': config,
    };
  }
}

/// A media item found or extracted through a plugin (e.g. video, movie, episode, TV channel)
class PluginMediaItem {
  final String id;
  final String pluginId;
  final String title;
  final String originalUrl;
  final String? streamUrl;
  final String thumbnailUrl;
  final String description;
  final String category;
  final String duration;
  final Map<String, String> headers;
  final List<Map<String, dynamic>> episodes;
  final Map<String, dynamic> extra;

  const PluginMediaItem({
    required this.id,
    required this.pluginId,
    required this.title,
    required this.originalUrl,
    this.streamUrl,
    this.thumbnailUrl = '',
    this.description = '',
    this.category = 'Plugin Media',
    this.duration = '',
    this.headers = const {},
    this.episodes = const [],
    this.extra = const {},
  });

  bool get hasStream => streamUrl != null && streamUrl!.isNotEmpty;

  /// Convert into LinkModel for saving into Cloudflare D1 database and user library
  LinkModel toLinkModel(String userId) {
    return LinkModel(
      id: id.isNotEmpty ? id : 'plugin_${DateTime.now().millisecondsSinceEpoch}',
      userId: userId,
      title: title.isNotEmpty ? title : 'Plugin Media',
      description: description.isNotEmpty ? description : 'Imported via plugin: $pluginId',
      originalUrl: originalUrl.isNotEmpty ? originalUrl : (streamUrl ?? ''),
      extractedMp4Url: streamUrl,
      thumbnailUrl: thumbnailUrl,
      category: category.isNotEmpty ? category : 'Plugin',
      isPublic: false,
      duration: duration.isNotEmpty ? duration : null,
      createdAt: DateTime.now(),
      extractedAt: hasStream ? DateTime.now() : null,
    );
  }

  /// Convert into WatchEntry for local Watch History tracking & resumption
  WatchEntry toWatchEntry({int positionMs = 0, int totalDurationMs = 0}) {
    final effectiveId = id.isNotEmpty ? id : 'hist_${DateTime.now().millisecondsSinceEpoch}';
    return WatchEntry(
      linkId: effectiveId,
      watchedAt: DateTime.now(),
      title: title.isNotEmpty ? title : 'Plugin Video',
      thumbnailUrl: thumbnailUrl,
      originalUrl: originalUrl.isNotEmpty ? originalUrl : (streamUrl ?? ''),
      extractedMp4Url: streamUrl ?? '',
      category: category.isNotEmpty ? category : 'Plugin',
      positionMs: positionMs,
      totalDurationMs: totalDurationMs,
      isTemp: false,
    );
  }

  factory PluginMediaItem.fromJson(Map<String, dynamic> json) {
    return PluginMediaItem(
      id: json['id']?.toString() ?? '',
      pluginId: json['pluginId']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Media Item',
      originalUrl: json['originalUrl']?.toString() ?? json['url']?.toString() ?? '',
      streamUrl: json['streamUrl']?.toString() ?? json['extractedUrl']?.toString(),
      thumbnailUrl: json['thumbnailUrl']?.toString() ?? json['poster']?.toString() ?? json['image']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      category: json['category']?.toString() ?? 'Plugin Media',
      duration: json['duration']?.toString() ?? '',
      headers: json['headers'] is Map
          ? Map<String, String>.from(json['headers'])
          : {},
      episodes: json['episodes'] is List
          ? List<Map<String, dynamic>>.from(json['episodes'])
          : [],
      extra: json['extra'] is Map
          ? Map<String, dynamic>.from(json['extra'])
          : {},
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'pluginId': pluginId,
      'title': title,
      'originalUrl': originalUrl,
      'streamUrl': streamUrl,
      'thumbnailUrl': thumbnailUrl,
      'description': description,
      'category': category,
      'duration': duration,
      'headers': headers,
      'episodes': episodes,
      'extra': extra,
    };
  }
}

/// A repository index definition (repo.json hosted on GitHub or any public git repo)
class PluginRepositoryModel {
  final String repositoryName;
  final String repositoryUrl;
  final String description;
  final String version;
  final String? updatedAt;
  final List<PluginModel> plugins;

  const PluginRepositoryModel({
    required this.repositoryName,
    required this.repositoryUrl,
    this.description = '',
    this.version = '1.0.0',
    this.updatedAt,
    this.plugins = const [],
  });

  PluginRepositoryModel copyWith({
    String? repositoryName,
    String? repositoryUrl,
    String? description,
    String? version,
    String? updatedAt,
    List<PluginModel>? plugins,
  }) {
    return PluginRepositoryModel(
      repositoryName: repositoryName ?? this.repositoryName,
      repositoryUrl: repositoryUrl ?? this.repositoryUrl,
      description: description ?? this.description,
      version: version ?? this.version,
      updatedAt: updatedAt ?? this.updatedAt,
      plugins: plugins ?? this.plugins,
    );
  }

  factory PluginRepositoryModel.fromJson(
    Map<String, dynamic> json, {
    String? sourceUrl,
  }) {
    final list = <PluginModel>[];
    if (json['plugins'] is List) {
      for (final p in json['plugins']) {
        if (p is Map) {
          final plugin = PluginModel.fromJson(Map<String, dynamic>.from(p));
          if (!plugin.id.toLowerCase().contains('auntymaza') &&
              !plugin.name.toLowerCase().contains('auntymaza')) {
            list.add(plugin);
          }
        }
      }
    }

    return PluginRepositoryModel(
      repositoryName: json['repositoryName']?.toString() ??
          json['name']?.toString() ??
          'Custom Plugin Repo',
      repositoryUrl: json['repositoryUrl']?.toString() ??
          sourceUrl ??
          '',
      description: json['description']?.toString() ?? '',
      version: json['version']?.toString() ?? '1.0.0',
      updatedAt: json['updatedAt']?.toString(),
      plugins: list,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'repositoryName': repositoryName,
      'repositoryUrl': repositoryUrl,
      'description': description,
      'version': version,
      'updatedAt': updatedAt,
      'plugins': plugins.map((p) => p.toJson()).toList(),
    };
  }
}

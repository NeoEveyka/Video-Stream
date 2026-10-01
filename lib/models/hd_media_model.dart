class HdQualityOption {
  final String quality; // '480p', '720p', '1080p', '4K'
  final String size;
  final String url;
  final String codec; // 'x264', '10Bit-HEVC'
  final String audio; // 'Hindi', 'Dual Audio', 'Multi Audio'
  final String sourceName; // 'HubCloud', 'HubDrive', 'Direct', 'Instant'
  final List<String> serverUrls;

  const HdQualityOption({
    required this.quality,
    this.size = '',
    required this.url,
    this.codec = 'x264',
    this.audio = 'Hindi',
    this.sourceName = 'Fast Stream',
    this.serverUrls = const [],
  });

  Map<String, dynamic> toJson() => {
        'quality': quality,
        'size': size,
        'url': url,
        'codec': codec,
        'audio': audio,
        'sourceName': sourceName,
        'serverUrls': serverUrls,
      };

  factory HdQualityOption.fromJson(Map<String, dynamic> json) => HdQualityOption(
        quality: json['quality'] ?? '720p',
        size: json['size'] ?? '',
        url: json['url'] ?? '',
        codec: json['codec'] ?? 'x264',
        audio: json['audio'] ?? 'Hindi',
        sourceName: json['sourceName'] ?? 'Fast Stream',
        serverUrls: (json['serverUrls'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? const [],
      );
}

class HdEpisodeItem {
  final int episodeNumber;
  final String title;
  final String? directWatchUrl;
  final String? mediatorUrl;
  final String? hublinksUrl;
  final List<HdQualityOption> qualities;

  const HdEpisodeItem({
    required this.episodeNumber,
    required this.title,
    this.directWatchUrl,
    this.mediatorUrl,
    this.hublinksUrl,
    this.qualities = const [],
  });

  HdEpisodeItem copyWith({
    int? episodeNumber,
    String? title,
    String? directWatchUrl,
    String? mediatorUrl,
    String? hublinksUrl,
    List<HdQualityOption>? qualities,
  }) {
    return HdEpisodeItem(
      episodeNumber: episodeNumber ?? this.episodeNumber,
      title: title ?? this.title,
      directWatchUrl: directWatchUrl ?? this.directWatchUrl,
      mediatorUrl: mediatorUrl ?? this.mediatorUrl,
      hublinksUrl: hublinksUrl ?? this.hublinksUrl,
      qualities: qualities ?? this.qualities,
    );
  }

  Map<String, dynamic> toJson() => {
        'episodeNumber': episodeNumber,
        'title': title,
        'directWatchUrl': directWatchUrl,
        'mediatorUrl': mediatorUrl,
        'hublinksUrl': hublinksUrl,
        'qualities': qualities.map((q) => q.toJson()).toList(),
      };

  factory HdEpisodeItem.fromJson(Map<String, dynamic> json) => HdEpisodeItem(
        episodeNumber: json['episodeNumber'] ?? 1,
        title: json['title'] ?? 'Episode 1',
        directWatchUrl: json['directWatchUrl'],
        mediatorUrl: json['mediatorUrl'],
        hublinksUrl: json['hublinksUrl'],
        qualities: (json['qualities'] as List<dynamic>?)
                ?.map((q) => HdQualityOption.fromJson(q as Map<String, dynamic>))
                .toList() ??
            const [],
      );
}

class HdMediaItem {
  final String id;
  final String title;
  final String posterUrl;
  final String category; // 'Bollywood', 'Hollywood', 'Web Series', etc.
  final String year;
  final String rating;
  final bool isSeries;
  final String postUrl;
  final String description;
  final String audioLanguage;
  final List<HdEpisodeItem> episodes;
  final List<HdQualityOption> qualities;

  const HdMediaItem({
    required this.id,
    required this.title,
    required this.posterUrl,
    this.category = 'General',
    this.year = '2026',
    this.rating = '8.5',
    this.isSeries = false,
    required this.postUrl,
    this.description = '',
    this.audioLanguage = 'Hindi Dubbed',
    this.episodes = const [],
    this.qualities = const [],
  });

  /// Formats raw title into clean, readable name (e.g. "The Punisher • Season 1" or "Shahid")
  String get cleanTitle {
    String clean = title;

    // 1. Check & extract Season Info
    String? seasonInfo;
    final seasonRegex = RegExp(r'(?:\bSeason\s*(\d+(?:\s*[-&,]\s*\d+)?)\b|\bS0*(\d+)\b)', caseSensitive: false);
    final seasonMatch = seasonRegex.firstMatch(clean);
    if (seasonMatch != null) {
      final sNum1 = seasonMatch.group(1);
      final sNum2 = seasonMatch.group(2);
      final sVal = sNum1 ?? sNum2 ?? '';
      if (sVal.isNotEmpty) {
        seasonInfo = "Season $sVal";
      }
    }

    // 2. Strip brackets with quality/audio content
    clean = clean.replaceAll(RegExp(r'\[.*?\]'), ' ');
    clean = clean.replaceAll(RegExp(r'\((?!(?:19|20)\d{2}\)).*?\)', caseSensitive: false), ' ');

    // 3. Remove known release group tags, technical tags, resolutions, codecs, rips
    final noisePatterns = [
      RegExp(r'\b(DS4K|4K\s*UHD|4K|2160p|1080p|720p|480p|360p|240p|FHD|UHD|HD)\b', caseSensitive: false),
      RegExp(r'\b(WEB-?DL|WEBRip|HDRip|BluRay|BRRip|DVDRip|HDTC|CAMRip|PreDVD|HDCAM|DVD|BDRip|Rip)\b', caseSensitive: false),
      RegExp(r'\b(10-?Bit|8-?Bit|HEVC|H\.?264|H\.?265|x264|x265|AVC|AAC\d*|AC3|DDP5\.1|DD5\.1|DTS|HDR10\+?|HDR|Dolby\s*Vision|DV|60FPS|Remux)\b', caseSensitive: false),
      RegExp(r'\b(Dual\s*Audio|Multi\s*Audio|Hindi\s*Dubbed|Hindi\s*Studio\s*Dub|Hindi\s*Org|Org\s*Audio|ESub|English|Hindi|Tamil|Telugu|Kannada|Malayalam)\b', caseSensitive: false),
      RegExp(r'\b(Complete\s*(?:Series|Season|Pack)?|All\s*Episodes|Episodes?\s*\d+(?:\s*-\s*\d+)?)\b', caseSensitive: false),
      RegExp(r'(?:\bSeason\s*\d+(?:\s*[-&,]\s*\d+)?\b|\bS0*\d+\b)', caseSensitive: false),
    ];

    for (final pattern in noisePatterns) {
      clean = clean.replaceAll(pattern, ' ');
    }

    // 4. Clean up special chars, repeated separators, trailing junk
    clean = clean.replaceAll(RegExp(r'[&|+\-•_]+'), ' ');
    clean = clean.replaceAll(RegExp(r'\s+'), ' ').trim();

    // If clean resulted in empty or too short, fallback to title
    if (clean.isEmpty) {
      clean = title.trim();
    }

    // 5. Attach Season Info if available
    if (seasonInfo != null) {
      return "$clean • $seasonInfo";
    }

    return clean;
  }

  HdMediaItem copyWith({
    String? id,
    String? title,
    String? posterUrl,
    String? category,
    String? year,
    String? rating,
    bool? isSeries,
    String? postUrl,
    String? description,
    String? audioLanguage,
    List<HdEpisodeItem>? episodes,
    List<HdQualityOption>? qualities,
  }) {
    return HdMediaItem(
      id: id ?? this.id,
      title: title ?? this.title,
      posterUrl: posterUrl ?? this.posterUrl,
      category: category ?? this.category,
      year: year ?? this.year,
      rating: rating ?? this.rating,
      isSeries: isSeries ?? this.isSeries,
      postUrl: postUrl ?? this.postUrl,
      description: description ?? this.description,
      audioLanguage: audioLanguage ?? this.audioLanguage,
      episodes: episodes ?? this.episodes,
      qualities: qualities ?? this.qualities,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'posterUrl': posterUrl,
        'category': category,
        'year': year,
        'rating': rating,
        'isSeries': isSeries,
        'postUrl': postUrl,
        'description': description,
        'audioLanguage': audioLanguage,
        'episodes': episodes.map((e) => e.toJson()).toList(),
        'qualities': qualities.map((q) => q.toJson()).toList(),
      };

  factory HdMediaItem.fromJson(Map<String, dynamic> json) => HdMediaItem(
        id: json['id'] ?? '',
        title: json['title'] ?? '',
        posterUrl: json['posterUrl'] ?? '',
        category: json['category'] ?? 'General',
        year: json['year'] ?? '2026',
        rating: json['rating'] ?? '8.5',
        isSeries: json['isSeries'] ?? false,
        postUrl: json['postUrl'] ?? '',
        description: json['description'] ?? '',
        audioLanguage: json['audioLanguage'] ?? 'Hindi Dubbed',
        episodes: (json['episodes'] as List<dynamic>?)
                ?.map((e) => HdEpisodeItem.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
        qualities: (json['qualities'] as List<dynamic>?)
                ?.map((q) => HdQualityOption.fromJson(q as Map<String, dynamic>))
                .toList() ??
            const [],
      );
}

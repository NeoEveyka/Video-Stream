
import '../utils/string_utils.dart';

class LinkModel {
  final String id;
  final String userId;
  final String userName;
  final String userAvatar;
  final String title;
  final String description;
  final String originalUrl;
  final String? extractedMp4Url;
  final String thumbnailUrl;
  final String category;
  final bool isPublic;
  final int views;
  final int likes;
  final List<String> savedByUsers;
  final bool isPortrait;
  final DateTime createdAt;

  final bool isImage;
  final String? albumId;
  final String? albumName;
  final bool hasCustomThumbnail;
  final bool hasCustomTitle;
  final DateTime? extractedAt;
  final bool isProcessing;
  final String? processingStatus;
  final String? duration;
  final String? videoUploadDate;

  LinkModel({
    required this.id,
    required this.userId,
    this.userName = 'User',
    this.userAvatar = '',
    required this.title,
    this.description = '',
    required this.originalUrl,
    this.extractedMp4Url,
    this.thumbnailUrl = '',
    this.category = 'Other',
    this.isPublic = false,
    this.views = 0,
    this.likes = 0,
    this.savedByUsers = const [],
    this.isPortrait = false,
    required this.createdAt,
    this.isImage = false,
    this.albumId,
    this.albumName,
    this.hasCustomThumbnail = false,
    this.hasCustomTitle = false,
    this.extractedAt,
    this.isProcessing = false,
    this.processingStatus,
    this.duration,
    this.videoUploadDate,
  });

  bool get isExtracted => extractedMp4Url != null && extractedMp4Url!.isNotEmpty;
  bool get isBulkUpload => (albumId != null && albumId!.isNotEmpty) || (albumName != null && albumName!.isNotEmpty);

  /// Clean, human-readable title without rip/codec/resolution noise
  String get cleanTitle => StringUtils.cleanMediaTitle(title);

  /// Parses compact count strings like "12.5K", "1.2M", "45,200 views" into an integer.
  static int parseCompactCount(String raw) {
    final cleaned = raw.trim().toLowerCase();
    if (cleaned.isEmpty || cleaned.contains('%')) return 0;
    final match = RegExp(r'([\d.,]+)\s*([kmbt])?').firstMatch(cleaned);
    if (match == null) return 0;
    final numStr = match.group(1)?.replaceAll(',', '') ?? '';
    final value = double.tryParse(numStr);
    if (value == null) return 0;
    switch (match.group(2)) {
      case 'k':
        return (value * 1000).round();
      case 'm':
        return (value * 1000000).round();
      case 'b':
        return (value * 1000000000).round();
      default:
        return value.round();
    }
  }

  // Get active playable or display URL
  String get playableUrl {
    if (isExtracted) {
      return extractedMp4Url!;
    }
    return originalUrl;
  }

  bool isSavedBy(String uid) => savedByUsers.contains(uid);

  /// Checks whether an ID represents a temporary, transient, or un-saved stream link
  static bool isTempId(String id) {
    if (id.isEmpty) return true;
    final lower = id.toLowerCase();
    // Explicit manual save prefixes are never temporary
    if (lower.startsWith('saved_') ||
        lower.startsWith('vm_save_') ||
        lower.startsWith('saved_url_') ||
        lower.startsWith('saved_play_')) {
      return false;
    }
    return lower.startsWith('url_play_') ||
        lower.startsWith('temp_') ||
        lower.startsWith('hist_') ||
        lower.startsWith('auto_play_') ||
        lower.startsWith('search_play_') ||
        lower.startsWith('quick_') ||
        lower.startsWith('plugin_play_') ||
        lower.startsWith('hotpic_') ||
        lower.startsWith('gaia_') ||
        lower.startsWith('sports_') ||
        lower.startsWith('framextv_') ||
        (lower.startsWith('vm_') && !lower.startsWith('vm_save_')) ||
        lower.startsWith('kb_') ||
        lower.startsWith('study_') ||
        lower.startsWith('pw_') ||
        lower.startsWith('chat_vid_') ||
        lower.startsWith('grid_vid_');
  }

  /// Whether this link is temporary and should not be saved automatically to library
  bool get isTemp => isTempId(id);

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'userName': userName,
      'userAvatar': userAvatar,
      'title': title,
      'description': description,
      'originalUrl': originalUrl,
      'extractedMp4Url': extractedMp4Url,
      'thumbnailUrl': thumbnailUrl,
      'category': category,
      'isPublic': isPublic,
      'views': views,
      'likes': likes,
      'savedByUsers': savedByUsers,
      'isPortrait': isPortrait,
      'createdAt': createdAt.toIso8601String(),
      'isImage': isImage,
      'albumId': albumId,
      'albumName': albumName,
      'hasCustomThumbnail': hasCustomThumbnail,
      'hasCustomTitle': hasCustomTitle,
      'extractedAt': extractedAt?.toIso8601String(),
      'isProcessing': isProcessing,
      'processingStatus': processingStatus,
      'duration': duration,
      'videoUploadDate': videoUploadDate,
    };
  }

  factory LinkModel.fromMap(Map<String, dynamic> map, String docId) {
    DateTime parsedDate;
    if (map['createdAt'] is String) {
      parsedDate = DateTime.tryParse(map['createdAt']) ?? DateTime.now();
    } else {
      parsedDate = DateTime.now();
    }

    DateTime? parsedExtractedAt;
    if (map['extractedAt'] is String) {
      parsedExtractedAt = DateTime.tryParse(map['extractedAt']);
    }

    final rawSaved = map['savedByUsers'];
    List<String> savedList = [];
    if (rawSaved is List) {
      savedList = rawSaved.map((e) => e.toString()).toList();
    }

    final rawIsPublic = map['isPublic'] ?? map['is_public'];
    final bool isPublicVal;
    if (rawIsPublic is bool) {
      isPublicVal = rawIsPublic;
    } else if (rawIsPublic is num) {
      isPublicVal = rawIsPublic == 1;
    } else if (rawIsPublic is String) {
      isPublicVal = rawIsPublic.toLowerCase() == 'true' || rawIsPublic == '1';
    } else {
      isPublicVal = false;
    }

    return LinkModel(
      id: docId,
      userId: map['userId'] ?? '',
      userName: map['userName'] ?? 'Anonymous',
      userAvatar: map['userAvatar'] ?? '',
      title: map['title'] ?? 'Untitled Link',
      description: map['description'] ?? '',
      originalUrl: map['originalUrl'] ?? '',
      extractedMp4Url: map['extractedMp4Url'],
      thumbnailUrl: map['thumbnailUrl'] ?? '',
      category: map['category'] ?? 'Other',
      isPublic: isPublicVal,
      views: (map['views'] as num?)?.toInt() ?? 0,
      likes: (map['likes'] as num?)?.toInt() ?? 0,
      savedByUsers: savedList,
      isPortrait: map['isPortrait'] ?? false,
      createdAt: parsedDate,
      isImage: map['isImage'] ?? false,
      albumId: map['albumId'],
      albumName: map['albumName'],
      hasCustomThumbnail: map['hasCustomThumbnail'] ?? false,
      hasCustomTitle: map['hasCustomTitle'] ?? false,
      extractedAt: parsedExtractedAt,
      isProcessing: map['isProcessing'] ?? false,
      processingStatus: map['processingStatus'],
      duration: map['duration'],
      videoUploadDate: map['videoUploadDate'],
    );
  }

  LinkModel copyWith({
    String? id,
    String? userId,
    String? userName,
    String? userAvatar,
    String? title,
    String? description,
    String? originalUrl,
    String? extractedMp4Url,
    String? thumbnailUrl,
    String? category,
    bool? isPublic,
    int? views,
    int? likes,
    List<String>? savedByUsers,
    bool? isPortrait,
    DateTime? createdAt,
    bool? isImage,
    String? albumId,
    String? albumName,
    bool? hasCustomThumbnail,
    bool? hasCustomTitle,
    DateTime? extractedAt,
    bool? isProcessing,
    String? processingStatus,
    String? duration,
    String? videoUploadDate,
  }) {
    return LinkModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      userName: userName ?? this.userName,
      userAvatar: userAvatar ?? this.userAvatar,
      title: title ?? this.title,
      description: description ?? this.description,
      originalUrl: originalUrl ?? this.originalUrl,
      extractedMp4Url: extractedMp4Url ?? this.extractedMp4Url,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      category: category ?? this.category,
      isPublic: isPublic ?? this.isPublic,
      views: views ?? this.views,
      likes: likes ?? this.likes,
      savedByUsers: savedByUsers ?? this.savedByUsers,
      isPortrait: isPortrait ?? this.isPortrait,
      createdAt: createdAt ?? this.createdAt,
      isImage: isImage ?? this.isImage,
      albumId: albumId ?? this.albumId,
      albumName: albumName ?? this.albumName,
      hasCustomThumbnail: hasCustomThumbnail ?? this.hasCustomThumbnail,
      hasCustomTitle: hasCustomTitle ?? this.hasCustomTitle,
      extractedAt: extractedAt ?? this.extractedAt,
      isProcessing: isProcessing ?? this.isProcessing,
      processingStatus: processingStatus ?? this.processingStatus,
      duration: duration ?? this.duration,
      videoUploadDate: videoUploadDate ?? this.videoUploadDate,
    );
  }

  /// Convenience getter for originalUrl
  String get url => originalUrl;

  /// Convenience getter for display thumbnail
  String get effectiveThumbnailUrl => thumbnailUrl.isNotEmpty ? thumbnailUrl : originalUrl;

  /// Safely parse duration string into a Duration object
  static Duration? parseDuration(String? str) {
    if (str == null || str.trim().isEmpty) return null;
    final s = str.trim();
    if (s.contains(':')) {
      final parts = s.split(':').map((e) => int.tryParse(e.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0).toList();
      if (parts.length == 3) {
        return Duration(hours: parts[0], minutes: parts[1], seconds: parts[2]);
      } else if (parts.length == 2) {
        return Duration(minutes: parts[0], seconds: parts[1]);
      }
    }
    if (s.contains('h') || s.contains('m') || s.contains('s') || s.contains('min')) {
      int h = 0, m = 0, sec = 0;
      final hMatch = RegExp(r'(\d+)\s*h', caseSensitive: false).firstMatch(s);
      if (hMatch != null) h = int.tryParse(hMatch.group(1)!) ?? 0;
      final mMatch = RegExp(r'(\d+)\s*(?:m|min)', caseSensitive: false).firstMatch(s);
      if (mMatch != null) m = int.tryParse(mMatch.group(1)!) ?? 0;
      final sMatch = RegExp(r'(\d+)\s*s', caseSensitive: false).firstMatch(s);
      if (sMatch != null) sec = int.tryParse(sMatch.group(1)!) ?? 0;
      final total = Duration(hours: h, minutes: m, seconds: sec);
      if (total > Duration.zero) return total;
    }
    final numVal = int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), ''));
    if (numVal != null && numVal > 0) {
      if (numVal > 100000) return Duration(milliseconds: numVal);
      return Duration(seconds: numVal);
    }
    return null;
  }

  /// Parsed Duration object if available
  Duration? get parsedDuration => parseDuration(duration);

  /// Clean display duration string (e.g. "2h 22m", "45:10", "12:34")
  String get displayDuration {
    if (duration != null && duration!.trim().isNotEmpty) {
      final d = duration!.trim();
      if (d != "00:00" && d != "0:00") return d;
    }
    final p = parsedDuration;
    if (p != null && p > Duration.zero) {
      final h = p.inHours;
      final m = p.inMinutes.remainder(60);
      final s = p.inSeconds.remainder(60);
      if (h > 0) {
        return "${h}h ${m.toString().padLeft(2, '0')}m";
      }
      return "${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}";
    }
    return "";
  }
}


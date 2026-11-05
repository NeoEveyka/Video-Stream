import '../models/link_model.dart';
import '../utils/string_utils.dart';

/// Systematic data model for a Liked Video entry
class LikedVideoModel {
  final String id;
  final String userId;
  final String linkId;
  final String title;
  final String originalUrl;
  final String? extractedMp4Url;
  final String thumbnailUrl;
  final String category;
  final String? duration;
  final bool isPortrait;
  final DateTime likedAt;

  LikedVideoModel({
    required this.id,
    required this.userId,
    required this.linkId,
    required this.title,
    required this.originalUrl,
    this.extractedMp4Url,
    this.thumbnailUrl = '',
    this.category = 'General',
    this.duration,
    this.isPortrait = false,
    required this.likedAt,
  });

  /// Clean title without media resolution / codec tags
  String get cleanTitle => StringUtils.cleanMediaTitle(title);

  /// Direct playable URL
  String get playableUrl =>
      (extractedMp4Url != null && extractedMp4Url!.isNotEmpty)
          ? extractedMp4Url!
          : originalUrl;

  /// Effective thumbnail preview
  String get effectiveThumbnailUrl =>
      thumbnailUrl.isNotEmpty ? thumbnailUrl : originalUrl;

  Map<String, dynamic> toMap() => {
        'id': id,
        'userId': userId,
        'linkId': linkId,
        'title': title,
        'originalUrl': originalUrl,
        'extractedMp4Url': extractedMp4Url,
        'thumbnailUrl': thumbnailUrl,
        'category': category,
        'duration': duration,
        'isPortrait': isPortrait,
        'likedAt': likedAt.toIso8601String(),
      };

  factory LikedVideoModel.fromMap(Map<String, dynamic> map) => LikedVideoModel(
        id: map['id']?.toString() ?? '',
        userId: map['userId']?.toString() ?? '',
        linkId: map['linkId']?.toString() ?? '',
        title: map['title']?.toString() ?? '',
        originalUrl: map['originalUrl']?.toString() ?? '',
        extractedMp4Url: map['extractedMp4Url']?.toString(),
        thumbnailUrl: map['thumbnailUrl']?.toString() ?? '',
        category: map['category']?.toString() ?? 'General',
        duration: map['duration']?.toString(),
        isPortrait: map['isPortrait'] == true || map['isPortrait'] == 1,
        likedAt: map['likedAt'] != null
            ? DateTime.tryParse(map['likedAt'].toString()) ?? DateTime.now()
            : DateTime.now(),
      );

  /// Convert into standard LinkModel for seamless playback in VideoPlayerScreen
  LinkModel toLinkModel() {
    return LinkModel(
      id: linkId.isNotEmpty ? linkId : 'liked_$id',
      userId: userId,
      title: title.isNotEmpty ? title : 'Liked Video',
      originalUrl: originalUrl,
      extractedMp4Url: extractedMp4Url,
      thumbnailUrl: thumbnailUrl,
      category: category.isNotEmpty ? category : 'General',
      duration: duration,
      isPortrait: isPortrait,
      createdAt: likedAt,
      isPublic: false,
    );
  }

  /// Construct a LikedVideoModel from a LinkModel
  factory LikedVideoModel.fromLinkModel(LinkModel link, String userId) {
    final cleanId = link.id.isNotEmpty
        ? link.id
        : 'vid_${link.originalUrl.hashCode.abs()}';
    return LikedVideoModel(
      id: 'liked_${cleanId}_$userId',
      userId: userId,
      linkId: link.id,
      title: link.title.isNotEmpty
          ? link.title
          : (link.originalUrl.isNotEmpty ? link.originalUrl : 'Liked Video'),
      originalUrl: link.originalUrl,
      extractedMp4Url: link.extractedMp4Url,
      thumbnailUrl: link.thumbnailUrl.isNotEmpty
          ? link.thumbnailUrl
          : link.effectiveThumbnailUrl,
      category: link.category.isNotEmpty ? link.category : 'General',
      duration: link.duration,
      isPortrait: link.isPortrait,
      likedAt: DateTime.now(),
    );
  }
}

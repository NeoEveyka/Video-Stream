import 'package:flutter/material.dart';
import '../models/liked_video_model.dart';
import '../models/link_model.dart';
import '../services/liked_videos_service.dart';

/// Provider for managing Liked Videos state across the entire application
class LikedVideosProvider extends ChangeNotifier {
  List<LikedVideoModel> _likedVideos = [];
  bool _isLoaded = false;
  bool _isLoading = false;
  String _currentUserId = '';

  List<LikedVideoModel> get likedVideos => List.unmodifiable(_likedVideos);
  int get count => _likedVideos.length;
  bool get isLoaded => _isLoaded;
  bool get isLoading => _isLoading;
  String get currentUserId => _currentUserId;

  /// Load liked videos for current user
  Future<void> load(String userId) async {
    _currentUserId = userId.trim().isEmpty ? 'guest_user' : userId.trim();
    _isLoading = true;
    notifyListeners();

    try {
      final items = await LikedVideosService.loadLikedVideos(_currentUserId);
      _likedVideos = List<LikedVideoModel>.from(items);
      _isLoaded = true;
    } catch (e) {
      debugPrint("LikedVideosProvider load error: $e");
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Check whether a video is liked by looking up its id, linkId, originalUrl, or extractedMp4Url
  bool isLiked({
    String? id,
    String? linkId,
    String? originalUrl,
    String? extractedMp4Url,
    LinkModel? link,
  }) {
    final effId = id ?? link?.id;
    final effLinkId = linkId ?? link?.id;
    final effOrigUrl = originalUrl ?? link?.originalUrl;
    final effExtUrl = extractedMp4Url ?? link?.extractedMp4Url;

    // Check RAM list first
    final normOrig = effOrigUrl?.trim().toLowerCase().replaceAll(RegExp(r'/+$'), '') ?? '';
    final normExt = effExtUrl?.trim().toLowerCase().replaceAll(RegExp(r'/+$'), '') ?? '';

    for (final item in _likedVideos) {
      if (effId != null && effId.isNotEmpty && (item.id == effId || item.linkId == effId)) {
        return true;
      }
      if (effLinkId != null && effLinkId.isNotEmpty && (item.linkId == effLinkId || item.id == effLinkId)) {
        return true;
      }
      if (normOrig.isNotEmpty) {
        final itemOrig = item.originalUrl.trim().toLowerCase().replaceAll(RegExp(r'/+$'), '');
        if (itemOrig == normOrig) return true;
        if (item.extractedMp4Url != null) {
          final itemExt = item.extractedMp4Url!.trim().toLowerCase().replaceAll(RegExp(r'/+$'), '');
          if (itemExt == normOrig) return true;
        }
      }
      if (normExt.isNotEmpty) {
        if (item.extractedMp4Url != null) {
          final itemExt = item.extractedMp4Url!.trim().toLowerCase().replaceAll(RegExp(r'/+$'), '');
          if (itemExt == normExt) return true;
        }
        final itemOrig = item.originalUrl.trim().toLowerCase().replaceAll(RegExp(r'/+$'), '');
        if (itemOrig == normExt) return true;
      }
    }

    // Fallback to service
    if (_currentUserId.isNotEmpty) {
      return LikedVideosService.isLiked(
        _currentUserId,
        id: effId,
        linkId: effLinkId,
        originalUrl: effOrigUrl,
        extractedMp4Url: effExtUrl,
      );
    }

    return false;
  }

  /// Toggle like state of a video. Returns true if liked, false if unliked.
  Future<bool> toggleLike(String userId, LinkModel link) async {
    final effectiveUid = userId.trim().isEmpty ? 'guest_user' : userId.trim();
    if (_currentUserId != effectiveUid && effectiveUid.isNotEmpty) {
      _currentUserId = effectiveUid;
    }

    final currentlyLiked = isLiked(
      id: link.id,
      linkId: link.id,
      originalUrl: link.originalUrl,
      extractedMp4Url: link.extractedMp4Url,
    );

    if (currentlyLiked) {
      // Unlike
      await removeLike(
        effectiveUid,
        id: link.id,
        linkId: link.id,
        originalUrl: link.originalUrl,
      );
      return false;
    } else {
      // Like
      final likedItem = LikedVideoModel.fromLinkModel(link, effectiveUid);

      // Optimistic RAM update
      _likedVideos.removeWhere((item) =>
          (link.id.isNotEmpty && (item.linkId == link.id || item.id == link.id)) ||
          (link.originalUrl.isNotEmpty &&
              item.originalUrl.trim().toLowerCase() == link.originalUrl.trim().toLowerCase()));
      _likedVideos.insert(0, likedItem);
      notifyListeners();

      // Database persistence
      await LikedVideosService.saveLikedVideo(effectiveUid, likedItem);
      return true;
    }
  }

  /// Remove a video from liked videos
  Future<bool> removeLike(
    String userId, {
    String? id,
    String? linkId,
    String? originalUrl,
  }) async {
    final effectiveUid = userId.trim().isEmpty ? 'guest_user' : userId.trim();
    final normUrl = originalUrl?.trim().toLowerCase().replaceAll(RegExp(r'/+$'), '');

    // Optimistic RAM update
    final initialLength = _likedVideos.length;
    _likedVideos.removeWhere((item) {
      if (id != null && id.isNotEmpty && item.id == id) return true;
      if (linkId != null && linkId.isNotEmpty && item.linkId == linkId) return true;
      if (normUrl != null && normUrl.isNotEmpty) {
        final itemUrl = item.originalUrl.trim().toLowerCase().replaceAll(RegExp(r'/+$'), '');
        if (itemUrl == normUrl) return true;
      }
      return false;
    });

    if (_likedVideos.length != initialLength) {
      notifyListeners();
    }

    // Persist removal in database
    return await LikedVideosService.removeLikedVideo(
      effectiveUid,
      id: id,
      linkId: linkId,
      originalUrl: originalUrl,
    );
  }

  /// Clear all liked videos for current user
  Future<void> clearAll(String userId) async {
    final effectiveUid = userId.trim().isEmpty ? 'guest_user' : userId.trim();
    _likedVideos.clear();
    notifyListeners();
    await LikedVideosService.clearAllLikedVideos(effectiveUid);
  }
}

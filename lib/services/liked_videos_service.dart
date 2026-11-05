import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/liked_video_model.dart';

/// High-performance systematic Database & Cache Service for Liked Videos
/// Combines 0ms in-memory RAM cache with dual persistence (SharedPreferences + JSON File Database)
class LikedVideosService {
  static const String _prefPrefix = 'liked_videos_v1_';
  static Directory? _dbDir;

  // In-memory RAM cache keyed by userId
  static final Map<String, List<LikedVideoModel>> _memoryCache = {};

  static String _normalizeUrl(String url) {
    return url.trim().toLowerCase().replaceAll(RegExp(r'/+$'), '');
  }

  static Future<Directory> _getDbDirectory() async {
    if (_dbDir != null) return _dbDir!;
    final appDocDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(appDocDir.path, 'LinkStream_Liked_Db'));
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    _dbDir = dir;
    return dir;
  }

  /// Load all liked videos for a specific user (Systematic, zero-latency RAM first, then persistent DB)
  static Future<List<LikedVideoModel>> loadLikedVideos(String userId) async {
    final effectiveUid = userId.trim().isEmpty ? 'guest_user' : userId.trim();

    // 1. Check in-memory cache
    if (_memoryCache.containsKey(effectiveUid)) {
      return List.unmodifiable(_memoryCache[effectiveUid]!);
    }

    List<LikedVideoModel> results = [];

    // 2. Try loading from JSON File Database
    try {
      final dir = await _getDbDirectory();
      final file = File(p.join(dir.path, 'liked_videos_$effectiveUid.json'));
      if (await file.exists()) {
        final content = await file.readAsString();
        if (content.isNotEmpty) {
          final List<dynamic> decoded = jsonDecode(content);
          results = decoded
              .map((e) => LikedVideoModel.fromMap(Map<String, dynamic>.from(e)))
              .toList();
        }
      }
    } catch (e) {
      debugPrint("LikedVideosService: File DB load error: $e");
    }

    // 3. Fallback to SharedPreferences if file was empty or missing
    if (results.isEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString('$_prefPrefix$effectiveUid');
        if (raw != null && raw.isNotEmpty) {
          final List<dynamic> decoded = jsonDecode(raw);
          results = decoded
              .map((e) => LikedVideoModel.fromMap(Map<String, dynamic>.from(e)))
              .toList();
          // Backport to file DB
          _saveToFile(effectiveUid, results);
        }
      } catch (e) {
        debugPrint("LikedVideosService: SharedPreferences load error: $e");
      }
    }

    // Sort by likedAt descending (most recently liked first)
    results.sort((a, b) => b.likedAt.compareTo(a.likedAt));

    _memoryCache[effectiveUid] = results;
    return List.unmodifiable(results);
  }

  /// Save / Record a liked video into the database
  static Future<bool> saveLikedVideo(
    String userId,
    LikedVideoModel item,
  ) async {
    final effectiveUid = userId.trim().isEmpty ? 'guest_user' : userId.trim();
    final list = _memoryCache[effectiveUid] != null
        ? List<LikedVideoModel>.from(_memoryCache[effectiveUid]!)
        : await _loadFresh(effectiveUid);

    final normUrl = _normalizeUrl(item.originalUrl);

    // Remove existing if duplicate
    list.removeWhere((existing) {
      if (item.linkId.isNotEmpty && existing.linkId == item.linkId) return true;
      if (item.id.isNotEmpty && existing.id == item.id) return true;
      if (normUrl.isNotEmpty && _normalizeUrl(existing.originalUrl) == normUrl) {
        return true;
      }
      return false;
    });

    // Insert at front
    list.insert(0, item);
    _memoryCache[effectiveUid] = list;

    // Persist to database asynchronously
    await _persistAll(effectiveUid, list);
    return true;
  }

  /// Remove a liked video from the database
  static Future<bool> removeLikedVideo(
    String userId, {
    String? id,
    String? linkId,
    String? originalUrl,
  }) async {
    final effectiveUid = userId.trim().isEmpty ? 'guest_user' : userId.trim();
    final list = _memoryCache[effectiveUid] != null
        ? List<LikedVideoModel>.from(_memoryCache[effectiveUid]!)
        : await _loadFresh(effectiveUid);

    final normUrl = originalUrl != null ? _normalizeUrl(originalUrl) : '';

    final initialCount = list.length;
    list.removeWhere((item) {
      if (id != null && id.isNotEmpty && item.id == id) return true;
      if (linkId != null && linkId.isNotEmpty && item.linkId == linkId) {
        return true;
      }
      if (normUrl.isNotEmpty && _normalizeUrl(item.originalUrl) == normUrl) {
        return true;
      }
      return false;
    });

    if (list.length != initialCount) {
      _memoryCache[effectiveUid] = list;
      await _persistAll(effectiveUid, list);
      return true;
    }
    return false;
  }

  /// Check whether a video is liked
  static bool isLiked(
    String userId, {
    String? id,
    String? linkId,
    String? originalUrl,
    String? extractedMp4Url,
  }) {
    final effectiveUid = userId.trim().isEmpty ? 'guest_user' : userId.trim();
    final cached = _memoryCache[effectiveUid];
    if (cached == null || cached.isEmpty) return false;

    final normOrig = originalUrl != null ? _normalizeUrl(originalUrl) : '';
    final normExt =
        extractedMp4Url != null ? _normalizeUrl(extractedMp4Url) : '';

    for (final item in cached) {
      if (id != null && id.isNotEmpty && (item.id == id || item.linkId == id)) {
        return true;
      }
      if (linkId != null &&
          linkId.isNotEmpty &&
          (item.linkId == linkId || item.id == linkId)) {
        return true;
      }
      if (normOrig.isNotEmpty) {
        if (_normalizeUrl(item.originalUrl) == normOrig) return true;
        if (item.extractedMp4Url != null &&
            _normalizeUrl(item.extractedMp4Url!) == normOrig) {
          return true;
        }
      }
      if (normExt.isNotEmpty) {
        if (item.extractedMp4Url != null &&
            _normalizeUrl(item.extractedMp4Url!) == normExt) {
          return true;
        }
        if (_normalizeUrl(item.originalUrl) == normExt) return true;
      }
    }
    return false;
  }

  /// Clear all liked videos for a user
  static Future<void> clearAllLikedVideos(String userId) async {
    final effectiveUid = userId.trim().isEmpty ? 'guest_user' : userId.trim();
    _memoryCache[effectiveUid] = [];
    await _persistAll(effectiveUid, []);
  }

  // ── Helper Persistence Routines ───────────────────────────────────────────

  static Future<List<LikedVideoModel>> _loadFresh(String effectiveUid) async {
    return await loadLikedVideos(effectiveUid);
  }

  static Future<void> _persistAll(
    String effectiveUid,
    List<LikedVideoModel> list,
  ) async {
    await Future.wait([
      _saveToPrefs(effectiveUid, list),
      _saveToFile(effectiveUid, list),
    ]);
  }

  static Future<void> _saveToPrefs(
    String effectiveUid,
    List<LikedVideoModel> list,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = jsonEncode(list.map((e) => e.toMap()).toList());
      await prefs.setString('$_prefPrefix$effectiveUid', jsonStr);
    } catch (e) {
      debugPrint("LikedVideosService: Save to prefs error: $e");
    }
  }

  static Future<void> _saveToFile(
    String effectiveUid,
    List<LikedVideoModel> list,
  ) async {
    try {
      final dir = await _getDbDirectory();
      final file = File(p.join(dir.path, 'liked_videos_$effectiveUid.json'));
      final jsonStr = jsonEncode(list.map((e) => e.toMap()).toList());
      await file.writeAsString(jsonStr, flush: true);
    } catch (e) {
      debugPrint("LikedVideosService: Save to file error: $e");
    }
  }
}

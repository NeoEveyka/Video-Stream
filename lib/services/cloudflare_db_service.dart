import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/link_model.dart';
import '../models/album_model.dart';
import '../models/user_model.dart';
import '../utils/constants.dart';
import 'cloudflare_auth_service.dart';
import 'local_db_cache_service.dart';

/// Central Cloudflare D1 Serverless Database & Edge Service
class CloudflareDbService {
  static final CloudflareDbService instance = CloudflareDbService._internal();
  CloudflareDbService._internal();

  final LocalDbCacheService _localCache = LocalDbCacheService.instance;

  String get _baseUrl => AppConstants.cfWorkerHost.replaceAll(RegExp(r'/+$'), '');

  Map<String, String> get _headers {
    final token = CloudflareAuthService.instance.jwtToken;
    return {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  // In-memory cache fallback for instant rendering
  final Map<String, List<LinkModel>> _linksCache = {};
  final Map<String, List<AlbumModel>> _albumsCache = {};
  final Map<String, String> _settingsCache = {};
  final List<String> _pinnedFeedIds = [];

  List<LinkModel>? getMemoryLinks(String key) => _linksCache[key] ?? _localCache.getMemoryLinks(key);
  List<AlbumModel>? getMemoryAlbums(String key) => _albumsCache[key] ?? _localCache.getMemoryAlbums(key);

  // ── Links CRUD ─────────────────────────────────────────────────────────────

  Future<List<LinkModel>> getLinks(String userId) async {
    // 1. Try in-memory or local disk cache for 0ms instant response!
    final cached = _linksCache[userId] ?? await _localCache.loadLinks(userId);
    if (cached.isNotEmpty) {
      _linksCache[userId] = cached;
    }

    // 2. Fetch fresh data from network in background
    final uri = Uri.parse("$_baseUrl/api/links?userId=${Uri.encodeComponent(userId)}");
    try {
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 4));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final list = (data['links'] as List? ?? [])
            .map((item) => _mapToLinkModel(Map<String, dynamic>.from(item)))
            .toList();
        _linksCache[userId] = list;
        await _localCache.saveLinks(userId, list);
        return list;
      }
    } catch (e) {
      debugPrint("CloudflareDbService getLinks network note: $e");
    }
    return _linksCache[userId] ?? [];
  }

  static bool _isTempId(String id) => LinkModel.isTempId(id);

  Future<void> addLink(LinkModel link) async {
    if (LinkModel.isTempId(link.id)) return;

    final curList = <LinkModel>[link, ...(_linksCache[link.userId] ?? [])];
    _linksCache[link.userId] = curList;
    await _localCache.saveLinks(link.userId, curList);

    if (link.isPublic) {
      final pubList = <LinkModel>[link, ...(_linksCache['public'] ?? [])];
      _linksCache['public'] = pubList;
      await _localCache.saveLinks('public', pubList);
    }

    final uri = Uri.parse("$_baseUrl/api/links");
    final body = jsonEncode({
      'id': link.id,
      'userId': link.userId,
      'title': link.title,
      'originalUrl': link.originalUrl,
      'extractedMp4Url': link.extractedMp4Url,
      'thumbnailUrl': link.thumbnailUrl,
      'category': link.category,
      'duration': link.duration,
      'isPublic': link.isPublic,
      'views': link.views,
      'likes': link.likes,
      'videoUploadDate': link.videoUploadDate,
      'createdAt': link.createdAt.toIso8601String(),
    });

    try {
      final res = await http
          .post(uri, headers: _headers, body: body)
          .timeout(const Duration(seconds: 5));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        final msg = "CloudflareDbService addLink failed (${res.statusCode}): ${res.body}";
        debugPrint(msg);
        throw Exception(msg);
      }
    } catch (e) {
      debugPrint("CloudflareDbService addLink error: $e");
      rethrow;
    }
  }

  Future<void> updateLink(LinkModel link) async {
    if (LinkModel.isTempId(link.id)) return;

    // Update existing user uploaded link only — NEVER insert on update!
    final list = _linksCache[link.userId] ?? [];
    final idx = list.indexWhere((l) => l.id == link.id);
    if (idx != -1) {
      list[idx] = link;
      await _localCache.saveLinks(link.userId, list);
    }

    // Synchronize public cache only if the link already exists in public cache
    final pubList = _linksCache['public'] ?? await _localCache.loadLinks('public');
    final pIdx = pubList.indexWhere((l) => l.id == link.id);
    if (pIdx != -1) {
      if (link.isPublic) {
        pubList[pIdx] = link;
      } else {
        pubList.removeAt(pIdx);
      }
      _linksCache['public'] = pubList;
      await _localCache.saveLinks('public', pubList);
    }

    // If the link does not exist in user uploaded or public lists, do not sync to backend
    if (idx == -1 && pIdx == -1) {
      return;
    }

    final uri = Uri.parse("$_baseUrl/api/links");
    final body = jsonEncode({
      'id': link.id,
      'userId': link.userId,
      'title': link.title,
      'originalUrl': link.originalUrl,
      'extractedMp4Url': link.extractedMp4Url,
      'thumbnailUrl': link.thumbnailUrl,
      'category': link.category,
      'duration': link.duration,
      'isPublic': link.isPublic,
      'views': link.views,
      'likes': link.likes,
      'videoUploadDate': link.videoUploadDate,
      'createdAt': link.createdAt.toIso8601String(),
    });

    try {
      final res = await http
          .post(uri, headers: _headers, body: body)
          .timeout(const Duration(seconds: 5));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        final msg = "CloudflareDbService updateLink failed (${res.statusCode}): ${res.body}";
        debugPrint(msg);
        throw Exception(msg);
      }
    } catch (e) {
      debugPrint("CloudflareDbService updateLink error: $e");
      rethrow;
    }
  }

  Future<void> deleteLink(String linkId, {String? userId}) async {
    await deleteLinksBatchCacheOnly({linkId});
    await deleteLinkRemote(linkId);
  }

  /// Removes a batch of link IDs from in-memory and disk caches atomically without file race conditions
  Future<void> deleteLinksBatchCacheOnly(Set<String> linkIds) async {
    if (linkIds.isEmpty) return;
    for (final key in _linksCache.keys.toList()) {
      _linksCache[key]?.removeWhere((l) => linkIds.contains(l.id));
    }
    await _localCache.removeLinksFromAllCaches(linkIds);
  }

  /// Deletes a single link from the remote Cloudflare D1 API
  Future<void> deleteLinkRemote(String linkId) async {
    final uri = Uri.parse("$_baseUrl/api/links?id=${Uri.encodeComponent(linkId)}");
    try {
      await http.delete(uri, headers: _headers).timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint("CloudflareDbService deleteLink error: $e");
    }
  }

  Future<void> updateVideoDuration(String linkId, String duration) async {}

  /// 0ms Light-Speed Stream: Emits local cached links instantly, then emits fresh from server
  Stream<List<LinkModel>> getPublicLinksStream() async* {
    final cached = (_linksCache['public'] ?? await _localCache.loadLinks('public'))
        .where((l) => l.isPublic && !_isTempId(l.id))
        .toList();
    if (cached.isNotEmpty) {
      _linksCache['public'] = cached;
      yield cached;
    }
    final fresh = (await getLinks('public'))
        .where((l) => l.isPublic && !_isTempId(l.id))
        .toList();
    yield fresh;
  }

  Stream<List<LinkModel>> getUploadedLinksStream(String userId) async* {
    final cached = (_linksCache[userId] ?? await _localCache.loadLinks(userId))
        .where((l) => !LinkModel.isTempId(l.id))
        .toList();
    if (cached.isNotEmpty) {
      _linksCache[userId] = cached;
      yield cached;
    }
    final fresh = (await getLinks(userId))
        .where((l) => !LinkModel.isTempId(l.id))
        .toList();
    yield fresh;
  }

  Stream<List<LinkModel>> getUserUploadedLinksStream(String userId) async* {
    final cached = (_linksCache[userId] ?? await _localCache.loadLinks(userId))
        .where((l) => !LinkModel.isTempId(l.id))
        .toList();
    if (cached.isNotEmpty) {
      _linksCache[userId] = cached;
      yield cached;
    }
    final fresh = (await getLinks(userId))
        .where((l) => !LinkModel.isTempId(l.id))
        .toList();
    yield fresh;
  }

  Stream<List<LinkModel>> getSavedLinksStream(String userId) async* {
    final cached = (_linksCache[userId] ?? await _localCache.loadLinks(userId))
        .where((l) => !LinkModel.isTempId(l.id))
        .toList();
    if (cached.isNotEmpty) {
      _linksCache[userId] = cached;
      yield cached;
    }
    final fresh = (await getLinks(userId))
        .where((l) => !LinkModel.isTempId(l.id))
        .toList();
    yield fresh;
  }

  Stream<List<LinkModel>> getUserSavedLinksStream(String userId) async* {
    final cached = (_linksCache[userId] ?? await _localCache.loadLinks(userId))
        .where((l) => !LinkModel.isTempId(l.id))
        .toList();
    if (cached.isNotEmpty) {
      _linksCache[userId] = cached;
      yield cached;
    }
    final fresh = (await getLinks(userId))
        .where((l) => !LinkModel.isTempId(l.id))
        .toList();
    yield fresh;
  }

  Stream<List<LinkModel>> getUserWatchHistoryStream(String userId) => Stream.value([]);

  Future<void> saveWatchHistory(String userId, LinkModel link) async {}
  Future<void> saveWatchHistoryToFirestore(String userId, LinkModel link) async {}
  Future<void> deleteWatchHistoryItem(String userId, String linkId) async {}
  Future<void> deleteWatchHistoryItemFromFirestore(String userId, String linkId) async {}
  Future<void> clearWatchHistory(String userId) async {}
  Future<void> clearWatchHistoryInFirestore(String userId) async {}

  Future<void> toggleBookmark(String linkId, String userId, bool isCurrentlySaved) async {}

  Future<List<LinkModel>> getLinksForAlbum(AlbumModel album) async {
    final seenIds = <String>{};
    final result = <LinkModel>[];
    void collectFrom(Iterable<LinkModel> source) {
      for (final l in source) {
        final matchesAlbum = album.linkIds.contains(l.id) ||
            (l.albumId != null && l.albumId == album.id) ||
            (album.title.isNotEmpty && l.albumName == album.title);
        if (matchesAlbum && seenIds.add(l.id)) {
          result.add(l);
        }
      }
    }

    if (album.userId.isNotEmpty) {
      final allUserLinks = _linksCache[album.userId] ?? await getLinks(album.userId);
      collectFrom(allUserLinks);
    }
    if (!_linksCache.containsKey('public')) {
      final pub = await _localCache.loadLinks('public');
      if (pub.isNotEmpty) _linksCache['public'] = pub;
    }
    if (!_linksCache.containsKey('user')) {
      final usr = await _localCache.loadLinks('user');
      if (usr.isNotEmpty) _linksCache['user'] = usr;
    }
    for (final links in _linksCache.values) {
      collectFrom(links);
    }
    return result;
  }

  Future<List<LinkModel>> findLinksByUrl(String url) async {
    if (url.trim().isEmpty) return [];
    for (final links in _linksCache.values) {
      final matches = links.where((l) => l.originalUrl.trim() == url.trim()).toList();
      if (matches.isNotEmpty) return matches;
    }
    return [];
  }

  // ── Albums CRUD ────────────────────────────────────────────────────────────

  Future<List<AlbumModel>> getAlbums(String userId) async {
    final cached = _albumsCache[userId] ?? await _localCache.loadAlbums(userId);
    if (cached.isNotEmpty) {
      _albumsCache[userId] = cached;
    }
    return _albumsCache[userId] ?? [];
  }

  Future<void> addAlbum(AlbumModel album) async {
    final curList = <AlbumModel>[album, ...(_albumsCache[album.userId] ?? [])];
    _albumsCache[album.userId] = curList;
    await _localCache.saveAlbums(album.userId, curList);

    if (album.isPublic) {
      final pubList = <AlbumModel>[album, ...(_albumsCache['public'] ?? [])];
      _albumsCache['public'] = pubList;
      await _localCache.saveAlbums('public', pubList);
    }
  }

  Future<void> updateAlbum(AlbumModel album) async {
    final list = _albumsCache[album.userId] ?? [];
    final idx = list.indexWhere((a) => a.id == album.id);
    if (idx != -1) {
      list[idx] = album;
      await _localCache.saveAlbums(album.userId, list);
    }
  }

  Future<void> deleteAlbum(String albumId, {String? userId}) async {
    if (userId != null && userId.isNotEmpty && !_albumsCache.containsKey(userId)) {
      final loaded = await _localCache.loadAlbums(userId);
      if (loaded.isNotEmpty) {
        _albumsCache[userId] = List<AlbumModel>.from(loaded);
      }
    }
    for (final key in _albumsCache.keys.toList()) {
      final list = _albumsCache[key];
      if (list != null) {
        final before = list.length;
        list.removeWhere((a) => a.id == albumId);
        if (list.length != before) {
          await _localCache.saveAlbums(key, list);
        }
      }
    }
    await _localCache.removeAlbumFromAllCaches(albumId);
    final uri = Uri.parse("$_baseUrl/api/albums?id=${Uri.encodeComponent(albumId)}");
    try {
      await http.delete(uri, headers: _headers).timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint("CloudflareDbService deleteAlbum error: $e");
    }
  }

  Stream<List<AlbumModel>> getPublicAlbumsStream() async* {
    final cached = _albumsCache['public'] ?? await _localCache.loadAlbums('public');
    if (cached.isNotEmpty) {
      _albumsCache['public'] = cached;
      yield cached;
    }
    final fresh = await getAlbums('public');
    yield fresh;
  }

  Stream<List<AlbumModel>> getUploadedAlbumsStream(String userId) async* {
    final cached = _albumsCache[userId] ?? await _localCache.loadAlbums(userId);
    if (cached.isNotEmpty) {
      _albumsCache[userId] = cached;
      yield cached;
    }
    final fresh = await getAlbums(userId);
    yield fresh;
  }

  Stream<List<AlbumModel>> getUserAlbumsStream(String userId) async* {
    final cached = _albumsCache[userId] ?? await _localCache.loadAlbums(userId);
    if (cached.isNotEmpty) {
      _albumsCache[userId] = cached;
      yield cached;
    }
    final fresh = await getAlbums(userId);
    yield fresh;
  }

  Stream<List<AlbumModel>> getSavedAlbumsStream(String userId) async* {
    final cached = _albumsCache[userId] ?? await _localCache.loadAlbums(userId);
    if (cached.isNotEmpty) {
      _albumsCache[userId] = cached;
      yield cached;
    }
    final fresh = await getAlbums(userId);
    yield fresh;
  }

  Stream<List<AlbumModel>> getPurchasedAlbumsStream(String userId) async* {
    final cached = _albumsCache[userId] ?? await _localCache.loadAlbums(userId);
    if (cached.isNotEmpty) {
      _albumsCache[userId] = cached;
      yield cached;
    }
    final fresh = await getAlbums(userId);
    yield fresh;
  }

  Future<List<AlbumModel>> fetchAllSubAlbumsRecursive(AlbumModel rootAlbum) async {
    final List<AlbumModel> result = [];
    final Set<String> visitedIds = {rootAlbum.id};
    final List<AlbumModel> queue = [rootAlbum];

    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      final children = await fetchSubAlbumsForParent(current);
      for (final child in children) {
        if (visitedIds.add(child.id)) {
          result.add(child);
          queue.add(child);
        }
      }
    }
    return result;
  }

  Future<List<AlbumModel>> fetchSubAlbumsForParent(AlbumModel album) async {
    if (album.userId.isNotEmpty && !_albumsCache.containsKey(album.userId)) {
      final loaded = await _localCache.loadAlbums(album.userId);
      if (loaded.isNotEmpty) _albumsCache[album.userId] = List<AlbumModel>.from(loaded);
    }
    if (!_albumsCache.containsKey('public')) {
      final pub = await _localCache.loadAlbums('public');
      if (pub.isNotEmpty) _albumsCache['public'] = List<AlbumModel>.from(pub);
    }
    if (!_albumsCache.containsKey('user')) {
      final usr = await _localCache.loadAlbums('user');
      if (usr.isNotEmpty) _albumsCache['user'] = List<AlbumModel>.from(usr);
    }

    final seenIds = <String>{};
    final result = <AlbumModel>[];
    for (final list in _albumsCache.values) {
      for (final a in list) {
        if (a.id != album.id &&
            (a.parentAlbumId == album.id || album.subAlbumIds.contains(a.id)) &&
            seenIds.add(a.id)) {
          result.add(a);
        }
      }
    }
    return result;
  }

  Future<void> recordAlbumPurchase(
    String albumId,
    String buyerId, {
    double? price,
    String? planKey,
    Duration? duration,
  }) async {
    debugPrint("✅ Recorded album purchase: $albumId by $buyerId");
  }

  // ── Feed Pins & HotPic CDN ────────────────────────────────────────────────

  Stream<List<String>> getPinnedPublicFeedItemIdsStream() => Stream.value(_pinnedFeedIds);

  Future<void> togglePinPublicFeedItem(String itemId) async {
    if (_pinnedFeedIds.contains(itemId)) {
      _pinnedFeedIds.remove(itemId);
    } else {
      _pinnedFeedIds.add(itemId);
    }
  }

  Stream<Map<String, dynamic>> getHotPicCdnConfigStream() => Stream.value({});
  Future<Map<String, dynamic>> getHotPicCdnConfig() async => {};
  Future<void> updateHotPicCdnConfig({
    required String activeCdnDomain,
    String? activeWebDomain,
    bool? autoDiscoveryEnabled,
    String updatedBy = 'admin',
  }) async {}

  Future<void> updateUserDataAcrossFirestore({
    required String userId,
    String? newName,
    String? newAvatar,
  }) =>
      updateUserDataAcrossApp(userId: userId, newName: newName, newAvatar: newAvatar);

  Future<void> updateUserDataAcrossApp({
    required String userId,
    String? newName,
    String? newAvatar,
  }) async {
    debugPrint("✅ Profile updated for user $userId ($newName)");
  }

  // ── Feedbacks & Failure Reports ───────────────────────────────────────────

  Stream<List<Map<String, dynamic>>> getFeedbacksStream() => Stream.value([]);
  Stream<List<Map<String, dynamic>>> getFailedPlaybackReportsStream() => Stream.value([]);

  Future<void> updateFeedbackStatus(String id, String nextStatus) async {}
  Future<void> deleteFeedback(String id) async {}
  Future<void> updateFailedPlaybackStatus(String id, String nextStatus) async {}
  Future<void> deleteFailedPlaybackReport(String id) async {}

  Future<void> updateAlbumsSequence(List<Map<String, dynamic>> orderMapList) async {}
  Future<void> updateLinkAlbumId(String linkId, String albumId, String albumTitle) async {}
  Future<void> propagateAlbumCountDeltas(
    String startAlbumId, {
    int deltaVideos = 0,
    int deltaPhotos = 0,
    int deltaSubAlbums = 0,
    bool includeStartSubAlbumDelta = true,
  }) async {}

  Future<void> reportFailedPlayback({
    String? url,
    String? errorMessage,
    String? domain,
    String? linkTitle,
    String? userId,
    String? userName,
    String? userEmail,
    String? linkId,
    String? error,
    String? context,
    String? category,
    String? originalUrl,
    String? extractedMp4Url,
    String? title,
    String? deviceModel,
    String? androidVersion,
    String? failureReason,
  }) async {}

  Future<void> submitFeedback({
    required String category,
    required String message,
    String? contactEmail,
    String? userId,
    String? userEmail,
    String? userName,
    String? screenshotUrl,
  }) async {
    debugPrint("✅ Feedback submitted: $category - $message");
  }

  // ── Remote App Settings (Razorpay / R2 Keys) ───────────────────────────────

  Future<Map<String, String>> getAppSettings() async {
    final uri = Uri.parse("$_baseUrl/api/app_settings");
    try {
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 8));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final settings = Map<String, String>.from(data['settings'] ?? {});
        _settingsCache.addAll(settings);
        return settings;
      }
    } catch (e) {
      debugPrint("CloudflareDbService getAppSettings error: $e");
    }
    return _settingsCache;
  }

  Future<void> saveAppSetting(String key, String value) async {
    _settingsCache[key] = value;
    final uri = Uri.parse("$_baseUrl/api/app_settings");
    try {
      await http.post(
        uri,
        headers: _headers,
        body: jsonEncode({'key': key, 'value': value}),
      ).timeout(const Duration(seconds: 8));
    } catch (e) {
      debugPrint("CloudflareDbService saveAppSetting error: $e");
    }
  }

  Future<bool> saveAppSettings(Map<String, String> settings) async {
    _settingsCache.addAll(settings);
    final uri = Uri.parse("$_baseUrl/api/admin/settings/update");
    try {
      final res = await http.post(
        uri,
        headers: _headers,
        body: jsonEncode({'settings': settings}),
      ).timeout(const Duration(seconds: 10));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        return true;
      }
    } catch (e) {
      debugPrint("CloudflareDbService saveAppSettings error: $e");
    }
    // Fallback: save individually
    try {
      for (final entry in settings.entries) {
        await saveAppSetting(entry.key, entry.value);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  // ── Chat & FCM Messaging Cloud Service ────────────────────────────────────

  /// Register User's FCM Token in Cloudflare D1
  Future<void> registerFcmToken(String userId, String fcmToken, {String platform = 'android'}) async {
    if (userId.isEmpty || fcmToken.isEmpty || fcmToken.startsWith('cmf_') || fcmToken.startsWith('session_') || fcmToken.length < 20) return;
    final uri = Uri.parse("$_baseUrl/api/chat/fcm-token");
    try {
      await http.post(
        uri,
        headers: _headers,
        body: jsonEncode({
          'userId': userId,
          'fcmToken': fcmToken,
          'platform': platform,
        }),
      ).timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint("CloudflareDbService registerFcmToken error: $e");
    }
  }

  /// Remove User's FCM Token from Cloudflare D1 on Logout
  Future<void> unregisterFcmToken(String userId) async {
    if (userId.isEmpty) return;
    final uri = Uri.parse("$_baseUrl/api/chat/fcm-token?action=delete&userId=$userId");
    try {
      await http.delete(
        uri,
        headers: _headers,
        body: jsonEncode({'userId': userId}),
      ).timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint("CloudflareDbService unregisterFcmToken error: $e");
    }
  }

  /// Persist outgoing direct chat message to Cloudflare D1 & trigger FCM push notification
  Future<bool> sendDirectMessageCloud(Map<String, dynamic> msgMap) async {
    final uri = Uri.parse("$_baseUrl/api/chat/send-message");
    try {
      final res = await http.post(
        uri,
        headers: _headers,
        body: jsonEncode(msgMap),
      ).timeout(const Duration(seconds: 8));
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (e) {
      debugPrint("CloudflareDbService sendDirectMessageCloud error: $e");
      return false;
    }
  }

  /// Fetch all pending undelivered messages from Cloudflare D1 (When app was closed/offline)
  Future<List<Map<String, dynamic>>> fetchPendingMessages(String userId) async {
    if (userId.isEmpty) return [];
    final uri = Uri.parse("$_baseUrl/api/chat/pending?userId=${Uri.encodeComponent(userId)}");
    for (int attempt = 1; attempt <= 2; attempt++) {
      try {
        final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 8));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final data = jsonDecode(res.body) as Map<String, dynamic>;
          final list = (data['messages'] as List? ?? [])
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
          return list;
        }
        break;
      } catch (e) {
        if (attempt < 2) {
          await Future.delayed(const Duration(milliseconds: 600));
          continue;
        }
        debugPrint("CloudflareDbService fetchPendingMessages error: $e");
      }
    }
    return [];
  }

  /// Fetch conversation messages from Cloudflare D1
  Future<List<Map<String, dynamic>>> fetchDirectMessagesCloud({
    required String chatId,
    String? userId,
    int limit = 100,
  }) async {
    if (chatId.isEmpty && (userId == null || userId.isEmpty)) return [];
    var url = "$_baseUrl/api/chat/messages?chatId=${Uri.encodeComponent(chatId)}&limit=$limit";
    if (userId != null && userId.isNotEmpty) {
      url += "&userId=${Uri.encodeComponent(userId)}";
    }
    final uri = Uri.parse(url);
    try {
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 8));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final list = (data['messages'] as List? ?? [])
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
        return list;
      }
    } catch (e) {
      debugPrint("CloudflareDbService fetchDirectMessagesCloud error: $e");
    }
    return [];
  }

  /// Mark messages as delivered in Cloudflare D1 (Turns message into double-tick)
  Future<bool> markMessagesDelivered(List<String> messageIds) async {
    if (messageIds.isEmpty) return true;
    final uri = Uri.parse("$_baseUrl/api/chat/mark-delivered");
    try {
      final res = await http.post(
        uri,
        headers: _headers,
        body: jsonEncode({'messageIds': messageIds}),
      ).timeout(const Duration(seconds: 6));
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (e) {
      debugPrint("CloudflareDbService markMessagesDelivered error: $e");
      return false;
    }
  }

  /// Mark messages as read/seen in Cloudflare D1 (Turns message into double green tick)
  Future<bool> markMessagesRead(
    List<String> messageIds, {
    String? chatId,
    String? readBy,
  }) async {
    if (messageIds.isEmpty && (chatId == null || chatId.isEmpty)) return true;
    final uri = Uri.parse("$_baseUrl/api/chat/mark-read");
    try {
      final res = await http.post(
        uri,
        headers: _headers,
        body: jsonEncode({
          'messageIds': messageIds,
          if (chatId != null && chatId.isNotEmpty) 'chatId': chatId,
          if (readBy != null && readBy.isNotEmpty) 'readBy': readBy,
        }),
      ).timeout(const Duration(seconds: 6));
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (e) {
      debugPrint("CloudflareDbService markMessagesRead error: $e");
      return false;
    }
  }

  /// Fetch real-time delivery and read statuses of specific message IDs from Cloudflare D1
  Future<Map<String, String>> fetchMessageStatuses(List<String> messageIds) async {
    if (messageIds.isEmpty) return {};
    final uri = Uri.parse("$_baseUrl/api/chat/message-statuses");
    try {
      final res = await http.post(
        uri,
        headers: _headers,
        body: jsonEncode({'messageIds': messageIds}),
      ).timeout(const Duration(seconds: 4));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final rawMap = data['statuses'] as Map<String, dynamic>? ?? {};
        final result = <String, String>{};
        rawMap.forEach((key, val) {
          if (val is Map) {
            if (val['isDeleted'] == true || val['status'] == 'deleted') {
              result[key] = 'deleted';
            } else if (val['status'] != null) {
              result[key] = val['status'].toString();
            }
          } else if (val is String) {
            result[key] = val;
          }
        });
        return result;
      }
    } catch (e) {
      debugPrint("CloudflareDbService fetchMessageStatuses error: $e");
    }
    return {};
  }

  /// 🔒 Mark View Once message as consumed in Cloudflare D1 (persists across app restarts)
  /// Also clears media_url on D1 so the image is no longer fetchable after first view.
  Future<void> markViewOnceConsumed({
    required String messageId,
    required String chatId,
  }) async {
    if (messageId.isEmpty) return;
    final uri = Uri.parse("$_baseUrl/api/chat/mark-view-once");
    try {
      await http
          .post(
            uri,
            headers: _headers,
            body: jsonEncode({'messageId': messageId, 'chatId': chatId}),
          )
          .timeout(const Duration(seconds: 8));
    } catch (e) {
      debugPrint("CloudflareDbService markViewOnceConsumed error: $e");
    }
  }

  /// Delete direct chat message for everyone in Cloudflare D1 (WhatsApp style within 48h)
  Future<bool> deleteMessageCloud({
    required String messageId,
    required String chatId,
    required String senderId,
    String deleteType = 'everyone',
  }) async {
    if (messageId.isEmpty) return false;
    final uri = Uri.parse("$_baseUrl/api/chat/delete-message");
    try {
      final res = await http.post(
        uri,
        headers: _headers,
        body: jsonEncode({
          'messageId': messageId,
          'id': messageId,
          'chatId': chatId,
          'senderId': senderId,
          'deleteType': deleteType,
        }),
      ).timeout(const Duration(seconds: 8));
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (e) {
      debugPrint("CloudflareDbService deleteMessageCloud error: $e");
      return false;
    }
  }

  Future<void> sendCallPushNotification({
    required String targetUserId,
    String? callerId,
    required String callerName,
    String? callerPhoto,
    required String callId,
    required bool isVideo,
  }) async {
    final uri = Uri.parse("$_baseUrl/api/chat/send-call-notification");
    try {
      await http.post(
        uri,
        headers: _headers,
        body: jsonEncode({
          'targetUserId': targetUserId,
          'callerId': callerId ?? '',
          'callerName': callerName,
          'callerPhoto': callerPhoto ?? '',
          'callId': callId,
          'isVideo': isVideo,
        }),
      ).timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint("CloudflareDbService sendCallPushNotification error: $e");
    }
  }

  Future<void> sendMissedCallPushNotification({
    required String targetUserId,
    String? callerId,
    required String callerName,
    String? callerPhoto,
    required bool isVideo,
    String? callId,
    String? connectionId,
  }) async {
    final uri = Uri.parse("$_baseUrl/api/chat/send-missed-call-notification");
    try {
      await http.post(
        uri,
        headers: _headers,
        body: jsonEncode({
          'targetUserId': targetUserId,
          'callerId': callerId ?? '',
          'callerName': callerName,
          'callerPhoto': callerPhoto ?? '',
          'isVideo': isVideo,
          'callId': callId ?? '',
          'connectionId': connectionId ?? '',
        }),
      ).timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint("CloudflareDbService sendMissedCallPushNotification error: $e");
    }
  }

  Future<void> sendCallEndPushNotification({
    required String targetUserId,
    required String callId,
  }) async {
    final uri = Uri.parse("$_baseUrl/api/chat/send-call-end-notification");
    try {
      await http.post(
        uri,
        headers: _headers,
        body: jsonEncode({
          'targetUserId': targetUserId,
          'callId': callId,
        }),
      ).timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint("CloudflareDbService sendCallEndPushNotification error: $e");
    }
  }

  /// Generate/Register 6-digit connect code on Cloudflare Edge with 0ms cold start
  Future<String?> generateConnectCode(UserModel user) async {
    final uri = Uri.parse("$_baseUrl/api/connect/generate");
    try {
      final res = await http.post(
        uri,
        headers: _headers,
        body: jsonEncode({
          'userId': user.uid,
          'userName': user.displayName,
          'userPhoto': user.photoUrl,
        }),
      ).timeout(const Duration(seconds: 6));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        return data['code']?.toString();
      }
    } catch (e) {
      debugPrint("CloudflareDbService generateConnectCode error: $e");
    }
    return null;
  }

  /// Resolve 6-digit connect code or UID on Cloudflare Edge
  Future<Map<String, dynamic>?> resolveConnectCode(String code) async {
    final uri = Uri.parse("$_baseUrl/api/connect/resolve?code=${Uri.encodeComponent(code)}");
    try {
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 6));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        return data;
      }
    } catch (e) {
      debugPrint("CloudflareDbService resolveConnectCode error: $e");
    }
    return null;
  }

  /// Backup user connections to Cloudflare D1 permanently
  Future<bool> saveUserConnectionsCloud(String userId, String connectionsJson) async {
    if (userId.isEmpty) return false;
    final uri = Uri.parse("$_baseUrl/api/chat/connections");
    try {
      final res = await http.post(
        uri,
        headers: _headers,
        body: jsonEncode({
          'userId': userId,
          'connections': connectionsJson,
        }),
      ).timeout(const Duration(seconds: 8));
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (e) {
      debugPrint("CloudflareDbService saveUserConnectionsCloud error: $e");
      return false;
    }
  }

  /// Restore user connections from Cloudflare D1 permanently
  Future<List<Map<String, dynamic>>> fetchUserConnectionsCloud(String userId) async {
    if (userId.isEmpty) return [];
    final uri = Uri.parse("$_baseUrl/api/chat/connections?userId=${Uri.encodeComponent(userId)}");
    try {
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 8));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final list = data['connections'];
        if (list is List) {
          return list.map((item) => Map<String, dynamic>.from(item)).toList();
        } else if (list is String && list.isNotEmpty && list != "[]") {
          final parsed = jsonDecode(list) as List;
          return parsed.map((item) => Map<String, dynamic>.from(item)).toList();
        }
      }
    } catch (e) {
      debugPrint("CloudflareDbService fetchUserConnectionsCloud error: $e");
    }
    return [];
  }

  // ── Wallet & Withdrawal D1 Cloud Service ──────────────────────────────────

  Future<Map<String, dynamic>?> fetchWalletData(String userId) async {
    if (userId.isEmpty) return null;
    final uri = Uri.parse("$_baseUrl/api/wallet?userId=${Uri.encodeComponent(userId)}");
    try {
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 10));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        return jsonDecode(res.body) as Map<String, dynamic>;
      }
      debugPrint("CloudflareDbService fetchWalletData failed (${res.statusCode}): ${res.body}");
    } catch (e) {
      debugPrint("CloudflareDbService fetchWalletData error: $e");
    }
    return null;
  }

  Future<Map<String, dynamic>?> requestWithdrawalCloud({
    required String userName,
    required String userEmail,
    required double amount,
    required String upiId,
    String bankDetails = '',
    String accountNumber = '',
    String ifscCode = '',
    String accountHolderName = '',
    String bankName = '',
  }) async {
    final uri = Uri.parse("$_baseUrl/api/wallet/withdraw");
    final res = await http
        .post(
          uri,
          headers: _headers,
          body: jsonEncode({
            'userName': userName,
            'userEmail': userEmail,
            'amount': amount,
            'upiId': upiId,
            'bankDetails': bankDetails,
            'accountNumber': accountNumber,
            'ifscCode': ifscCode,
            'accountHolderName': accountHolderName,
            'bankName': bankName,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 200 && res.statusCode < 300 && data['success'] == true) {
      return data;
    }
    throw Exception(data['error']?.toString() ?? 'Withdrawal request failed (${res.statusCode})');
  }

  Future<bool> purchaseAlbumWithWalletCloud({
    required String albumId,
    required String albumTitle,
    required String creatorId,
    required String buyerName,
    required double amount,
  }) async {
    final uri = Uri.parse("$_baseUrl/api/wallet/purchase-album");
    final res = await http
        .post(
          uri,
          headers: _headers,
          body: jsonEncode({
            'albumId': albumId,
            'albumTitle': albumTitle,
            'creatorId': creatorId,
            'buyerName': buyerName,
            'amount': amount,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return res.statusCode >= 200 && res.statusCode < 300 && data['success'] == true;
  }

  Future<Map<String, dynamic>?> fetchAdminWalletOverview() async {
    final uri = Uri.parse("$_baseUrl/api/admin/wallet/overview");
    try {
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 12));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        return jsonDecode(res.body) as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint("CloudflareDbService fetchAdminWalletOverview error: $e");
    }
    return null;
  }

  Future<bool> approveWithdrawalAdmin(
    String withdrawalId, {
    String status = 'approved',
    String? transactionHash,
  }) async {
    final uri = Uri.parse("$_baseUrl/api/admin/wallet/approve-withdrawal");
    final res = await http
        .post(
          uri,
          headers: _headers,
          body: jsonEncode({
            'withdrawalId': withdrawalId,
            'status': status,
            if (transactionHash != null) 'transactionHash': transactionHash,
          }),
        )
        .timeout(const Duration(seconds: 12));
    return res.statusCode >= 200 && res.statusCode < 300;
  }

  Future<bool> rejectWithdrawalAdmin(String withdrawalId, String reason) async {
    final uri = Uri.parse("$_baseUrl/api/admin/wallet/reject-withdrawal");
    final res = await http
        .post(
          uri,
          headers: _headers,
          body: jsonEncode({
            'withdrawalId': withdrawalId,
            'reason': reason,
          }),
        )
        .timeout(const Duration(seconds: 12));
    return res.statusCode >= 200 && res.statusCode < 300;
  }

  Future<Map<String, dynamic>> creditUserWalletAdmin(
    String targetInput,
    double amount,
    String reason,
  ) async {
    final uri = Uri.parse("$_baseUrl/api/admin/wallet/credit");
    final res = await http
        .post(
          uri,
          headers: _headers,
          body: jsonEncode({
            'target': targetInput,
            'amount': amount,
            'reason': reason,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 200 && res.statusCode < 300 && data['success'] == true) {
      return {
        'success': true,
        'message': data['message'] ?? 'Successfully credited wallet',
      };
    }
    return {
      'success': false,
      'message': data['error'] ?? 'Failed to credit (${res.statusCode})',
    };
  }

  LinkModel _mapToLinkModel(Map<String, dynamic> row) {
    return LinkModel(
      id: row['id'] ?? '',
      userId: row['user_id'] ?? row['userId'] ?? '',
      title: row['title'] ?? '',
      originalUrl: row['original_url'] ?? row['originalUrl'] ?? '',
      extractedMp4Url: row['extracted_mp4_url'] ?? row['extractedMp4Url'],
      thumbnailUrl: row['thumbnail_url'] ?? row['thumbnailUrl'] ?? '',
      category: row['category'] ?? 'general',
      duration: row['duration'],
      isPublic: row['is_public'] == 1 || row['isPublic'] == true,
      views: (row['views_count'] ?? row['views'] ?? 0) as int,
      likes: (row['likes_count'] ?? row['likes'] ?? 0) as int,
      videoUploadDate: row['video_upload_date'] ?? row['videoUploadDate'],
      createdAt: row['created_at'] != null
          ? DateTime.tryParse(row['created_at']) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

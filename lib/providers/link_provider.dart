import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/link_model.dart';
import '../services/cloudflare_db_service.dart';
import '../services/url_extractor_service.dart';
import '../services/watch_history_service.dart';
import '../services/local_db_cache_service.dart';

import '../utils/content_filter_util.dart';

class LinkProvider extends ChangeNotifier {
  final CloudflareDbService _dbService = CloudflareDbService.instance;

  StreamSubscription? _publicLinksSub;
  StreamSubscription? _uploadedLinksSub;
  StreamSubscription? _savedLinksSub;
  StreamSubscription? _watchHistorySub;

  List<LinkModel> _publicLinks = [];
  List<LinkModel> _uploadedLinks = [];
  List<LinkModel> _savedLinks = [];
  int _savedLinksVersion = 0;
  String _selectedCategory = "All";
  String _searchQuery = "";
  bool _isLoading = false;
  String _currentUserId = '';

  List<LinkModel> _watchHistoryLinks = [];
  final Set<String> _deletedLinkIds = {};

  bool isLinkDeleted(String id) => _deletedLinkIds.contains(id);

  List<LinkModel> get publicLinks => _publicLinks;
  List<LinkModel> get uploadedLinks => _uploadedLinks;
  List<LinkModel> get savedLinks => _savedLinks;
  int get savedLinksVersion => _savedLinksVersion;
  List<LinkModel> get allRawLinks => [..._publicLinks, ..._uploadedLinks, ..._savedLinks];
  List<LinkModel> get watchHistoryLinks =>
      _watchHistoryLinks
          .where((link) =>
              (link.id.isNotEmpty || link.originalUrl.isNotEmpty) &&
              (link.title.isNotEmpty || link.originalUrl.isNotEmpty) &&
              ContentFilterUtil.isLinkVisible(link, isPublicContext: false))
          .toList();
  String get selectedCategory => _selectedCategory;
  String get searchQuery => _searchQuery;
  bool get isLoading => _isLoading;
  String get currentUserId => _currentUserId;

  static const String _deletedIdsKey = 'heyev_deleted_link_ids_v1';

  LinkProvider() {
    _loadInitialCache();
    _loadDeletedIds();
  }

  Future<void> _loadDeletedIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_deletedIdsKey) ?? [];
      if (list.isNotEmpty) {
        _deletedLinkIds.addAll(list);
        _publicLinks.removeWhere((l) => _deletedLinkIds.contains(l.id));
        _uploadedLinks.removeWhere((l) => _deletedLinkIds.contains(l.id));
        _savedLinks.removeWhere((l) => _deletedLinkIds.contains(l.id));
        _watchHistoryLinks.removeWhere((l) => _deletedLinkIds.contains(l.id));
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _persistDeletedId(String linkId) async {
    _deletedLinkIds.add(linkId);
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = _deletedLinkIds.take(500).toList();
      await prefs.setStringList(_deletedIdsKey, list);
    } catch (_) {}
  }

  static bool _isTempLink(LinkModel link) => LinkModel.isTempId(link.id);

  void _loadInitialCache() {
    final cached = _dbService.getMemoryLinks('public');
    if (cached != null && cached.isNotEmpty) {
      _publicLinks = cached.where((l) => l.isPublic && !_isTempLink(l) && !_deletedLinkIds.contains(l.id)).toList();
    }
    _loadInitialWatchHistory();
  }

  Future<void> _loadInitialWatchHistory() async {
    try {
      final localEntries = await WatchHistoryService.loadDeduped(includeTemp: true);
      if (localEntries.isNotEmpty) {
        _watchHistoryLinks = localEntries.map((e) => e.toLinkModel()).toList();
        notifyListeners();
      }
    } catch (e) {
      debugPrint("LinkProvider _loadInitialWatchHistory error: $e");
    }
  }

  @override
  void dispose() {
    _publicLinksSub?.cancel();
    _uploadedLinksSub?.cancel();
    _savedLinksSub?.cancel();
    _watchHistorySub?.cancel();
    super.dispose();
  }

  // Listen to live database streams for public, uploaded, saved, and watch history links
  void listenToStreams(String currentUserId) => listenToFirestoreStreams(currentUserId);

  void listenToFirestoreStreams(String currentUserId) {
    if (_currentUserId == currentUserId && _publicLinksSub != null) {
      return;
    }
    _currentUserId = currentUserId;

    // Load initial user cache immediately if available, strictly excluding temp/stream items
    final cachedUploaded = _dbService.getMemoryLinks(currentUserId);
    if (cachedUploaded != null && cachedUploaded.isNotEmpty) {
      _uploadedLinks = cachedUploaded.where((l) => !_isTempLink(l)).toList();
    }
    _loadSavedLinks(currentUserId);

    _publicLinksSub?.cancel();
    _uploadedLinksSub?.cancel();
    _savedLinksSub?.cancel();
    _watchHistorySub?.cancel();

    _publicLinksSub = _dbService.getPublicLinksStream().listen((firestoreLinks) {
      final List<LinkModel> newList = firestoreLinks
          .where((l) => l.isPublic && !_isTempLink(l) && !_deletedLinkIds.contains(l.id))
          .toList();

      // Deduplicate by normalized URL
      final List<LinkModel> uniqueList = [];
      final Set<String> seenUrls = {};
      for (final item in newList) {
        final norm = _normalizeUrlForComparison(item.originalUrl);
        final key = norm.isNotEmpty ? norm : item.id;
        if (!seenUrls.contains(key)) {
          seenUrls.add(key);
          uniqueList.add(item);
        }
      }

      if (_publicLinks.isEmpty) {
        // Initial app startup: shuffle once for fresh experience
        uniqueList.shuffle();
        _publicLinks = uniqueList;
      } else {
        // Preserve stable order during real-time updates!
        final Map<String, LinkModel> newMap = {for (var item in uniqueList) item.id: item};
        
        final List<LinkModel> updatedList = [];
        final Set<String> processedIds = {};

        // Maintain current display order for existing items
        for (var existing in _publicLinks) {
          if (newMap.containsKey(existing.id)) {
            updatedList.add(newMap[existing.id]!);
            processedIds.add(existing.id);
          }
        }

        // Prepend any brand new links added to Firestore
        for (var item in uniqueList) {
          if (!processedIds.contains(item.id)) {
            updatedList.insert(0, item);
          }
        }

        _publicLinks = updatedList;
      }
      notifyListeners();
    }, onError: (err) {
      debugPrint("LinkProvider public links stream note: $err");
    });

    _uploadedLinksSub = _dbService.getUserUploadedLinksStream(currentUserId).listen((docs) {
      final List<LinkModel> uniqueList = [];
      final Set<String> seenUrls = {};
      for (final link in docs.where((l) => !_isTempLink(l) && !_deletedLinkIds.contains(l.id))) {
        final norm = _normalizeUrlForComparison(link.originalUrl);
        final key = norm.isNotEmpty ? norm : link.id;
        if (!seenUrls.contains(key)) {
          seenUrls.add(key);
          uniqueList.add(link);
        }
      }
      _uploadedLinks = uniqueList;
      notifyListeners();
    }, onError: (err) {
      debugPrint("LinkProvider uploaded links stream note: $err");
    });

    _savedLinksSub = _dbService.getUserSavedLinksStream(currentUserId).listen((docs) {
      final List<LinkModel> uniqueList = [];
      final Set<String> seenUrls = {};
      for (final link in docs.where((l) => l.isSavedBy(currentUserId) && !_isTempLink(l) && !_deletedLinkIds.contains(l.id))) {
        final norm = _normalizeUrlForComparison(link.originalUrl);
        final key = norm.isNotEmpty ? norm : link.id;
        if (!seenUrls.contains(key)) {
          seenUrls.add(key);
          uniqueList.add(link);
        }
      }
      _savedLinks = uniqueList;
      notifyListeners();
    }, onError: (err) {
      debugPrint("LinkProvider saved links stream note: $err");
    });

    _watchHistorySub = _dbService.getUserWatchHistoryStream(currentUserId).listen((docs) async {
      if (docs.isNotEmpty) {
        _watchHistoryLinks = docs;
        notifyListeners();
      } else if (_watchHistoryLinks.isEmpty) {
        await _loadInitialWatchHistory();
      }
    }, onError: (err) {
      debugPrint("LinkProvider watch history stream note: $err");
      _loadInitialWatchHistory();
    });
  }

  /// Randomize / Shuffle Public Feed Links dynamically
  void shufflePublicFeed() {
    _publicLinks.shuffle();
    notifyListeners();
  }

  /// Trigger UI update across public feed listeners
  void notifyFeedUpdate() {
    notifyListeners();
  }

  // Filtered Public Feed Links
  List<LinkModel> get filteredPublicLinks {
    return _publicLinks.where((link) {
      if (!link.isPublic || _isTempLink(link)) {
        return false;
      }
      if (!ContentFilterUtil.isLinkVisible(link, isPublicContext: true, currentUserId: _currentUserId)) {
        return false;
      }
      final matchesCategory =
          _selectedCategory == "All" || link.category == _selectedCategory;
      final matchesSearch = _searchQuery.isEmpty ||
          link.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          link.originalUrl.toLowerCase().contains(_searchQuery.toLowerCase());
      return matchesCategory && matchesSearch;
    }).toList();
  }

  // Filtered Uploaded Links
  List<LinkModel> get filteredUploadedLinks {
    return _uploadedLinks.where((link) {
      if (!ContentFilterUtil.isLinkVisible(link, isPublicContext: false, currentUserId: _currentUserId)) return false;
      return _searchQuery.isEmpty ||
          link.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          link.originalUrl.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();
  }

  // Filtered Saved Links (Only actively bookmarked links by current user)
  List<LinkModel> get filteredSavedLinks {
    return _savedLinks.where((link) {
      if (!ContentFilterUtil.isLinkVisible(link, isPublicContext: false, currentUserId: _currentUserId)) return false;
      final isSaved = _currentUserId.isNotEmpty ? link.isSavedBy(_currentUserId) : true;
      final matchesSearch = _searchQuery.isEmpty ||
          link.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          link.originalUrl.toLowerCase().contains(_searchQuery.toLowerCase());
      return isSaved && matchesSearch;
    }).toList();
  }

  // Recently Viewed History — filters 18+ links based on settings!
  List<LinkModel> get recentHistory => watchHistoryLinks;

  // Extracted MP4/HLS Videos — filters 18+ links based on settings!
  List<LinkModel> get extractedVideos {
    return _uploadedLinks
        .where((link) => link.isExtracted && ContentFilterUtil.isLinkVisible(link, isPublicContext: false, currentUserId: _currentUserId))
        .toList();
  }


  void setCategory(String category) {
    _selectedCategory = category;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  /// Check if a URL has already been saved or uploaded by the user
  /// Check if a URL has already been saved or uploaded by the user
  bool isUrlAlreadySaved(String url, {String? mp4Url}) {
    return getExistingLink(url, mp4Url: mp4Url) != null;
  }

  /// Get existing LinkModel if URL (originalUrl or mp4Url) has already been saved
  LinkModel? getExistingLink(String url, {String? mp4Url}) {
    final cleanUrl = _normalizeUrlForComparison(url);
    final cleanMp4 = mp4Url != null ? _normalizeUrlForComparison(mp4Url) : '';

    if (cleanUrl.isEmpty && cleanMp4.isEmpty) return null;

    bool matches(LinkModel link) {
      final orig = _normalizeUrlForComparison(link.originalUrl);
      final mp4 = _normalizeUrlForComparison(link.extractedMp4Url ?? '');

      if (cleanUrl.isNotEmpty && (orig == cleanUrl || (mp4.isNotEmpty && mp4 == cleanUrl))) {
        return true;
      }
      if (cleanMp4.isNotEmpty && (mp4 == cleanMp4 || (orig.isNotEmpty && orig == cleanMp4))) {
        return true;
      }
      return false;
    }

    for (final link in allRawLinks) {
      if (matches(link)) return link;
    }
    return null;
  }

  static String _normalizeUrlForComparison(String rawUrl) {
    if (rawUrl.trim().isEmpty) return '';
    try {
      String clean = rawUrl.trim().toLowerCase();
      clean = clean.split('#').first.replaceAll(RegExp(r'/+$'), '');

      final uri = Uri.parse(clean);
      final host = uri.host.replaceFirst(RegExp(r'^(?:www\.|m\.)'), '');
      String path = uri.path.replaceAll(RegExp(r'/+$'), '');

      // Pornhub URLs: normalize by viewkey query param
      if (host.contains('pornhub')) {
        final vk = uri.queryParameters['viewkey'];
        if (vk != null && vk.isNotEmpty) {
          return 'pornhub_vk_$vk';
        }
      }
      // PimpBunny URLs: normalize by video slug
      if (host.contains('pimpbunny')) {
        final m = RegExp(r'/videos/([^/]+)').firstMatch(path);
        if (m != null) return 'pimpbunny_${m.group(1)}';
      }
      // xHamster URLs: normalize by video slug
      if (host.contains('xhamster') || host.contains('xhwide')) {
        final m = RegExp(r'/videos/([^/]+)').firstMatch(path);
        if (m != null) return 'xhamster_${m.group(1)}';
      }
      // YouTube URLs: normalize by video ID
      if (host.contains('youtube') || host.contains('youtu.be')) {
        final v = uri.queryParameters['v'];
        if (v != null && v.isNotEmpty) {
          return 'youtube_v_$v';
        }
        final ytShortsMatch = RegExp(r'/(?:shorts|embed|v)/([a-zA-Z0-9_-]+)').firstMatch(path);
        if (ytShortsMatch != null) {
          return 'youtube_v_${ytShortsMatch.group(1)}';
        }
        if (host.contains('youtu.be')) {
          final id = path.replaceFirst('/', '');
          if (id.isNotEmpty) return 'youtube_v_$id';
        }
      }

      // XVideos: normalize by video ID
      if (host.contains('xvideos')) {
        final xvMatch = RegExp(r'video(\d+)').firstMatch(path);
        if (xvMatch != null) return 'xvideos_id_${xvMatch.group(1)}';
      }

      // IndianSexStories: normalize by URL path slug
      if (host.contains('indiansexstories')) {
        final segments = path.split('/').where((s) => s.isNotEmpty).toList();
        final slug = segments.isNotEmpty ? segments.last : path;
        return 'indiansexstories_$slug';
      }

      // Generic normalization: strip tracking query params
      final allowedParams = <String, String>{};
      uri.queryParameters.forEach((key, value) {
        final kLower = key.toLowerCase();
        if (!kLower.startsWith('utm_') &&
            kLower != 'ref' &&
            kLower != 'fbclid' &&
            kLower != 'igshid' &&
            kLower != 'feature' &&
            kLower != 's' &&
            kLower != 't') {
          allowedParams[key] = value;
        }
      });

      final sortedQuery = allowedParams.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      final queryString = sortedQuery.map((e) => '${e.key}=${e.value}').join('&');

      return '$host$path${queryString.isNotEmpty ? '?$queryString' : ''}';
    } catch (_) {
      return rawUrl.trim().toLowerCase().replaceAll(RegExp(r'/+$'), '');
    }
  }

  // Check if a link is saved by the user (checks both model list and _savedLinks cache)
  bool isLinkSaved(String userId, LinkModel? link) {
    if (link == null) return false;
    if (userId.isNotEmpty && link.isSavedBy(userId)) return true;
    final normOrig = _normalizeUrlForComparison(link.originalUrl);
    final normExt = (link.extractedMp4Url != null && link.extractedMp4Url!.isNotEmpty)
        ? _normalizeUrlForComparison(link.extractedMp4Url!)
        : '';
    return _savedLinks.any((item) {
      if (item.id.isNotEmpty && item.id == link.id) return true;
      if (normOrig.isNotEmpty) {
        if (_normalizeUrlForComparison(item.originalUrl) == normOrig) return true;
        if (item.extractedMp4Url != null && _normalizeUrlForComparison(item.extractedMp4Url!) == normOrig) return true;
      }
      if (normExt.isNotEmpty) {
        if (item.extractedMp4Url != null && _normalizeUrlForComparison(item.extractedMp4Url!) == normExt) return true;
        if (_normalizeUrlForComparison(item.originalUrl) == normExt) return true;
      }
      return false;
    });
  }

  // Check if a link is in user's manually added / recent added collection (uploadedLinks)
  bool isLinkInRecentAdded(String userId, LinkModel? link) {
    if (link == null || userId.isEmpty) return false;
    final normOrig = _normalizeUrlForComparison(link.originalUrl);
    final normExt = (link.extractedMp4Url != null && link.extractedMp4Url!.isNotEmpty)
        ? _normalizeUrlForComparison(link.extractedMp4Url!)
        : '';
    return _uploadedLinks.any((item) {
      if (item.userId != userId || _isTempLink(item)) return false;
      if (item.id.isNotEmpty && link.id.isNotEmpty && item.id == link.id) return true;
      if (normOrig.isNotEmpty) {
        if (_normalizeUrlForComparison(item.originalUrl) == normOrig) return true;
        if (item.extractedMp4Url != null && _normalizeUrlForComparison(item.extractedMp4Url!) == normOrig) return true;
      }
      if (normExt.isNotEmpty) {
        if (item.extractedMp4Url != null && _normalizeUrlForComparison(item.extractedMp4Url!) == normExt) return true;
        if (_normalizeUrlForComparison(item.originalUrl) == normExt) return true;
      }
      return false;
    });
  }

  // Find user's matched link in recent added
  LinkModel? findUserRecentLink(String userId, LinkModel? link) {
    if (link == null || userId.isEmpty) return null;
    final normOrig = _normalizeUrlForComparison(link.originalUrl);
    final normExt = (link.extractedMp4Url != null && link.extractedMp4Url!.isNotEmpty)
        ? _normalizeUrlForComparison(link.extractedMp4Url!)
        : '';
    for (final item in _uploadedLinks) {
      if (item.userId != userId || _isTempLink(item)) continue;
      if (item.id.isNotEmpty && link.id.isNotEmpty && item.id == link.id) return item;
      if (normOrig.isNotEmpty) {
        if (_normalizeUrlForComparison(item.originalUrl) == normOrig) return item;
        if (item.extractedMp4Url != null && _normalizeUrlForComparison(item.extractedMp4Url!) == normOrig) return item;
      }
      if (normExt.isNotEmpty) {
        if (item.extractedMp4Url != null && _normalizeUrlForComparison(item.extractedMp4Url!) == normExt) return item;
        if (_normalizeUrlForComparison(item.originalUrl) == normExt) return item;
      }
    }
    return null;
  }

  // Toggle Bookmark / Save Link Action
  Future<void> toggleBookmarkLink(String userId, LinkModel link) async {
    final alreadySaved = isLinkSaved(userId, link);

    final matchedSaved = _savedLinks.where(
      (item) =>
          item.id == link.id ||
          (item.originalUrl.isNotEmpty && item.originalUrl == link.originalUrl) ||
          (item.extractedMp4Url != null &&
              item.extractedMp4Url!.isNotEmpty &&
              link.extractedMp4Url != null &&
              link.extractedMp4Url!.isNotEmpty &&
              item.extractedMp4Url == link.extractedMp4Url),
    ).firstOrNull;

    final targetId = matchedSaved?.id ?? link.id;
    final updatedSavedList = List<String>.from(link.savedByUsers);

    if (alreadySaved) {
      updatedSavedList.remove(userId);
      _savedLinks.removeWhere((item) =>
          item.id == link.id ||
          item.id == targetId ||
          (item.originalUrl.isNotEmpty && item.originalUrl == link.originalUrl));
    } else {
      if (!updatedSavedList.contains(userId)) {
        updatedSavedList.add(userId);
      }
      if (!_savedLinks.any((item) => item.id == link.id || item.id == targetId)) {
        _savedLinks.insert(0, link.copyWith(id: targetId, savedByUsers: updatedSavedList));
      }
    }

    final updatedLink = link.copyWith(savedByUsers: updatedSavedList);

    final pIdx = _publicLinks.indexWhere((item) => item.id == link.id || item.id == targetId);
    if (pIdx != -1) _publicLinks[pIdx] = updatedLink;

    final uIdx = _uploadedLinks.indexWhere((item) => item.id == link.id || item.id == targetId);
    if (uIdx != -1) _uploadedLinks[uIdx] = updatedLink;

    _savedLinksVersion++;
    notifyListeners();

    await _persistSavedLinks(userId);
    await _dbService.toggleBookmark(targetId, userId, alreadySaved);
  }

  Future<void> _persistSavedLinks(String userId) async {
    if (userId.isEmpty) return;
    try {
      await LocalDbCacheService.instance.saveLinks('saved_$userId', _savedLinks);
    } catch (e) {
      debugPrint("Error persisting saved links: $e");
    }
  }

  Future<void> _loadSavedLinks(String userId) async {
    if (userId.isEmpty) return;
    try {
      final cached = await LocalDbCacheService.instance.loadLinks('saved_$userId');
      if (cached.isNotEmpty) {
        final existingIds = _savedLinks.map((l) => l.id).toSet();
        for (final item in cached) {
          if (!existingIds.contains(item.id)) {
            _savedLinks.add(item);
            existingIds.add(item.id);
          }
        }
        _savedLinksVersion++;
        notifyListeners();
      }
    } catch (e) {
      debugPrint("Error loading saved links: $e");
    }
  }

  // Add Link
  Future<bool> addLink(LinkModel link) async {
    _isLoading = true;
    notifyListeners();

    try {
      final existing = getExistingLink(link.originalUrl, mp4Url: link.extractedMp4Url);
      if (existing != null) {
        final updated = existing.copyWith(
          title: (link.title.isNotEmpty && link.title != 'Saved Video Link' && link.title != 'Untitled Link') ? link.title : existing.title,
          extractedMp4Url: (link.extractedMp4Url != null && link.extractedMp4Url!.isNotEmpty) ? link.extractedMp4Url : existing.extractedMp4Url,
          thumbnailUrl: link.thumbnailUrl.isNotEmpty ? link.thumbnailUrl : existing.thumbnailUrl,
          isPublic: link.isPublic,
        );
        await updateLink(updated);
        _isLoading = false;
        notifyListeners();
        return true;
      }

      _uploadedLinks.insert(0, link);
      if (link.isPublic && !_isTempLink(link)) {
        _publicLinks.insert(0, link);
      }

      await _dbService.addLink(link);

      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint("LinkProvider addLink error: $e");
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // Extract MP4 for Link
  Future<ExtractionResult> extractMp4ForLink(LinkModel link) async {
    _isLoading = true;
    notifyListeners();

    final result = await UrlExtractorService.extractMediaUrl(
      link.originalUrl,
      forceRefresh: true,
    );

    if (result.success ||
        result.extractedMp4Url != null ||
        (result.thumbnailUrl != null && result.thumbnailUrl!.isNotEmpty) ||
        (result.title != null && result.title!.isNotEmpty)) {
      
      // Preserve manual title if user customized it
      final shouldUpdateTitle = !link.hasCustomTitle &&
          (result.title != null && result.title!.trim().isNotEmpty);

      final newTitle = shouldUpdateTitle ? result.title!.trim() : link.title;

      final newCategory = (result.category != null &&
              result.category!.isNotEmpty &&
              result.category != 'Other')
          ? result.category!
          : link.category;

      final isCurrentR2 = link.thumbnailUrl.contains('r2.cloudflarestorage.com') ||
          link.thumbnailUrl.contains('pub-') ||
          link.thumbnailUrl.contains('firebasestorage');
      final isResultR2 = result.thumbnailUrl != null &&
          (result.thumbnailUrl!.contains('r2.cloudflarestorage.com') ||
              result.thumbnailUrl!.contains('pub-') ||
              result.thumbnailUrl!.contains('firebasestorage'));

      // Preserve manual thumbnail if user customized it
      final shouldUpdateThumbnail = !link.hasCustomThumbnail &&
          (result.thumbnailUrl != null && result.thumbnailUrl!.trim().isNotEmpty) &&
          (!isCurrentR2 || isResultR2);

      final newThumbnailUrl = shouldUpdateThumbnail
          ? result.thumbnailUrl!.trim()
          : link.thumbnailUrl;

      final newStream = (result.extractedMp4Url != null && result.extractedMp4Url!.isNotEmpty)
          ? result.extractedMp4Url!
          : link.extractedMp4Url;

      final updatedLink = link.copyWith(
        extractedMp4Url: newStream,
        title: newTitle,
        category: newCategory,
        thumbnailUrl: newThumbnailUrl,
        duration: (result.duration != null && result.duration!.isNotEmpty)
            ? result.duration
            : link.duration,
        videoUploadDate: (result.videoUploadDate != null && result.videoUploadDate!.isNotEmpty)
            ? result.videoUploadDate
            : link.videoUploadDate,
        hasCustomThumbnail: link.hasCustomThumbnail,
        hasCustomTitle: link.hasCustomTitle,
        extractedAt: DateTime.now(),
      );

      final uIdx = _uploadedLinks.indexWhere((item) => item.id == link.id);
      if (uIdx != -1) _uploadedLinks[uIdx] = updatedLink;

      final sIdx = _savedLinks.indexWhere((item) => item.id == link.id);
      if (sIdx != -1) _savedLinks[sIdx] = updatedLink;

      final pIdx = _publicLinks.indexWhere((item) => item.id == link.id);
      if (pIdx != -1) {
        if (updatedLink.isPublic && !_isTempLink(updatedLink)) {
          _publicLinks[pIdx] = updatedLink;
        } else {
          _publicLinks.removeAt(pIdx);
        }
      }

      final wIdx = _watchHistoryLinks.indexWhere((item) => item.id == link.id);
      if (wIdx != -1) _watchHistoryLinks[wIdx] = updatedLink;

      _isLoading = false;
      notifyListeners();

      WatchHistoryService.updateEntryLink(updatedLink);
      if (!_isTempLink(updatedLink)) {
        unawaited(updateLink(updatedLink));
      }
    } else {
      _isLoading = false;
      notifyListeners();
    }

    return result;
  }

  // Update Link (Instant Optimistic Update across all feeds & watch history)
  Future<bool> updateLink(LinkModel updatedLink) async {
    final bool isTemp = _isTempLink(updatedLink);

    final uIdx = _uploadedLinks.indexWhere((item) => item.id == updatedLink.id);
    if (uIdx != -1) _uploadedLinks[uIdx] = updatedLink;

    final sIdx = _savedLinks.indexWhere((item) => item.id == updatedLink.id);
    if (sIdx != -1) _savedLinks[sIdx] = updatedLink;

    final pIdx = _publicLinks.indexWhere((item) => item.id == updatedLink.id);
    if (pIdx != -1) {
      if (updatedLink.isPublic && !isTemp) {
        _publicLinks[pIdx] = updatedLink;
      } else {
        _publicLinks.removeAt(pIdx);
      }
    } else if (updatedLink.isPublic && !isTemp && uIdx != -1) {
      // Only insert into public links if it's a user uploaded link marked public
      _publicLinks.insert(0, updatedLink);
    }

    final wIdx = _watchHistoryLinks.indexWhere((item) => item.id == updatedLink.id);
    if (wIdx != -1) _watchHistoryLinks[wIdx] = updatedLink;

    // Refresh UI instantly across all screens
    notifyListeners();

    // Persist metadata update to local watch history & Firestore
    WatchHistoryService.updateEntryLink(updatedLink);
    if (_currentUserId.isNotEmpty && !isTemp) {
      _dbService.saveWatchHistoryToFirestore(_currentUserId, updatedLink);
    }

    // Only persist update to database if it actually exists in uploaded, saved, or public links!
    if (!isTemp && (uIdx != -1 || sIdx != -1 || pIdx != -1)) {
      try {
        await _dbService.updateLink(updatedLink);
        return true;
      } catch (e) {
        return false;
      }
    }
    return true;
  }

  /// Live update real video duration from player across all cached link lists, watch history, and Firestore
  Future<void> updateVideoDuration(String linkId, String duration) async {
    if (linkId.isEmpty || duration.isEmpty) return;

    bool updated = false;

    LinkModel updateDuration(LinkModel item) {
      if (item.id == linkId && item.duration != duration) {
        updated = true;
        return item.copyWith(duration: duration);
      }
      return item;
    }

    _uploadedLinks = _uploadedLinks.map(updateDuration).toList();
    _savedLinks = _savedLinks.map(updateDuration).toList();
    _publicLinks = _publicLinks.map(updateDuration).toList();
    _watchHistoryLinks = _watchHistoryLinks.map(updateDuration).toList();

    if (updated) {
      notifyListeners();
    }

    try {
      await _dbService.updateVideoDuration(linkId, duration);
    } catch (e) {
      debugPrint('updateVideoDuration provider error: $e');
    }
  }

  /// Live update user name and avatar across all cached link lists
  void updateUserProfileData({
    required String userId,
    String? newName,
    String? newAvatar,
  }) {
    if (userId.isEmpty) return;

    bool updated = false;

    LinkModel updateLinkData(LinkModel item) {
      if (item.userId == userId) {
        updated = true;
        return item.copyWith(
          userName: (newName != null && newName.isNotEmpty) ? newName : item.userName,
          userAvatar: (newAvatar != null && newAvatar.isNotEmpty) ? newAvatar : item.userAvatar,
        );
      }
      return item;
    }

    _uploadedLinks = _uploadedLinks.map(updateLinkData).toList();
    _savedLinks = _savedLinks.map(updateLinkData).toList();
    _publicLinks = _publicLinks.map(updateLinkData).toList();

    if (updated) {
      notifyListeners();
    }
  }

  // Delete Link
  Future<void> deleteLink(String linkId) async {
    _deletedLinkIds.add(linkId);
    _uploadedLinks.removeWhere((item) => item.id == linkId);
    _savedLinks.removeWhere((item) => item.id == linkId);
    _publicLinks.removeWhere((item) => item.id == linkId);
    _watchHistoryLinks.removeWhere((item) => item.id == linkId);
    _savedLinksVersion++;
    notifyListeners();

    await _persistDeletedId(linkId);
    await WatchHistoryService.deleteEntry(linkId);
    await _dbService.deleteLink(linkId);
    if (_currentUserId.isNotEmpty) {
      await _dbService.deleteWatchHistoryItemFromFirestore(_currentUserId, linkId);
    }
  }

  /// Batch-deletes multiple links atomically in memory & disk caches, then deletes remotely in chunks
  Future<void> deleteLinksBatch(
    List<String> linkIds, {
    int chunkSize = 10,
    void Function(int completedCount)? onChunkCompleted,
  }) async {
    if (linkIds.isEmpty) return;
    final idSet = linkIds.toSet();

    _deletedLinkIds.addAll(idSet);
    _uploadedLinks.removeWhere((item) => idSet.contains(item.id));
    _savedLinks.removeWhere((item) => idSet.contains(item.id));
    _publicLinks.removeWhere((item) => idSet.contains(item.id));
    _watchHistoryLinks.removeWhere((item) => idSet.contains(item.id));
    _savedLinksVersion++;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      final list = _deletedLinkIds.toList().reversed.take(1000).toList();
      await prefs.setStringList(_deletedIdsKey, list);
    } catch (_) {}

    await _dbService.deleteLinksBatchCacheOnly(idSet);

    int completed = 0;
    for (int i = 0; i < linkIds.length; i += chunkSize) {
      final end = (i + chunkSize > linkIds.length) ? linkIds.length : i + chunkSize;
      final chunk = linkIds.sublist(i, end);

      await Future.wait(
        chunk.map((linkId) async {
          await WatchHistoryService.deleteEntry(linkId);
          await _dbService.deleteLinkRemote(linkId);
          if (_currentUserId.isNotEmpty) {
            await _dbService.deleteWatchHistoryItemFromFirestore(_currentUserId, linkId);
          }
        }),
      );

      completed += chunk.length;
      onChunkCompleted?.call(completed);
    }
  }

  // Delete single watch history entry without deleting the main link
  Future<void> deleteWatchHistoryEntry(String linkId, {String? originalUrl}) async {
    _watchHistoryLinks.removeWhere((item) =>
        (linkId.isNotEmpty && item.id == linkId) ||
        (originalUrl != null && originalUrl.isNotEmpty && item.originalUrl == originalUrl));
    notifyListeners();

    await WatchHistoryService.deleteEntry(linkId, originalUrl: originalUrl);
    if (_currentUserId.isNotEmpty && linkId.isNotEmpty) {
      await _dbService.deleteWatchHistoryItemFromFirestore(_currentUserId, linkId);
    }
  }

  // Record Video Play (Saves to Firestore & SharedPreferences - Most Recently Viewed 1st)
  void recordVideoPlay(String linkId, {LinkModel? link}) {
    LinkModel? targetLink = link;
    if (targetLink == null) {
      final all = [..._publicLinks, ..._savedLinks, ..._uploadedLinks, ..._watchHistoryLinks];
      final idx = all.indexWhere((l) =>
          (linkId.isNotEmpty && l.id == linkId) ||
          (l.originalUrl.isNotEmpty && l.originalUrl == linkId));
      if (idx != -1) targetLink = all[idx];
    }

    if (targetLink == null && linkId.isNotEmpty) {
      final cached = WatchHistoryService.getCachedEntry(linkId);
      if (cached != null) {
        targetLink = cached.toLinkModel();
      }
    }

    if (targetLink != null) {
      _watchHistoryLinks.removeWhere((l) =>
          (targetLink!.id.isNotEmpty && l.id == targetLink.id) ||
          (targetLink.originalUrl.isNotEmpty && l.originalUrl == targetLink.originalUrl));
      _watchHistoryLinks.insert(0, targetLink);
      notifyListeners();

      // 1. Record timestamped entry locally (SharedPreferences)
      WatchHistoryService.record(targetLink.id, link: targetLink);

      // 2. Save directly to DB if non-temporary and user logged in
      if (_currentUserId.isNotEmpty &&
          !targetLink.id.startsWith('url_play_') &&
          !targetLink.id.startsWith('temp_') &&
          !targetLink.id.startsWith('auto_play_')) {
        _dbService.saveWatchHistoryToFirestore(_currentUserId, targetLink);
      }
    }
  }

  /// Delete a single watch history item from Firestore & local
  Future<void> deleteWatchHistoryItem(String linkId, {String? originalUrl}) async {
    await deleteWatchHistoryEntry(linkId, originalUrl: originalUrl);
  }

  /// Clear all watch history from local for current user
  Future<void> clearHistory() async {
    _watchHistoryLinks.clear();
    notifyListeners();
    await WatchHistoryService.clear();
    if (_currentUserId.isNotEmpty) {
      await _dbService.clearWatchHistoryInFirestore(_currentUserId);
    }
  }

  /// Backward-compatible alias
  Future<void> clearFirebaseHistory() => clearHistory();
}

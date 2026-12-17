import 'dart:async';
import 'package:flutter/material.dart';
import '../models/album_model.dart';
import '../models/link_model.dart';
import '../services/cloudflare_db_service.dart';
import '../utils/content_filter_util.dart';

class AlbumProvider extends ChangeNotifier {
  final CloudflareDbService _dbService = CloudflareDbService.instance;

  StreamSubscription? _userAlbumsSub;
  StreamSubscription? _publicAlbumsSub;
  StreamSubscription? _purchasedAlbumsSub;

  List<AlbumModel> _userAlbums = [];
  List<AlbumModel> _publicAlbums = [];
  List<AlbumModel> _purchasedAlbums = [];
  bool _isLoading = false;
  String _currentUserId = '';

  // Smart In-Memory Cache for Instant Album Opening (albumId -> List<LinkModel>)
  final Map<String, List<LinkModel>> _albumLinksCache = {};
  final Map<String, AlbumCountResult> _albumCountsCache = {};
  int _lastLinksLength = -1;
  int _lastLinksHeadHash = 0;

  void invalidateAlbumCountsCache() {
    _albumCountsCache.clear();
  }

  /// Cached recursive count calculation for AlbumCard.build()
  AlbumCountResult getAlbumCounts(AlbumModel album, List<LinkModel> allLinks) {
    final int len = allLinks.length;
    final int headHash = len > 0
        ? Object.hash(allLinks.first.id, allLinks.last.id, len)
        : 0;
    if (_lastLinksLength != len || _lastLinksHeadHash != headHash) {
      _albumCountsCache.clear();
      _lastLinksLength = len;
      _lastLinksHeadHash = headHash;
    }
    return _albumCountsCache.putIfAbsent(
      album.id,
      () => AlbumModel.calculateCounts(album, getSubAlbums, allLinks),
    );
  }

  List<LinkModel>? getCachedLinks(String albumId) => _albumLinksCache[albumId];

  void cacheAlbumLinks(String albumId, List<LinkModel> links) {
    _albumLinksCache[albumId] = links;
    _albumCountsCache.remove(albumId);
  }

  /// Live update link inside in-memory album cache
  void updateCachedLinkInAlbums(LinkModel updatedLink) {
    bool updated = false;
    for (final albumId in _albumLinksCache.keys) {
      final list = _albumLinksCache[albumId];
      if (list != null) {
        final idx = list.indexWhere((l) => l.id == updatedLink.id);
        if (idx != -1) {
          list[idx] = updatedLink;
          updated = true;
        }
      }
    }
    if (updated) {
      _albumCountsCache.clear();
      notifyListeners();
    }
  }
  void removeCachedLinkFromAlbums(String linkId) {
    bool updated = false;
    for (final albumId in _albumLinksCache.keys) {
      final list = _albumLinksCache[albumId];
      if (list != null) {
        final initialLength = list.length;
        list.removeWhere((l) => l.id == linkId);
        if (list.length != initialLength) {
          updated = true;
        }
      }
    }
    for (int i = 0; i < _userAlbums.length; i++) {
      if (_userAlbums[i].linkIds.contains(linkId)) {
        _userAlbums[i] = _userAlbums[i].copyWith(
          linkIds: _userAlbums[i].linkIds.where((id) => id != linkId).toList(),
        );
        updated = true;
      }
    }
    for (int i = 0; i < _publicAlbums.length; i++) {
      if (_publicAlbums[i].linkIds.contains(linkId)) {
        _publicAlbums[i] = _publicAlbums[i].copyWith(
          linkIds: _publicAlbums[i].linkIds.where((id) => id != linkId).toList(),
        );
        updated = true;
      }
    }
    if (updated) {
      _albumCountsCache.clear();
      notifyListeners();
    }
  }

  /// Background pre-fetch links for an album so opening is 100% instant (0ms)
  Future<void> prefetchAlbumLinks(AlbumModel album) async {
    if (_albumLinksCache.containsKey(album.id) && _albumLinksCache[album.id]!.isNotEmpty) {
      return; // Already pre-cached in memory!
    }
    try {
      final links = await _dbService.getLinksForAlbum(album);
      if (links.isNotEmpty) {
        _albumLinksCache[album.id] = links;
        notifyListeners();
      }
    } catch (_) {}
  }

  List<AlbumModel> get userAlbums => _userAlbums;
  List<AlbumModel> get publicAlbums => _publicAlbums;
  List<AlbumModel> get purchasedAlbums => _purchasedAlbums;
  bool get isLoading => _isLoading;
  String get currentUserId => _currentUserId;

  /// Returns all albums accessible to the user (Created + Public + Purchased, deduped & sorted)
  List<AlbumModel> get accessibleAlbums {
    final Set<String> seen = {};
    final List<AlbumModel> list = [];
    for (final a in [..._userAlbums, ..._publicAlbums, ..._purchasedAlbums]) {
      if (!seen.contains(a.id)) {
        seen.add(a.id);
        list.add(a);
      }
    }
    list.sort((a, b) {
      final orderCompare = a.sortOrder.compareTo(b.sortOrder);
      if (orderCompare != 0) return orderCompare;
      return b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  /// Returns top-level (root) albums accessible to the user (excluding sub-albums)
  List<AlbumModel> get rootAlbums {
    return accessibleAlbums
        .where((a) => a.parentAlbumId == null || a.parentAlbumId!.trim().isEmpty)
        .toList();
  }

  /// Returns user's created top-level (root) albums (excluding sub-albums)
  List<AlbumModel> get rootUserAlbums {
    return _userAlbums
        .where((a) => a.parentAlbumId == null || a.parentAlbumId!.trim().isEmpty)
        .toList();
  }

  /// Checks if an album (or any parent album in its chain) is unlocked for a user
  bool isAlbumUnlocked(AlbumModel album, String currentUserId) {
    return album.isUnlockedForUser(currentUserId, allAlbums: [..._userAlbums, ..._publicAlbums, ..._purchasedAlbums]);
  }

  /// Checks if an album is public
  bool isAlbumPublic(AlbumModel album) {
    return album.isPublic || album.isPaid;
  }

  /// Returns public albums to display in public feeds (root public albums + explicitly public/sale sub-albums + sub-albums of public parent albums)
  List<AlbumModel> get rootPublicAlbums {
    final Set<String> seen = {};
    final List<AlbumModel> list = [];
    for (final a in _publicAlbums) {
      if (a.isPublic || a.isPaid || isAlbumPublic(a)) {
        if (!seen.contains(a.id)) {
          seen.add(a.id);
          list.add(a);
        }
      }
    }
    return list;
  }

  /// Returns public albums filtered by 18+ content settings
  List<AlbumModel> getFilteredRootPublicAlbums(List<LinkModel> allLinks, {String currentUserId = ''}) {
    final Set<String> seen = {};
    final List<AlbumModel> list = [];
    for (final a in _publicAlbums) {
      if (a.isPublic || a.isPaid || isAlbumPublic(a)) {
        if (!seen.contains(a.id)) {
          if (ContentFilterUtil.isAlbumVisible(a, allLinks, isPublicContext: true, currentUserId: currentUserId, allAlbums: _publicAlbums)) {
            seen.add(a.id);
            list.add(a);
          }
        }
      }
    }
    return list;
  }

  /// Trigger UI update across public album listeners
  void notifyFeedUpdate() {
    _albumCountsCache.clear();
    notifyListeners();
  }

  AlbumProvider() {
    _loadInitialCache();
  }

  void _loadInitialCache() {
    final cached = _dbService.getMemoryAlbums('public');
    if (cached != null && cached.isNotEmpty) {
      _publicAlbums = _deduplicateById(cached);
    }
  }

  @override
  void dispose() {
    _userAlbumsSub?.cancel();
    _publicAlbumsSub?.cancel();
    _purchasedAlbumsSub?.cancel();
    super.dispose();
  }

  // Listen to Firestore streams for User, Public, and Purchased Albums
  void listenToAlbumStreams(String currentUserId) {
    if (_currentUserId == currentUserId && _publicAlbumsSub != null) {
      return;
    }
    _currentUserId = currentUserId;

    // Load initial user albums cache immediately if available
    if (currentUserId.isNotEmpty) {
      final cachedUser = _dbService.getMemoryAlbums(currentUserId);
      if (cachedUser != null && cachedUser.isNotEmpty) {
        _userAlbums = _deduplicateById(cachedUser);
      }
    }

    if (currentUserId.isEmpty) return;

    _userAlbumsSub?.cancel();
    _publicAlbumsSub?.cancel();
    _purchasedAlbumsSub?.cancel();

    _userAlbumsSub = _dbService.getUserAlbumsStream(currentUserId).listen((albums) {
      _userAlbums = _deduplicateById(albums);
      _albumCountsCache.clear();
      notifyListeners();
    }, onError: (err) {
      debugPrint("AlbumProvider user albums stream note: $err");
    });

    _publicAlbumsSub = _dbService.getPublicAlbumsStream().listen((albums) {
      _publicAlbums = _deduplicateById(albums);
      _albumCountsCache.clear();
      notifyListeners();
    }, onError: (err) {
      debugPrint("AlbumProvider public albums stream note: $err");
    });

    _purchasedAlbumsSub = _dbService.getPurchasedAlbumsStream(currentUserId).listen((albums) {
      _purchasedAlbums = _deduplicateById(albums);
      _albumCountsCache.clear();
      notifyListeners();
    }, onError: (err) {
      debugPrint("AlbumProvider purchased albums stream note: $err");
    });
  }

  List<AlbumModel> _deduplicateById(List<AlbumModel> raw) {
    final Set<String> seen = {};
    final List<AlbumModel> list = [];
    for (final a in raw) {
      if (!seen.contains(a.id)) {
        seen.add(a.id);
        list.add(a);
      }
    }
    return list;
  }

  Future<AlbumModel> createAlbum({
    required String userId,
    required String userName,
    required String userAvatar,
    required String title,
    required String description,
    required bool isPublic,
    String coverUrl = '',
    bool isPaid = false,
    double price = 0.0,
    String saleType = 'lifetime',
    String subscriptionDuration = '1_month',
    Map<String, double> tierPrices = const {},
    String demoLinkId = '',
    String demoLinkTitle = '',
    String demoLinkUrl = '',
    String? parentAlbumId,
    String? parentAlbumTitle,
    bool thumbnailIsPortrait = false,
  }) async {
    _isLoading = true;
    notifyListeners();

    final effectiveIsPublic = isPublic;

    final newAlbum = AlbumModel(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      userId: userId,
      userName: userName,
      userAvatar: userAvatar,
      title: title,
      description: description,
      isPublic: effectiveIsPublic,
      createdAt: DateTime.now(),
      coverUrl: coverUrl,
      linkIds: [],
      isPaid: isPaid,
      price: price,
      saleType: saleType,
      subscriptionDuration: subscriptionDuration,
      tierPrices: tierPrices,
      purchasedUserIds: [],
      demoLinkId: demoLinkId,
      demoLinkTitle: demoLinkTitle,
      demoLinkUrl: demoLinkUrl,
      parentAlbumId: parentAlbumId,
      parentAlbumTitle: parentAlbumTitle,
      thumbnailIsPortrait: thumbnailIsPortrait,
    );

    _userAlbums.insert(0, newAlbum);
    if (effectiveIsPublic) {
      _publicAlbums.insert(0, newAlbum);
    }

    await _dbService.addAlbum(newAlbum);

    // If this is a sub-album, link it to the parent album & propagate sub-album count
    if (parentAlbumId != null && parentAlbumId.isNotEmpty) {
      await addSubAlbumToParent(parentAlbumId, newAlbum.id);
    }

    _isLoading = false;
    notifyListeners();
    return newAlbum;
  }

  /// Adds a sub-album ID to a parent album & propagates subAlbumCount increment up the hierarchy
  Future<void> addSubAlbumToParent(String parentAlbumId, String childAlbumId) async {
    final parent = getAlbumById(parentAlbumId);
    if (parent != null && !parent.subAlbumIds.contains(childAlbumId)) {
      final updatedSubAlbumIds = List<String>.from(parent.subAlbumIds)..add(childAlbumId);
      final updatedParent = parent.copyWith(subAlbumIds: updatedSubAlbumIds);
      _updateLocalAlbumLists(updatedParent);
      await _dbService.updateAlbum(updatedParent);

      // Propagate subAlbumCount +1 to parent and all ancestors
      await propagateCountDeltas(parentAlbumId, deltaSubAlbums: 1, includeStartSubAlbumDelta: true);
    }
  }

  /// Returns all child sub-albums for a given parent album ID
  List<AlbumModel> getSubAlbums(String parentAlbumId) {
    if (parentAlbumId.isEmpty) return [];
    final parent = getAlbumById(parentAlbumId);
    final Set<String> seen = {};
    final List<AlbumModel> list = [];
    for (final a in [..._userAlbums, ..._publicAlbums, ..._purchasedAlbums]) {
      if (!seen.contains(a.id)) {
        if (a.parentAlbumId == parentAlbumId || (parent != null && parent.subAlbumIds.contains(a.id))) {
          seen.add(a.id);
          list.add(a);
        }
      }
    }
    return list;
  }

  // Update Local Album Lists helper to keep local data in sync without triggering a global loading spinner
  void _updateLocalAlbumLists(AlbumModel updatedAlbum) {
    final uIdx = _userAlbums.indexWhere((a) => a.id == updatedAlbum.id);
    if (uIdx != -1) _userAlbums[uIdx] = updatedAlbum;

    final pIdx = _publicAlbums.indexWhere((a) => a.id == updatedAlbum.id);
    final isEffPublic = updatedAlbum.isPublic || updatedAlbum.isPaid;
    if (pIdx != -1) {
      if (isEffPublic) {
        _publicAlbums[pIdx] = updatedAlbum;
      } else {
        _publicAlbums.removeAt(pIdx);
      }
    } else if (isEffPublic) {
      _publicAlbums.insert(0, updatedAlbum);
    }

    final purIdx = _purchasedAlbums.indexWhere((a) => a.id == updatedAlbum.id);
    if (purIdx != -1) {
      _purchasedAlbums[purIdx] = updatedAlbum;
    } else if (updatedAlbum.isPurchasedBy(_currentUserId)) {
      _purchasedAlbums.insert(0, updatedAlbum);
    }
    _albumCountsCache.clear();
  }

  // Update Album
  Future<void> updateAlbum(AlbumModel updatedAlbum) async {
    _isLoading = true;
    notifyListeners();

    _updateLocalAlbumLists(updatedAlbum);

    await _dbService.updateAlbum(updatedAlbum);

    _isLoading = false;
    notifyListeners();
  }

  // Update Album Display Sequence (Set 1st, 2nd, 3rd position by Admin)
  Future<void> updateAlbumsSequence(List<Map<String, dynamic>> orderMapList) async {
    await _dbService.updateAlbumsSequence(orderMapList);
    notifyListeners();
  }

  void removeAlbumFromLocalState(String albumId) {
    _userAlbums.removeWhere((a) => a.id == albumId);
    _publicAlbums.removeWhere((a) => a.id == albumId);
    _purchasedAlbums.removeWhere((a) => a.id == albumId);
    _albumLinksCache.remove(albumId);
    _albumCountsCache.clear();
    notifyListeners();
  }

  // Delete Album
  Future<void> deleteAlbum(String albumId) async {
    final target = getAlbumById(albumId);
    if (target != null && target.parentAlbumId != null && target.parentAlbumId!.isNotEmpty) {
      await propagateCountDeltas(
        target.parentAlbumId,
        deltaVideos: -(target.videoCount),
        deltaPhotos: -(target.photoCount),
        deltaSubAlbums: -1,
        includeStartSubAlbumDelta: true,
      );
    }

    removeAlbumFromLocalState(albumId);
    await _dbService.deleteAlbum(albumId, userId: target?.userId);
  }

  // Add Link ID to Album & propagate video/photo delta
  Future<void> addLinkToAlbum(String albumId, String linkId, {bool isImage = false}) async {
    final albumIdx = _userAlbums.indexWhere((a) => a.id == albumId);
    if (albumIdx != -1) {
      final album = _userAlbums[albumIdx];
      if (!album.linkIds.contains(linkId)) {
        final updatedList = List<String>.from(album.linkIds)..add(linkId);
        final updatedAlbum = album.copyWith(linkIds: updatedList);
        _userAlbums[albumIdx] = updatedAlbum;

        final pIdx = _publicAlbums.indexWhere((a) => a.id == albumId);
        if (pIdx != -1) _publicAlbums[pIdx] = updatedAlbum;

        notifyListeners();
        await _dbService.updateAlbum(updatedAlbum);
        await _dbService.updateLinkAlbumId(linkId, albumId, album.title);

        // Propagate video/photo count delta up the parent hierarchy!
        await propagateCountDeltas(albumId, deltaVideos: isImage ? 0 : 1, deltaPhotos: isImage ? 1 : 0);
      }
    } else {
      final targetAlbum = getAlbumById(albumId);
      if (targetAlbum != null && !targetAlbum.linkIds.contains(linkId)) {
        final updatedList = List<String>.from(targetAlbum.linkIds)..add(linkId);
        final updatedAlbum = targetAlbum.copyWith(linkIds: updatedList);
        _updateLocalAlbumLists(updatedAlbum);
        await _dbService.updateAlbum(updatedAlbum);
        await _dbService.updateLinkAlbumId(linkId, albumId, targetAlbum.title);

        await propagateCountDeltas(albumId, deltaVideos: isImage ? 0 : 1, deltaPhotos: isImage ? 1 : 0);
      }
    }
  }

  // Remove Link ID from Album & propagate video/photo delta
  Future<void> removeLinkFromAlbum(String albumId, String linkId, {bool isImage = false}) async {
    final albumIdx = _userAlbums.indexWhere((a) => a.id == albumId);
    if (albumIdx != -1) {
      final album = _userAlbums[albumIdx];
      if (album.linkIds.contains(linkId)) {
        final updatedList = List<String>.from(album.linkIds)..remove(linkId);
        final updatedAlbum = album.copyWith(linkIds: updatedList);
        _userAlbums[albumIdx] = updatedAlbum;

        final pIdx = _publicAlbums.indexWhere((a) => a.id == albumId);
        if (pIdx != -1) _publicAlbums[pIdx] = updatedAlbum;

        notifyListeners();
        await _dbService.updateAlbum(updatedAlbum);

        await propagateCountDeltas(albumId, deltaVideos: isImage ? 0 : -1, deltaPhotos: isImage ? -1 : 0);
      }
    }
  }

  /// Propagates count changes (deltaVideos, deltaPhotos, deltaSubAlbums)
  /// locally in memory AND in Firestore atomically up the parent hierarchy.
  Future<void> propagateCountDeltas(
    String? startAlbumId, {
    int deltaVideos = 0,
    int deltaPhotos = 0,
    int deltaSubAlbums = 0,
    bool includeStartSubAlbumDelta = true,
  }) async {
    if (startAlbumId == null || startAlbumId.trim().isEmpty) return;
    if (deltaVideos == 0 && deltaPhotos == 0 && deltaSubAlbums == 0) return;

    final Set<String> visited = {};
    String? currId = startAlbumId;

    while (currId != null && currId.trim().isNotEmpty && !visited.contains(currId)) {
      visited.add(currId);
      final currentAlbum = getAlbumById(currId);
      if (currentAlbum == null) break;

      int subDelta = 0;
      if (currId == startAlbumId && includeStartSubAlbumDelta) {
        subDelta = deltaSubAlbums;
      } else if (currId != startAlbumId) {
        subDelta = deltaSubAlbums;
      }

      final updatedAlbum = currentAlbum.copyWith(
        videoCount: (currentAlbum.videoCount + deltaVideos).clamp(0, 9999999),
        photoCount: (currentAlbum.photoCount + deltaPhotos).clamp(0, 9999999),
        subAlbumCount: (currentAlbum.subAlbumCount + subDelta).clamp(0, 9999999),
      );

      _updateLocalAlbumLists(updatedAlbum);
      currId = currentAlbum.parentAlbumId;
    }
    notifyListeners();

    await _dbService.propagateAlbumCountDeltas(
      startAlbumId,
      deltaVideos: deltaVideos,
      deltaPhotos: deltaPhotos,
      deltaSubAlbums: deltaSubAlbums,
      includeStartSubAlbumDelta: includeStartSubAlbumDelta,
    );
  }

  // Toggle Demo status of a link in an album
  Future<void> toggleDemoLink(String albumId, String linkId) async {
    final album = getAlbumById(albumId);
    if (album == null) return;

    final updatedDemos = List<String>.from(album.demoLinkIds);
    if (updatedDemos.contains(linkId)) {
      updatedDemos.remove(linkId);
    } else {
      updatedDemos.add(linkId);
    }

    final updatedAlbum = album.copyWith(demoLinkIds: updatedDemos);
    _updateLocalAlbumLists(updatedAlbum);
    notifyListeners();
    await _dbService.updateAlbum(updatedAlbum);
  }

  /// Reorder sub-albums and links sequence for an album and persist to Firestore
  Future<void> reorderAlbumSequence(
    String albumId, {
    required List<String> subAlbumIds,
    required List<String> linkIds,
  }) async {
    final album = getAlbumById(albumId);
    if (album == null) return;

    final updatedAlbum = album.copyWith(
      subAlbumIds: subAlbumIds,
      linkIds: linkIds,
    );

    _updateLocalAlbumLists(updatedAlbum);
    _albumLinksCache.remove(albumId); // Invalidate link cache so order re-loads fresh
    notifyListeners();

    await _dbService.updateAlbum(updatedAlbum);

    // Also update sortOrder for sub-albums in Firestore
    for (int i = 0; i < subAlbumIds.length; i++) {
      final subAlbum = getAlbumById(subAlbumIds[i]);
      if (subAlbum != null) {
        final updatedSub = subAlbum.copyWith(sortOrder: i);
        _updateLocalAlbumLists(updatedSub);
        await _dbService.updateAlbum(updatedSub);
      }
    }
    notifyListeners();
  }

  // Toggle Bookmark status of an album
  Future<void> toggleBookmarkAlbum(String currentUserId, AlbumModel album) async {
    if (currentUserId.isEmpty) return;
    final updatedSaved = List<String>.from(album.savedByUsers);
    if (updatedSaved.contains(currentUserId)) {
      updatedSaved.remove(currentUserId);
    } else {
      updatedSaved.add(currentUserId);
    }
    final updatedAlbum = album.copyWith(savedByUsers: updatedSaved);
    _updateLocalAlbumLists(updatedAlbum);
    notifyListeners();
    await _dbService.updateAlbum(updatedAlbum);
  }

  // Get all bookmarked albums for current user
  List<AlbumModel> getBookmarkedAlbums(String currentUserId) {
    if (currentUserId.isEmpty) return [];
    final Set<String> seen = {};
    final List<AlbumModel> results = [];
    for (final a in [..._userAlbums, ..._publicAlbums, ..._purchasedAlbums]) {
      if (!seen.contains(a.id) && a.isSavedBy(currentUserId)) {
        seen.add(a.id);
        results.add(a);
      }
    }
    return results;
  }

  AlbumModel? getAlbumById(String albumId) {
    final Set<String> seen = {};
    for (final a in [..._userAlbums, ..._publicAlbums, ..._purchasedAlbums]) {
      if (!seen.contains(a.id) && a.id == albumId) return a;
    }
    return null;
  }

  /// Live update user name and avatar across all cached album lists
  void updateUserProfileData({
    required String userId,
    String? newName,
    String? newAvatar,
  }) {
    if (userId.isEmpty) return;

    bool updated = false;

    AlbumModel updateAlbumData(AlbumModel item) {
      if (item.userId == userId) {
        updated = true;
        return item.copyWith(
          userName: (newName != null && newName.isNotEmpty) ? newName : item.userName,
          userAvatar: (newAvatar != null && newAvatar.isNotEmpty) ? newAvatar : item.userAvatar,
        );
      }
      return item;
    }

    _userAlbums = _userAlbums.map(updateAlbumData).toList();
    _publicAlbums = _publicAlbums.map(updateAlbumData).toList();
    _purchasedAlbums = _purchasedAlbums.map(updateAlbumData).toList();

    if (updated) {
      notifyListeners();
    }
  }
}

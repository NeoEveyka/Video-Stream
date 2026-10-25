import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/link_model.dart';

/// A single watch history entry — linkId + metadata + timestamp + position
class WatchEntry {
  final String linkId;
  final DateTime watchedAt;
  final String title;
  final String thumbnailUrl;
  final String originalUrl;
  final String extractedMp4Url;
  final String category;
  final bool isPortrait;
  final int positionMs;
  final int totalDurationMs;
  final bool isTemp;
  final bool isPublic;

  WatchEntry({
    required this.linkId,
    required this.watchedAt,
    this.title = '',
    this.thumbnailUrl = '',
    this.originalUrl = '',
    this.extractedMp4Url = '',
    this.category = 'General',
    this.isPortrait = false,
    this.positionMs = 0,
    this.totalDurationMs = 0,
    this.isTemp = false,
    this.isPublic = false,
  });

  double get watchProgressPercentage {
    if (totalDurationMs <= 0 || positionMs <= 0) return 0.0;
    return ((positionMs / totalDurationMs) * 100.0).clamp(0.0, 100.0);
  }

  Map<String, dynamic> toJson() => {
        'linkId': linkId,
        'watchedAt': watchedAt.toIso8601String(),
        'title': title,
        'thumbnailUrl': thumbnailUrl,
        'originalUrl': originalUrl,
        'extractedMp4Url': extractedMp4Url,
        'category': category,
        'isPortrait': isPortrait,
        'positionMs': positionMs,
        'totalDurationMs': totalDurationMs,
        'isTemp': isTemp,
        'isPublic': isPublic,
      };

  factory WatchEntry.fromJson(Map<String, dynamic> json) => WatchEntry(
        linkId: json['linkId'] as String? ?? '',
        watchedAt: json['watchedAt'] != null
            ? DateTime.tryParse(json['watchedAt'] as String) ?? DateTime.now()
            : DateTime.now(),
        title: json['title'] as String? ?? '',
        thumbnailUrl: json['thumbnailUrl'] as String? ?? '',
        originalUrl: json['originalUrl'] as String? ?? '',
        extractedMp4Url: json['extractedMp4Url'] as String? ?? '',
        category: json['category'] as String? ?? 'General',
        isPortrait: json['isPortrait'] as bool? ?? false,
        positionMs: json['positionMs'] as int? ?? 0,
        totalDurationMs: json['totalDurationMs'] as int? ?? 0,
        isTemp: json['isTemp'] as bool? ?? false,
        isPublic: json['isPublic'] == true || json['is_public'] == 1,
      );

  LinkModel toLinkModel() {
    return LinkModel(
      id: linkId.isNotEmpty ? linkId : 'hist_${watchedAt.millisecondsSinceEpoch}',
      userId: '',
      title: title.isNotEmpty ? title : (originalUrl.isNotEmpty ? originalUrl : 'Watched Video'),
      originalUrl: originalUrl,
      extractedMp4Url: extractedMp4Url,
      thumbnailUrl: thumbnailUrl,
      category: category.isNotEmpty ? category : 'General',
      isPortrait: isPortrait,
      isPublic: isPublic,
      createdAt: watchedAt,
    );
  }
}

/// Stores and retrieves watch history locally via SharedPreferences with high-performance RAM cache
class WatchHistoryService {
  static const _key = 'watch_history_v1';
  static const _maxEntries = 200; // keep last 200 entries total

  // Synchronous in-memory RAM cache
  static final Map<String, WatchEntry> _memoryCache = {};
  static List<WatchEntry>? _cachedEntriesList;
  static Timer? _debounceTimer;
  static bool _isLoaded = false;

  /// Global listenable notifier fired whenever watch history is recorded, deleted, or cleared
  static final ValueNotifier<int> onHistoryChanged = ValueNotifier<int>(0);

  /// Notify all active screens (e.g. HomeFeedScreen) that watch history changed
  static void notifyHistoryChanged() {
    onHistoryChanged.value++;
  }

  static void _updateCache(WatchEntry entry) {
    if (entry.linkId.isNotEmpty) {
      _memoryCache[entry.linkId] = entry;
    }
    if (entry.originalUrl.isNotEmpty) {
      _memoryCache[entry.originalUrl] = entry;
    }
  }

  /// Initialize and preload cache from SharedPreferences
  static Future<void> init() async {
    if (_isLoaded) return;
    await loadAll();
    _isLoaded = true;
  }

  /// Synchronously get cached entry from memory
  static WatchEntry? getCachedEntry(String linkId, {String? originalUrl}) {
    if (linkId.isNotEmpty && _memoryCache.containsKey(linkId)) {
      return _memoryCache[linkId];
    }
    if (originalUrl != null && originalUrl.isNotEmpty && _memoryCache.containsKey(originalUrl)) {
      return _memoryCache[originalUrl];
    }
    return null;
  }

  /// Immediately flush any pending debounced entries to SharedPreferences disk storage
  static Future<void> flushPending() async {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    if (_cachedEntriesList == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final trimmed = _cachedEntriesList!.take(_maxEntries).toList();
      await prefs.setString(_key, jsonEncode(trimmed.map((e) => e.toJson()).toList()));
      notifyHistoryChanged();
    } catch (_) {}
  }

  /// Save exact video watch position and total duration in milliseconds (lightning-fast RAM first)
  static Future<void> savePosition(
    String linkId,
    int positionMs, {
    int totalDurationMs = 0,
    LinkModel? link,
    bool isTemp = false,
  }) async {
    final effectiveId = linkId.isNotEmpty ? linkId : (link?.id ?? '');
    final effectiveUrl = link?.originalUrl ?? '';
    if (effectiveId.isEmpty && effectiveUrl.isEmpty) return;

    final cached = getCachedEntry(effectiveId, originalUrl: effectiveUrl);
    final finalTitle = (link?.title.isNotEmpty == true) ? link!.title : (cached?.title ?? '');
    final finalThumb = (link?.thumbnailUrl.isNotEmpty == true) ? link!.thumbnailUrl : (cached?.thumbnailUrl ?? '');
    final finalUrl = effectiveUrl.isNotEmpty ? effectiveUrl : (cached?.originalUrl ?? '');
    final finalExtracted = (link?.extractedMp4Url != null && link!.extractedMp4Url!.isNotEmpty)
        ? link.extractedMp4Url!
        : (cached?.extractedMp4Url ?? '');
    final finalCategory = (link?.category.isNotEmpty == true) ? link!.category : (cached?.category ?? 'General');
    final finalDuration = totalDurationMs > 0 ? totalDurationMs : (cached?.totalDurationMs ?? 0);
    final finalPortrait = link?.isPortrait ?? cached?.isPortrait ?? false;
    final finalIsPublic = link?.isPublic ?? cached?.isPublic ?? false;

    final quickEntry = WatchEntry(
      linkId: effectiveId.isNotEmpty ? effectiveId : (cached?.linkId ?? ''),
      watchedAt: DateTime.now(),
      title: finalTitle,
      thumbnailUrl: finalThumb,
      originalUrl: finalUrl,
      extractedMp4Url: finalExtracted,
      category: finalCategory,
      isPortrait: finalPortrait,
      positionMs: positionMs,
      totalDurationMs: finalDuration,
      isTemp: isTemp,
      isPublic: finalIsPublic,
    );

    // 1. Instant RAM Map update (O(1) - Zero UI lag)
    _updateCache(quickEntry);

    // 2. RAM List update
    if (_cachedEntriesList == null) {
      await loadAll();
    }
    _cachedEntriesList ??= [];
    _cachedEntriesList!.removeWhere((e) =>
        (effectiveId.isNotEmpty && e.linkId == effectiveId) ||
        (finalUrl.isNotEmpty && e.originalUrl == finalUrl));
    _cachedEntriesList!.insert(0, quickEntry);

    // 3. Debounced disk flush (saves every 5s or on flushPending, avoids UI thread stalls)
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(seconds: 5), () {
      flushPending();
    });
  }

  /// Get last saved watch position in milliseconds
  static Future<int> getSavedPositionMs(String linkId, {String? originalUrl}) async {
    final cached = getCachedEntry(linkId, originalUrl: originalUrl);
    if (cached != null) return cached.positionMs;
    final entries = await loadAll();
    for (final entry in entries) {
      if ((linkId.isNotEmpty && entry.linkId == linkId) ||
          (originalUrl != null && originalUrl.isNotEmpty && entry.originalUrl == originalUrl)) {
        return entry.positionMs;
      }
    }
    return 0;
  }

  /// Record a video play with optional LinkModel metadata
  static Future<void> record(String linkId, {LinkModel? link, bool isTemp = false}) async {
    final effectiveId = linkId.isNotEmpty ? linkId : (link?.id ?? '');
    final effectiveUrl = link?.originalUrl ?? '';
    if (effectiveId.isEmpty && effectiveUrl.isEmpty) return;

    final cached = getCachedEntry(effectiveId, originalUrl: effectiveUrl);
    final finalTitle = (link?.title.isNotEmpty == true) ? link!.title : (cached?.title ?? '');
    final finalThumb = (link?.thumbnailUrl.isNotEmpty == true) ? link!.thumbnailUrl : (cached?.thumbnailUrl ?? '');
    final finalUrl = effectiveUrl.isNotEmpty ? effectiveUrl : (cached?.originalUrl ?? '');
    final finalExtracted = (link?.extractedMp4Url != null && link!.extractedMp4Url!.isNotEmpty)
        ? link.extractedMp4Url!
        : (cached?.extractedMp4Url ?? '');
    final finalCategory = (link?.category.isNotEmpty == true) ? link!.category : (cached?.category ?? 'General');
    final finalPortrait = link?.isPortrait ?? cached?.isPortrait ?? false;
    final finalIsPublic = link?.isPublic ?? cached?.isPublic ?? false;
    final finalPos = cached?.positionMs ?? 0;
    final finalDur = cached?.totalDurationMs ?? 0;

    final entry = WatchEntry(
      linkId: effectiveId.isNotEmpty ? effectiveId : (cached?.linkId ?? ''),
      watchedAt: DateTime.now(),
      title: finalTitle,
      thumbnailUrl: finalThumb,
      originalUrl: finalUrl,
      extractedMp4Url: finalExtracted,
      category: finalCategory,
      isPortrait: finalPortrait,
      positionMs: finalPos,
      totalDurationMs: finalDur,
      isTemp: isTemp,
      isPublic: finalIsPublic,
    );

    _updateCache(entry);

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    final List<WatchEntry> entries = raw != null
        ? (jsonDecode(raw) as List)
            .map((e) => WatchEntry.fromJson(e as Map<String, dynamic>))
            .toList()
        : [];

    entries.removeWhere((e) =>
        (effectiveId.isNotEmpty && e.linkId == effectiveId) ||
        (finalUrl.isNotEmpty && e.originalUrl == finalUrl));

    entries.insert(0, entry);
    _updateCache(entry);

    final trimmed = entries.take(_maxEntries).toList();
    await prefs.setString(
      _key,
      jsonEncode(trimmed.map((e) => e.toJson()).toList()),
    );
    notifyHistoryChanged();
  }

  /// Load all raw entries — most recent first
  static Future<List<WatchEntry>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) {
      _cachedEntriesList = [];
      return [];
    }
    final list = (jsonDecode(raw) as List)
        .map((e) => WatchEntry.fromJson(e as Map<String, dynamic>))
        .toList();
    for (final item in list) {
      _updateCache(item);
    }
    _cachedEntriesList = list;
    _isLoaded = true;
    return list;
  }

  /// Load deduplicated entries — each linkId/originalUrl appears only ONCE (most recent watch)
  static Future<List<WatchEntry>> loadDeduped({bool includeTemp = true}) async {
    final all = await loadAll();
    final seen = <String>{};
    final result = <WatchEntry>[];
    for (final entry in all) {
      if (!includeTemp && entry.isTemp) {
        continue;
      }
      if (entry.title.isEmpty && entry.originalUrl.isEmpty && entry.linkId.isEmpty) {
        continue;
      }
      final key = entry.originalUrl.isNotEmpty ? entry.originalUrl : entry.linkId;
      if (key.isNotEmpty && seen.add(key)) {
        if (entry.linkId.isNotEmpty) seen.add(entry.linkId);
        result.add(entry);
      } else if (key.isEmpty && entry.linkId.isNotEmpty && seen.add(entry.linkId)) {
        result.add(entry);
      }
    }
    return result;
  }

  /// Synchronous retrieval of deduplicated entries from RAM cache
  static List<WatchEntry> getDedupedEntriesSync({bool includeTemp = true}) {
    final all = _cachedEntriesList ?? [];
    final seen = <String>{};
    final result = <WatchEntry>[];
    for (final entry in all) {
      if (!includeTemp && entry.isTemp) {
        continue;
      }
      if (entry.title.isEmpty && entry.originalUrl.isEmpty && entry.linkId.isEmpty) {
        continue;
      }
      final key = entry.originalUrl.isNotEmpty ? entry.originalUrl : entry.linkId;
      if (key.isNotEmpty && seen.add(key)) {
        if (entry.linkId.isNotEmpty) seen.add(entry.linkId);
        result.add(entry);
      } else if (key.isEmpty && entry.linkId.isNotEmpty && seen.add(entry.linkId)) {
        result.add(entry);
      }
    }
    return result;
  }

  /// Delete a single entry from local watch history and memory cache
  static Future<void> deleteEntry(String linkId, {String? originalUrl}) async {
    if (linkId.isNotEmpty) {
      _memoryCache.remove(linkId);
    }
    if (originalUrl != null && originalUrl.isNotEmpty) {
      _memoryCache.remove(originalUrl);
    }
    if (_cachedEntriesList != null) {
      _cachedEntriesList!.removeWhere((e) =>
          (linkId.isNotEmpty && e.linkId == linkId) ||
          (originalUrl != null && originalUrl.isNotEmpty && e.originalUrl == originalUrl));
    }

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw != null) {
      final List<WatchEntry> entries = (jsonDecode(raw) as List)
          .map((e) => WatchEntry.fromJson(e as Map<String, dynamic>))
          .toList();

      entries.removeWhere((e) =>
          (linkId.isNotEmpty && e.linkId == linkId) ||
          (originalUrl != null && originalUrl.isNotEmpty && e.originalUrl == originalUrl));

      await prefs.setString(_key, jsonEncode(entries.map((e) => e.toJson()).toList()));
    }
    notifyHistoryChanged();
  }

  /// Update an existing watch history entry's metadata (title, thumbnail, category)
  static Future<void> updateEntryLink(LinkModel updatedLink) async {
    if (updatedLink.id.isEmpty && updatedLink.originalUrl.isEmpty) return;

    final cached = getCachedEntry(updatedLink.id, originalUrl: updatedLink.originalUrl);
    final updatedEntry = WatchEntry(
      linkId: updatedLink.id.isNotEmpty ? updatedLink.id : (cached?.linkId ?? ''),
      watchedAt: cached?.watchedAt ?? DateTime.now(),
      title: updatedLink.title.isNotEmpty ? updatedLink.title : (cached?.title ?? ''),
      thumbnailUrl: updatedLink.thumbnailUrl.isNotEmpty ? updatedLink.thumbnailUrl : (cached?.thumbnailUrl ?? ''),
      originalUrl: updatedLink.originalUrl.isNotEmpty ? updatedLink.originalUrl : (cached?.originalUrl ?? ''),
      extractedMp4Url: (updatedLink.extractedMp4Url != null && updatedLink.extractedMp4Url!.isNotEmpty)
          ? updatedLink.extractedMp4Url!
          : (cached?.extractedMp4Url ?? ''),
      category: updatedLink.category.isNotEmpty ? updatedLink.category : (cached?.category ?? 'General'),
      isPortrait: updatedLink.isPortrait,
      positionMs: cached?.positionMs ?? 0,
      totalDurationMs: cached?.totalDurationMs ?? 0,
      isTemp: cached?.isTemp ?? false,
      isPublic: updatedLink.isPublic,
    );
    _updateCache(updatedEntry);

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw != null) {
      final List<WatchEntry> entries = (jsonDecode(raw) as List)
          .map((e) => WatchEntry.fromJson(e as Map<String, dynamic>))
          .toList();

      final idx = entries.indexWhere((e) =>
          (updatedLink.id.isNotEmpty && e.linkId == updatedLink.id) ||
          (updatedLink.originalUrl.isNotEmpty && e.originalUrl == updatedLink.originalUrl));
      if (idx != -1) {
        entries[idx] = updatedEntry;
        await prefs.setString(_key, jsonEncode(entries.map((e) => e.toJson()).toList()));
      }
    }
    notifyHistoryChanged();
  }

  /// Clear all history
  static Future<void> clear() async {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _memoryCache.clear();
    _cachedEntriesList = [];
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
    notifyHistoryChanged();
  }
}

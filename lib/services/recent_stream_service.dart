import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Single item in the local Play Instant & Stream History
class RecentStreamItem {
  final String url;
  final String title;
  final String thumbnailUrl;
  final String category;
  final DateTime timestamp;
  final int positionMs;
  final int totalDurationMs;

  RecentStreamItem({
    required this.url,
    required this.title,
    required this.thumbnailUrl,
    required this.category,
    required this.timestamp,
    this.positionMs = 0,
    this.totalDurationMs = 0,
  });

  /// Calculate watch progress percentage (0.0 to 100.0)
  double get watchProgressPercentage {
    if (totalDurationMs <= 0 || positionMs <= 0) return 0.0;
    return ((positionMs / totalDurationMs) * 100.0).clamp(0.0, 100.0);
  }

  /// Format relative timestamp for display
  String get relativeTimeString {
    final now = DateTime.now();
    final difference = now.difference(timestamp);

    if (difference.inSeconds < 60) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else if (difference.inDays < 7) {
      return '${difference.inDays}d ago';
    } else {
      return '${timestamp.day}/${timestamp.month}/${timestamp.year}';
    }
  }

  RecentStreamItem copyWith({
    String? url,
    String? title,
    String? thumbnailUrl,
    String? category,
    DateTime? timestamp,
    int? positionMs,
    int? totalDurationMs,
  }) {
    return RecentStreamItem(
      url: url ?? this.url,
      title: title ?? this.title,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      category: category ?? this.category,
      timestamp: timestamp ?? this.timestamp,
      positionMs: positionMs ?? this.positionMs,
      totalDurationMs: totalDurationMs ?? this.totalDurationMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'url': url,
        'title': title,
        'thumbnailUrl': thumbnailUrl,
        'category': category,
        'timestamp': timestamp.toIso8601String(),
        'positionMs': positionMs,
        'totalDurationMs': totalDurationMs,
      };

  factory RecentStreamItem.fromJson(Map<String, dynamic> json) => RecentStreamItem(
        url: json['url'] ?? '',
        title: json['title'] ?? '',
        thumbnailUrl: json['thumbnailUrl'] ?? '',
        category: json['category'] ?? 'Video Stream',
        timestamp: DateTime.tryParse(json['timestamp'] ?? '') ?? DateTime.now(),
        positionMs: (json['positionMs'] as num?)?.toInt() ?? 0,
        totalDurationMs: (json['totalDurationMs'] as num?)?.toInt() ?? 0,
      );
}

/// Service that manages Play Instant & Stream History ONLY on device phone storage (SharedPreferences).
/// ZERO database writes, ZERO cloud sync.
class RecentStreamService {
  static const String _key = 'key_recent_play_urls';
  static const int _maxItems = 100;

  // In-memory cache for ultra fast reads
  static List<RecentStreamItem>? _cachedItems;
  static Timer? _persistDebounceTimer;

  /// Immediately flush any pending debounced items to SharedPreferences
  static Future<void> flushPending() async {
    _persistDebounceTimer?.cancel();
    _persistDebounceTimer = null;
    if (_cachedItems == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final strList = _cachedItems!.map((i) => jsonEncode(i.toJson())).toList();
      await prefs.setStringList(_key, strList);
    } catch (_) {}
  }

  /// Load all recent stream items from phone storage (most recent first)
  static Future<List<RecentStreamItem>> getRecentStreamItems() async {
    if (_cachedItems != null) return List.from(_cachedItems!);

    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonList = prefs.getStringList(_key);
      if (jsonList == null || jsonList.isEmpty) {
        _cachedItems = [];
        return [];
      }

      final items = <RecentStreamItem>[];
      for (final str in jsonList) {
        try {
          final Map<String, dynamic> map = jsonDecode(str);
          items.add(RecentStreamItem.fromJson(map));
        } catch (_) {}
      }

      _cachedItems = items;
      return List.from(items);
    } catch (e) {
      debugPrint("RecentStreamService getRecentStreamItems error: $e");
      return [];
    }
  }

  /// Add or update a stream item (moves it to the 1st position)
  static Future<void> addOrUpdateStreamItem(RecentStreamItem item) async {
    try {
      final items = await getRecentStreamItems();

      // Check if URL already exists
      final existingIndex = items.indexWhere(
        (i) => i.url.trim().toLowerCase() == item.url.trim().toLowerCase(),
      );

      RecentStreamItem newItem = item;
      if (existingIndex != -1) {
        final existing = items[existingIndex];
        // Preserve positionMs & totalDurationMs if not provided in the new item
        newItem = item.copyWith(
          positionMs: item.positionMs > 0 ? item.positionMs : existing.positionMs,
          totalDurationMs: item.totalDurationMs > 0 ? item.totalDurationMs : existing.totalDurationMs,
          title: item.title.isNotEmpty ? item.title : existing.title,
          thumbnailUrl: item.thumbnailUrl.isNotEmpty ? item.thumbnailUrl : existing.thumbnailUrl,
        );
        items.removeAt(existingIndex);
      }

      items.insert(0, newItem);

      // Keep up to _maxItems
      if (items.length > _maxItems) {
        items.removeRange(_maxItems, items.length);
      }

      _cachedItems = items;
      await _persistItems(items);
    } catch (e) {
      debugPrint("RecentStreamService addOrUpdateStreamItem error: $e");
    }
  }

  /// Update playback position & total duration for a stream URL (zero UI lag, RAM first + debounced disk write)
  static Future<void> updatePlaybackPosition(
    String url,
    int positionMs,
    int totalDurationMs,
  ) async {
    if (url.isEmpty) return;

    try {
      final items = await getRecentStreamItems();
      final idx = items.indexWhere(
        (i) => i.url.trim().toLowerCase() == url.trim().toLowerCase(),
      );

      if (idx != -1) {
        final existing = items[idx];
        final updated = existing.copyWith(
          positionMs: positionMs,
          totalDurationMs: totalDurationMs > 0 ? totalDurationMs : existing.totalDurationMs,
          timestamp: DateTime.now(),
        );
        items[idx] = updated;
        _cachedItems = items;

        // Debounce disk serialization by 5s to keep UI 100% stutter-free
        _persistDebounceTimer?.cancel();
        _persistDebounceTimer = Timer(const Duration(seconds: 5), () {
          flushPending();
        });
      }
    } catch (e) {
      debugPrint("RecentStreamService updatePlaybackPosition error: $e");
    }
  }

  /// Delete a single stream item by URL
  static Future<void> deleteStreamItem(String url) async {
    try {
      final items = await getRecentStreamItems();
      items.removeWhere(
        (i) => i.url.trim().toLowerCase() == url.trim().toLowerCase(),
      );
      _cachedItems = items;
      await _persistItems(items);
    } catch (e) {
      debugPrint("RecentStreamService deleteStreamItem error: $e");
    }
  }

  /// Clear all recent stream history from phone storage
  static Future<void> clearAll() async {
    try {
      _cachedItems = [];
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } catch (e) {
      debugPrint("RecentStreamService clearAll error: $e");
    }
  }

  static Future<void> _persistItems(List<RecentStreamItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    final strList = items.map((i) => jsonEncode(i.toJson())).toList();
    await prefs.setStringList(_key, strList);
  }
}

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/channel_model.dart';
import '../utils/constants.dart';

class IptvService {



  // Free-TV IPTV Live Master Playlist (updated continuously on GitHub)
  // In-Memory Cache for Instant Zero-Delay Load
  static List<ChannelModel>? _cachedChannels;

  // Set of verified dead/expired stream URLs
  static final Set<String> _deadStreamUrls = {};
  static const String _deadUrlsPrefsKey = 'iptv_dead_stream_urls';
  static bool _hasLoadedDeadUrls = false;

  /// Load dead stream URLs from SharedPreferences
  static Future<void> loadDeadUrls() async {
    if (_hasLoadedDeadUrls) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_deadUrlsPrefsKey);
      if (list != null) {
        _deadStreamUrls.addAll(list);
      }
      _hasLoadedDeadUrls = true;
    } catch (_) {}
  }

  /// Mark a stream URL as dead permanently
  static Future<void> markUrlAsDead(String streamUrl) async {
    if (_deadStreamUrls.contains(streamUrl)) return;
    _deadStreamUrls.add(streamUrl);
    _cachedChannels?.removeWhere((ch) => ch.streamUrl == streamUrl);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_deadUrlsPrefsKey, _deadStreamUrls.toList());
    } catch (_) {}
  }

  /// Returns proxied stream URL via Cloudflare Worker to bypass ISP blocks / CORS restrictions
  static String getProxiedStreamUrl(ChannelModel channel) {
    if (channel.streamUrl.startsWith('http') &&
        !channel.streamUrl.contains('workers.dev') &&
        AppConstants.cloudflareWorkerUrl.isNotEmpty) {
      return '${AppConstants.cloudflareWorkerUrl}/proxy?url=${Uri.encodeComponent(channel.streamUrl)}';
    }
    return channel.streamUrl;
  }

  /// Check if the user has active internet connection
  static Future<bool> checkInternet() async {
    try {
      final response = await http.get(Uri.parse('https://www.google.com')).timeout(const Duration(seconds: 3));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Verifies a stream URL's availability using HEAD and GET request with low bandwidth
  static Future<bool> verifyStreamUrl(ChannelModel channel) async {
    if (channel.isYouTube) {
      return true; // YouTube links are highly stable, don't ping
    }

    // Try direct link first
    bool directWorks = await _pingUrl(channel.streamUrl);
    if (directWorks) return true;

    // Try proxied stream url if not from India or if direct failed
    final proxiedUrl = getProxiedStreamUrl(channel);
    if (proxiedUrl != channel.streamUrl) {
      bool proxiedWorks = await _pingUrl(proxiedUrl);
      if (proxiedWorks) return true;
    }

    return false;
  }

  static Future<bool> _pingUrl(String url) async {
    // 1. Try HEAD request
    try {
      final response = await http.head(
        Uri.parse(url),
        headers: {
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36',
        },
      ).timeout(const Duration(milliseconds: 1600));

      if (response.statusCode >= 200 && response.statusCode < 400) {
        return true;
      }
    } catch (_) {}

    // 2. Try GET request with byte Range header (low bandwidth)
    try {
      final response = await http.get(
        Uri.parse(url),
        headers: {
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36',
          'Range': 'bytes=0-100',
        },
      ).timeout(const Duration(milliseconds: 1600));

      if (response.statusCode >= 200 && response.statusCode < 400) {
        return true;
      }
    } catch (_) {}

    return false;
  }

  static const String _keyAdminChannels = 'iptv_admin_custom_channels';


  /// Real-time stream of custom channels added by admin
  static Stream<List<ChannelModel>> getCustomChannelsStream() async* {
    yield await loadCustomChannels();
  }

  /// Load custom admin added channels from local SharedPreferences
  static Future<List<ChannelModel>> loadCustomChannels() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = prefs.getString(_keyAdminChannels);
      if (jsonString != null && jsonString.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(jsonString);
        return decoded.map((e) => ChannelModel.fromJson(e as Map<String, dynamic>)).toList();
      }
    } catch (_) {}
    return [];
  }

  /// Generates a clean normalized key for channel matching & deduplication
  static String normalizeChannelKey(String name) {
    String clean = name.toLowerCase().trim();
    // Remove resolution & quality tags: (720p), (1080p), [fhd], etc.
    clean = clean.replaceAll(RegExp(r'\((?:1080p|720p|480p|360p|hd|fhd|sd|live|in)\)', caseSensitive: false), '');
    clean = clean.replaceAll(RegExp(r'\[(?:1080p|720p|480p|360p|hd|fhd|sd|live|in)\]', caseSensitive: false), '');
    clean = clean.replaceAll(RegExp(r'\b(hd|fhd|sd|4k|live|tv|channel|online)\b', caseSensitive: false), '');
    clean = clean.replaceAll(RegExp(r'[^a-z0-9]'), '');
    return clean.isNotEmpty ? clean : name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  }

  /// Add new custom admin channel to Firestore and local cache
  static Future<void> saveCustomChannel(ChannelModel channel) async {
    try {
      final normKey = normalizeChannelKey(channel.name);

      // 1. Save to SharedPreferences & memory cache
      final list = await loadCustomChannels();
      list.removeWhere((c) =>
          (normKey.isNotEmpty && normalizeChannelKey(c.name) == normKey) ||
          c.name.toLowerCase() == channel.name.toLowerCase() ||
          c.streamUrl == channel.streamUrl);
      list.insert(0, channel);

      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(list.map((c) => c.toJson()).toList());
      await prefs.setString(_keyAdminChannels, encoded);

      if (_cachedChannels != null) {
        _cachedChannels!.removeWhere((c) =>
            (normKey.isNotEmpty && normalizeChannelKey(c.name) == normKey) ||
            c.name.toLowerCase() == channel.name.toLowerCase() ||
            c.streamUrl == channel.streamUrl);
        _cachedChannels!.insert(0, channel);
      }

    } catch (e) {
      debugPrint('saveCustomChannel error: $e');
    }
  }

  /// Delete a channel permanently from local storage
  static Future<void> deleteCustomChannel(ChannelModel channel) async {
    try {
      final normKey = normalizeChannelKey(channel.name);

      // 1. Remove from local SharedPreferences cache & memory cache
      final list = await loadCustomChannels();
      list.removeWhere((c) =>
          (normKey.isNotEmpty && normalizeChannelKey(c.name) == normKey) ||
          c.name.toLowerCase() == channel.name.toLowerCase() ||
          c.streamUrl == channel.streamUrl);

      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(list.map((c) => c.toJson()).toList());
      await prefs.setString(_keyAdminChannels, encoded);

      if (_cachedChannels != null) {
        _cachedChannels!.removeWhere((c) =>
            (normKey.isNotEmpty && normalizeChannelKey(c.name) == normKey) ||
            c.name.toLowerCase() == channel.name.toLowerCase() ||
            c.streamUrl == channel.streamUrl);
      }

      // Also add streamUrl to dead stream URLs set to prevent reload of base channel
      _deadStreamUrls.add(channel.streamUrl);
      await prefs.setStringList(_deadUrlsPrefsKey, _deadStreamUrls.toList());
    } catch (e) {
      debugPrint('deleteCustomChannel error: $e');
    }
  }


  static const String _keyCustomLogos = 'iptv_custom_channel_logos';

  /// Update any channel (custom or default) locally
  static Future<void> updateChannelGlobally({
    required String originalName,
    required ChannelModel updatedChannel,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // 1. Save custom logo override if logoUrl changed
      if (updatedChannel.logoUrl.isNotEmpty) {
        final logosJson = prefs.getString(_keyCustomLogos);
        Map<String, String> logos = {};
        if (logosJson != null && logosJson.isNotEmpty) {
          final decoded = jsonDecode(logosJson) as Map<String, dynamic>;
          logos = decoded.map((k, v) => MapEntry(k, v.toString()));
        }
        logos[originalName] = updatedChannel.logoUrl;
        logos[updatedChannel.name] = updatedChannel.logoUrl;
        await prefs.setString(_keyCustomLogos, jsonEncode(logos));
      }

      // 2. Update custom admin channels list
      final customList = await loadCustomChannels();
      final idx = customList.indexWhere((c) =>
          c.name.toLowerCase() == originalName.toLowerCase() ||
          c.name.toLowerCase() == updatedChannel.name.toLowerCase() ||
          c.streamUrl == updatedChannel.streamUrl);

      if (idx != -1) {
        customList[idx] = updatedChannel;
      } else {
        customList.insert(0, updatedChannel);
      }
      final encoded = jsonEncode(customList.map((c) => c.toJson()).toList());
      await prefs.setString(_keyAdminChannels, encoded);

      // 3. Update memory cache immediately
      if (_cachedChannels != null) {
        final cacheIdx = _cachedChannels!.indexWhere((c) =>
            c.name.toLowerCase() == originalName.toLowerCase() ||
            c.name.toLowerCase() == updatedChannel.name.toLowerCase() ||
            c.streamUrl == updatedChannel.streamUrl);
        if (cacheIdx != -1) {
          _cachedChannels![cacheIdx] = updatedChannel;
        } else {
          _cachedChannels!.insert(0, updatedChannel);
        }
      }
    } catch (e) {
      debugPrint('updateChannelGlobally error: $e');
    }
  }

  /// Sync user pinned channels (Live TV & Home)
  static Future<void> syncPinnedChannels({
    required String userId,
    List<String>? pinnedTvChannels,
    List<String>? pinnedHomeChannels,
  }) async {}

  static Future<void> syncPinnedChannelsToFirestore({
    required String userId,
    List<String>? pinnedTvChannels,
    List<String>? pinnedHomeChannels,
  }) => syncPinnedChannels(userId: userId, pinnedTvChannels: pinnedTvChannels, pinnedHomeChannels: pinnedHomeChannels);

  /// Load user pinned channels
  static Future<Map<String, List<String>>> loadPinnedChannels(String userId) async {
    return {};
  }

  static Future<Map<String, List<String>>> loadPinnedChannelsFromFirestore(String userId) => loadPinnedChannels(userId);

  /// Check if a channel is an Indian channel
  static bool isIndianChannel(ChannelModel c) {
    final country = c.country.toUpperCase();
    final group = c.groupTitle.toLowerCase();
    final name = c.name.toLowerCase();
    final tvgId = c.tvgId.toLowerCase();

    if (country == 'IN' || country == 'INDIA' || group == 'india' || group.contains('india')) {
      return true;
    }
    if (tvgId.endsWith('.in') || tvgId.contains('.in@') || tvgId.contains('.in')) {
      return true;
    }
    if (name.contains('aaj tak') ||
        name.contains('abp') ||
        name.contains('ndtv') ||
        name.contains('zee') ||
        name.contains('star plus') ||
        name.contains('star sports') ||
        name.contains('colors') ||
        name.contains('sony') ||
        name.contains('dd ') ||
        name.contains('dd news') ||
        name.contains('dd national') ||
        name.contains('dd sports') ||
        name.contains('tv9') ||
        name.contains('republic') ||
        name.contains('news18') ||
        name.contains('9xm') ||
        name.contains('9x') ||
        name.contains('b4u') ||
        name.contains('mastiii') ||
        name.contains('sanskar') ||
        name.contains('aastha') ||
        name.contains('india') ||
        name.contains('bharat') ||
        name.contains('samachar') ||
        name.contains('khabar')) {
      return true;
    }
    if (country != 'US' && country != 'GB' && country != 'UK' && country != 'DE' && country != 'JP' && country != 'FR' && country != 'KR' && country != 'CA') {
      final lang = c.language.toLowerCase();
      if (lang == 'hindi' ||
          lang == 'bengali' ||
          lang == 'bangla' ||
          lang == 'tamil' ||
          lang == 'telugu' ||
          lang == 'kannada' ||
          lang == 'malayalam' ||
          lang == 'marathi' ||
          lang == 'gujarati' ||
          lang == 'punjabi' ||
          lang == 'urdu') {
        return true;
      }
    }
    return false;
  }

  /// Fetches only the channels curated and added by Admin from Firestore & local storage
  static Future<List<ChannelModel>> fetchChannels({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedChannels != null && _cachedChannels!.isNotEmpty) {
      return _cachedChannels!;
    }

    final customChannels = await loadCustomChannels();
    _cachedChannels = customChannels;
    return customChannels;
  }

  /// Reports a playback failure on a stream URL for debugging and fallback handling.
  static Future<void> reportPlaybackFailure(String streamUrl) async {
    debugPrint('Playback failure recorded on live stream: $streamUrl');
  }

  /// Check if a channel stream URL is marked dead
  static bool isDead(String streamUrl) => _deadStreamUrls.contains(streamUrl);

  /// Groups channels by country/group-title
  static Map<String, List<ChannelModel>> groupByCountry(
      List<ChannelModel> channels) {
    final Map<String, List<ChannelModel>> grouped = {};
    for (final ch in channels) {
      final key = ch.groupTitle.isNotEmpty ? ch.groupTitle : 'Other';
      grouped.putIfAbsent(key, () => []).add(ch);
    }

    final entries = grouped.entries.toList()
      ..sort((a, b) {
        if (a.key == 'India') return -1;
        if (b.key == 'India') return 1;
        return a.key.compareTo(b.key);
      });

    return Map.fromEntries(entries);
  }
}

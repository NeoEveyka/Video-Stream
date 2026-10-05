import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'cloudflare_db_service.dart';

/// Model representing the 24-Hour Shared Study Access Key
class StudyKeyInfo {
  final String token;
  final DateTime createdAt;
  final DateTime expiresAt;
  final String generatedBy;

  const StudyKeyInfo({
    required this.token,
    required this.createdAt,
    required this.expiresAt,
    this.generatedBy = 'Community Student',
  });

  /// Factory for when no key has been activated yet
  factory StudyKeyInfo.empty() {
    final now = DateTime.now();
    return StudyKeyInfo(
      token: '',
      createdAt: now.subtract(const Duration(hours: 25)),
      expiresAt: now.subtract(const Duration(hours: 1)),
      generatedBy: 'None',
    );
  }

  bool get isValid =>
      token.trim().isNotEmpty &&
      token.trim().length >= 8 &&
      DateTime.now().isBefore(expiresAt);

  Duration get remainingDuration {
    final now = DateTime.now();
    if (now.isAfter(expiresAt)) return Duration.zero;
    final diff = expiresAt.difference(now);
    if (diff > const Duration(hours: 24)) {
      return const Duration(hours: 24);
    }
    return diff;
  }

  /// Percentage of 24 hours remaining (0.0 to 1.0)
  double get progressFraction {
    if (!isValid) return 0.0;
    final total = expiresAt.difference(createdAt).inSeconds;
    if (total <= 0) return 0.0;
    final remaining = remainingDuration.inSeconds;
    return (remaining / total).clamp(0.0, 1.0);
  }

  String get formattedRemaining {
    final rem = remainingDuration;
    if (rem == Duration.zero) return "Expired";
    final h = rem.inHours.clamp(0, 24);
    final m = rem.inMinutes.remainder(60);
    final s = rem.inSeconds.remainder(60);
    return "${h.toString().padLeft(2, '0')}h ${m.toString().padLeft(2, '0')}m ${s.toString().padLeft(2, '0')}s";
  }

  Map<String, dynamic> toJson() => {
        'token': token,
        'createdAt': createdAt.toIso8601String(),
        'expiresAt': expiresAt.toIso8601String(),
        'generatedBy': generatedBy,
      };

  factory StudyKeyInfo.fromJson(Map<String, dynamic> json) {
    final createdAt = json['createdAt'] != null
        ? DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now()
        : DateTime.now();
    DateTime parsedExpiresAt = json['expiresAt'] != null
        ? DateTime.tryParse(json['expiresAt'].toString()) ??
            createdAt.add(const Duration(hours: 24))
        : createdAt.add(const Duration(hours: 24));

    // Clamp expiration to max 24 hours from createdAt to keep 24h pass strictly within 24 hours
    final max24 = createdAt.add(const Duration(hours: 24));
    if (parsedExpiresAt.isAfter(max24)) {
      parsedExpiresAt = max24;
    }

    return StudyKeyInfo(
      token: json['token']?.toString() ?? '',
      createdAt: createdAt,
      expiresAt: parsedExpiresAt,
      generatedBy: json['generatedBy']?.toString() ?? 'Community Student',
    );
  }
}

/// Central Service to manage the 24-Hour Shared Study Access Key via Cloudflare & Local Disk
class StudyKeyService {
  static final StudyKeyService instance = StudyKeyService._internal();
  StudyKeyService._internal();

  static const String _cfKeySettingName = 'pw_study_access_key';
  static const String _localPrefKey = 'pw_local_study_key_json';

  // Master base token for key generation redirect
  static const String defaultFallbackToken =
      "eyJ0eXAiOiJKV1QiLCJhbGciOiJIUzI1NiJ9.eyJkb20iOiJkb3dubG9hZC5wd3Rob3IubGl2ZSIsImV4cCI6MTc5MTA5MTIzMywiciI6ImFhNzk3YmU4MDQ4NWQ2MzgifQ.yApKf3ZGuRiqPesK4BXzSxD8VofMt73lvwpZcXJxeAs";

  StudyKeyInfo? _cachedKeyInfo;
  final ValueNotifier<StudyKeyInfo?> keyInfoNotifier = ValueNotifier<StudyKeyInfo?>(null);

  /// Key generation URL generator with latest base token
  String get keyGenerationUrl {
    final currentToken = (_cachedKeyInfo != null && _cachedKeyInfo!.isValid)
        ? _cachedKeyInfo!.token
        : defaultFallbackToken;
    return "https://download.pwthor.live/keygenrate?token=${Uri.encodeComponent(currentToken)}";
  }

  /// Initialize & pre-load key from local storage, then sync with Cloudflare in background
  Future<void> initialize() async {
    await _loadFromLocalStorage();
    // Background sync with Cloudflare D1
    unawaited(syncWithCloudflare());
  }

  /// Fetch active token string (used in HTTP headers / video player / cookies)
  Future<String> getActiveToken() async {
    final info = await getActiveKeyInfo();
    if (info.isValid && info.token.isNotEmpty) {
      return info.token;
    }
    final liveToken = await fetchLiveDirectLoginToken();
    if (liveToken != null && liveToken.isNotEmpty) {
      return liveToken;
    }
    return defaultFallbackToken;
  }

  /// Automatically fetch and activate fresh live session token from PWThor
  Future<String?> fetchLiveDirectLoginToken() async {
    try {
      final client = HttpClient();
      client.userAgent =
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';
      final req = await client
          .getUrl(Uri.parse('https://pwthor.live/api/auth/direct-login'))
          .timeout(const Duration(seconds: 8));
      req.followRedirects = false;
      req.headers.set('User-Agent', client.userAgent!);
      final res = await req.close().timeout(const Duration(seconds: 8));
      for (final cookie in res.cookies) {
        if (cookie.name == 'auth_token' && cookie.value.isNotEmpty) {
          final token = cookie.value;
          await saveNewKey(token, generatedBy: 'PWThor Live Direct');
          debugPrint("✅ Automatically acquired live PWThor auth_token session");
          return token;
        }
      }
    } catch (e) {
      debugPrint("Error fetching live direct login token: $e");
    }
    return null;
  }

  /// Get currently active key info
  Future<StudyKeyInfo> getActiveKeyInfo({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedKeyInfo != null && _cachedKeyInfo!.isValid) {
      return _cachedKeyInfo!;
    }

    // 1. Try syncing from Cloudflare D1
    final cloudKey = await syncWithCloudflare();
    if (cloudKey != null && cloudKey.isValid) {
      return cloudKey;
    }

    // 2. Try local disk
    if (_cachedKeyInfo == null || forceRefresh) {
      await _loadFromLocalStorage();
    }

    if (_cachedKeyInfo != null && _cachedKeyInfo!.isValid) {
      return _cachedKeyInfo!;
    }

    // 3. No active valid key found -> return empty/inactive info
    final empty = StudyKeyInfo.empty();
    _cachedKeyInfo = empty;
    keyInfoNotifier.value = empty;
    return empty;
  }

  /// Sync active key from Cloudflare D1 Serverless Database
  Future<StudyKeyInfo?> syncWithCloudflare() async {
    try {
      final settings = await CloudflareDbService.instance.getAppSettings();
      if (settings.containsKey(_cfKeySettingName)) {
        final rawJson = settings[_cfKeySettingName];
        if (rawJson != null && rawJson.isNotEmpty) {
          final decoded = jsonDecode(rawJson);
          if (decoded is Map<String, dynamic>) {
            final cloudInfo = StudyKeyInfo.fromJson(decoded);
            if (cloudInfo.isValid) {
              _cachedKeyInfo = cloudInfo;
              keyInfoNotifier.value = cloudInfo;
              await _saveToLocalStorage(cloudInfo);
              debugPrint("✅ Synced active 24h key from Cloudflare (Expires in: ${cloudInfo.formattedRemaining})");
              return cloudInfo;
            }
          }
        }
      }
    } catch (e) {
      debugPrint("Error syncing key from Cloudflare: $e");
    }
    return null;
  }

  /// Helper to extract expiration timestamp from JWT payload
  static DateTime? parseJwtExpiration(String token) {
    try {
      final parts = token.split('.');
      if (parts.length >= 2) {
        String payload = parts[1];
        // Normalize base64 padding
        while (payload.length % 4 != 0) {
          payload += '=';
        }
        final decodedJson = utf8.decode(base64Url.decode(payload));
        final Map<String, dynamic> map = jsonDecode(decodedJson);
        if (map.containsKey('exp') && map['exp'] is num) {
          final expSeconds = (map['exp'] as num).toInt();
          final expDate = DateTime.fromMillisecondsSinceEpoch(expSeconds * 1000);
          if (expDate.isAfter(DateTime.now())) {
            return expDate;
          }
        }
      }
    } catch (e) {
      debugPrint("Could not parse JWT expiration: $e");
    }
    return null;
  }

  /// Clean & extract key from user input (raw token, full URL, or key/token param)
  static String extractCleanToken(String rawInput) {
    String clean = rawInput.trim();

    // 1. If user pastes full URL with ?key=... or ?token=... or ?code=...
    if (clean.contains('http://') || clean.contains('https://') || clean.contains('?') || clean.contains('&')) {
      try {
        final uri = Uri.tryParse(clean);
        if (uri != null) {
          if (uri.queryParameters.containsKey('key') && uri.queryParameters['key']!.isNotEmpty) {
            clean = uri.queryParameters['key']!;
          } else if (uri.queryParameters.containsKey('token') && uri.queryParameters['token']!.isNotEmpty) {
            clean = uri.queryParameters['token']!;
          } else if (uri.queryParameters.containsKey('code') && uri.queryParameters['code']!.isNotEmpty) {
            clean = uri.queryParameters['code']!;
          }
        }
      } catch (_) {}

      // Regex fallback for url parameter
      if (clean.contains('key=')) {
        final match = RegExp(r'key=([A-Za-z0-9_\-\.]+)').firstMatch(clean);
        if (match != null && match.group(1) != null) {
          clean = match.group(1)!;
        }
      } else if (clean.contains('token=')) {
        final match = RegExp(r'token=([A-Za-z0-9_\-\.]+)').firstMatch(clean);
        if (match != null && match.group(1) != null) {
          clean = match.group(1)!;
        }
      }
    }

    // 2. Extract standard JWT token pattern (eyJ...) if embedded in text/url
    final jwtMatch = RegExp(r'(eyJ[A-Za-z0-9_\-\.]+\.[A-Za-z0-9_\-\.]+\.[A-Za-z0-9_\-\.]+)').firstMatch(clean);
    if (jwtMatch != null && jwtMatch.group(1) != null) {
      clean = jwtMatch.group(1)!;
    }

    return clean.trim();
  }

  /// Save newly generated key (valid for exactly 24 Hours) to Cloudflare + Local Storage
  Future<bool> saveNewKey(String rawTokenOrKey, {String generatedBy = 'Student User'}) async {
    final cleanToken = extractCleanToken(rawTokenOrKey);

    if (cleanToken.isEmpty || cleanToken.length < 8) {
      return false;
    }

    final now = DateTime.now();
    // 24h pass is valid for at most 24 hours from activation
    final max24h = now.add(const Duration(hours: 24));
    final parsedExp = parseJwtExpiration(cleanToken);
    final expiresAt = (parsedExp != null && parsedExp.isBefore(max24h)) ? parsedExp : max24h;

    final newKeyInfo = StudyKeyInfo(
      token: cleanToken,
      createdAt: now,
      expiresAt: expiresAt,
      generatedBy: generatedBy,
    );

    _cachedKeyInfo = newKeyInfo;
    keyInfoNotifier.value = newKeyInfo;

    // 1. Save to local disk for instant 0ms access
    await _saveToLocalStorage(newKeyInfo);

    // 2. Broadcast and save to Cloudflare D1 for ALL users
    try {
      final jsonPayload = jsonEncode(newKeyInfo.toJson());
      await CloudflareDbService.instance.saveAppSetting(_cfKeySettingName, jsonPayload);
      debugPrint("🚀 24-Hour Study Key broadcasted to Cloudflare for all users! Expires: ${newKeyInfo.formattedRemaining}");
      return true;
    } catch (e) {
      debugPrint("Failed to broadcast key to Cloudflare: $e");
      return true; // Still saved locally
    }
  }

  /// Clear active key (e.g. for manual reset / logout)
  Future<void> clearKey() async {
    final empty = StudyKeyInfo.empty();
    _cachedKeyInfo = empty;
    keyInfoNotifier.value = empty;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_localPrefKey);
    } catch (_) {}
  }

  // ── Local Disk Persistence ───────────────────────────────────────────────

  Future<void> _loadFromLocalStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localPrefKey);
      if (raw != null && raw.isNotEmpty) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        final info = StudyKeyInfo.fromJson(data);
        if (info.isValid) {
          _cachedKeyInfo = info;
          keyInfoNotifier.value = _cachedKeyInfo;
        } else {
          _cachedKeyInfo = StudyKeyInfo.empty();
          keyInfoNotifier.value = _cachedKeyInfo;
        }
      } else {
        _cachedKeyInfo = StudyKeyInfo.empty();
        keyInfoNotifier.value = _cachedKeyInfo;
      }
    } catch (e) {
      debugPrint("Error reading local study key: $e");
    }
  }

  Future<void> _saveToLocalStorage(StudyKeyInfo info) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_localPrefKey, jsonEncode(info.toJson()));
    } catch (e) {
      debugPrint("Error saving local study key: $e");
    }
  }
}


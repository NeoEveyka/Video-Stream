import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'cloudflare_db_service.dart';

/// Smart Media Deduplication Service (WhatsApp-Style)
/// Computes SHA-256 hash of media bytes and reuses existing cloud storage URLs
/// so the exact same media is never uploaded twice.
class MediaDeduplicationService {
  static final MediaDeduplicationService instance =
      MediaDeduplicationService._internal();
  MediaDeduplicationService._internal();

  // In-memory cache for 0ms lookup
  final Map<String, String> _hashToUrlCache = {};

  /// Calculate SHA-256 hash string for raw bytes
  String calculateHash(Uint8List bytes) {
    return sha256.convert(bytes).toString();
  }

  /// Check if a media with this hash has already been uploaded to storage
  Future<String?> getExistingMediaUrl(String hash) async {
    if (hash.isEmpty) return null;

    // 1. In-memory check (0ms)
    final memoryUrl = _hashToUrlCache[hash];
    if (memoryUrl != null && memoryUrl.isNotEmpty) {
      return memoryUrl;
    }

    // 2. Local SharedPreferences check
    try {
      final sp = await SharedPreferences.getInstance();
      final localUrl = sp.getString('media_hash_$hash');
      if (localUrl != null && localUrl.isNotEmpty) {
        _hashToUrlCache[hash] = localUrl;
        return localUrl;
      }
    } catch (_) {}

    // 3. Remote Cloudflare App Settings check
    try {
      final settings = await CloudflareDbService.instance.getAppSettings();
      final remoteUrl = settings['media_hash_$hash'];
      if (remoteUrl != null && remoteUrl.isNotEmpty) {
        _hashToUrlCache[hash] = remoteUrl;
        final sp = await SharedPreferences.getInstance();
        await sp.setString('media_hash_$hash', remoteUrl);
        return remoteUrl;
      }
    } catch (_) {}

    return null;
  }

  /// Save media hash -> remote URL mapping locally and in the cloud
  Future<void> saveMediaHash(String hash, String url) async {
    if (hash.isEmpty || url.isEmpty) return;

    _hashToUrlCache[hash] = url;

    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString('media_hash_$hash', url);
    } catch (_) {}

    try {
      await CloudflareDbService.instance.saveAppSetting('media_hash_$hash', url);
    } catch (_) {}
  }
}


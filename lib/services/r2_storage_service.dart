import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/constants.dart';
import 'cloudflare_auth_service.dart';
import 'cloudflare_db_service.dart';
import 'image_compression_service.dart';

class R2ConfigModel {
  final String accountId;
  final String accessKeyId;
  final String secretAccessKey;
  final String bucketName;
  final String publicDomain;
  final bool isEnabled;

  R2ConfigModel({
    this.accountId = '',
    this.accessKeyId = '',
    this.secretAccessKey = '',
    this.bucketName = '',
    this.publicDomain = '',
    this.isEnabled = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'accountId': accountId,
      'accessKeyId': accessKeyId,
      'secretAccessKey': secretAccessKey,
      'bucketName': bucketName,
      'publicDomain': publicDomain,
      'isEnabled': isEnabled,
      'updatedAt': DateTime.now().toIso8601String(),
    };
  }

  factory R2ConfigModel.fromMap(Map<String, dynamic>? map) {
    if (map == null) return R2ConfigModel();
    return R2ConfigModel(
      accountId: map['accountId'] ?? '',
      accessKeyId: map['accessKeyId'] ?? '',
      secretAccessKey: map['secretAccessKey'] ?? '',
      bucketName: map['bucketName'] ?? '',
      publicDomain: map['publicDomain'] ?? '',
      isEnabled: map['isEnabled'] ?? false,
    );
  }

  bool get isValid =>
      accountId.isNotEmpty &&
      accessKeyId.isNotEmpty &&
      secretAccessKey.isNotEmpty &&
      bucketName.isNotEmpty;
}

class R2StorageService {
  static const String _prefsKey = 'r2_config_v1';

  /// Get current R2 configuration from SharedPreferences or Cloudflare remote config
  static Future<R2ConfigModel> getConfig() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null) {
        final localCfg = R2ConfigModel.fromMap(jsonDecode(raw) as Map<String, dynamic>);
        if (localCfg.isValid) return localCfg;
      }
    } catch (e) {
      debugPrint('R2StorageService.getConfig local error: $e');
    }

    // Remote sync from Cloudflare app_settings
    try {
      final settings = await CloudflareDbService.instance.getAppSettings();
      final rawVal = settings['r2_storage_config'];
      if (rawVal != null) {
        final decoded = jsonDecode(rawVal);
        if (decoded is Map) {
          final remoteCfg = R2ConfigModel.fromMap(Map<String, dynamic>.from(decoded));
          if (remoteCfg.isValid) {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_prefsKey, jsonEncode(remoteCfg.toMap()));
            return remoteCfg;
          }
        }
      }
    } catch (e) {
      debugPrint('R2StorageService.getConfig remote sync error: $e');
    }

    return R2ConfigModel();
  }

  /// Save / Update R2 configuration in SharedPreferences and sync to Cloudflare
  static Future<void> saveConfig(R2ConfigModel config) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(config.toMap()));
    } catch (e) {
      debugPrint('R2StorageService.saveConfig local error: $e');
    }

    try {
      await CloudflareDbService.instance.saveAppSetting('r2_storage_config', jsonEncode(config.toMap()));
    } catch (e) {
      debugPrint('R2StorageService.saveConfig remote sync error: $e');
    }
  }

  /// Upload image bytes to Cloudflare R2 bucket with automatic WebP compression
  static Future<String?> uploadImage({
    required Uint8List bytes,
    required String fileName,
    String folder = 'albums',
  }) async {
    // 1. Automatic Image Compression to WebP (only if not already compressed)
    Uint8List uploadBytes = bytes;
    String cleanExt = fileName.toLowerCase();
    if (bytes.length > 300 * 1024 && (cleanExt.endsWith('.jpg') || cleanExt.endsWith('.jpeg') || cleanExt.endsWith('.png'))) {
      try {
        final compressed = await ImageCompressionService.processImageForChat(rawBytes: bytes, targetQuality: 85, maxDimension: 800);
        if (compressed.webpBytes.isNotEmpty) {
          uploadBytes = compressed.webpBytes;
          if (!fileName.toLowerCase().endsWith('.webp')) {
            fileName = '${fileName.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '')}.webp';
          }
        }
      } catch (compErr) {
        debugPrint("R2StorageService compression error: $compErr");
      }
    }

    // 2. Direct Cloudflare Edge Worker Upload (100% Reliable & Native)
    try {
      final uploadUri = Uri.parse(
        '${AppConstants.cfWorkerHost}/api/upload?filename=${Uri.encodeComponent(fileName)}&folder=$folder',
      );
      final token = CloudflareAuthService.instance.jwtToken;
      final response = await http.post(
        uploadUri,
        headers: {
          'Content-Type': _guessContentType(fileName),
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
        body: uploadBytes,
      ).timeout(const Duration(seconds: 35));

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        if (data['success'] == true && data['url'] != null) {
          debugPrint('R2 Upload Success (Native Worker): ${data['url']} (${(uploadBytes.length / 1024).toStringAsFixed(1)} KB)');
          return data['url'] as String;
        }
      }
    } catch (e) {
      debugPrint('Direct worker upload failed, trying S3 SigV4 fallback: $e');
    }

    // 3. Fallback S3 SigV4 Upload
    final config = await getConfig();
    if (!config.isValid) {
      debugPrint('R2 config is incomplete.');
      return null;
    }

    try {
      final cleanFileName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final objectKey = '$folder/${DateTime.now().millisecondsSinceEpoch}_$cleanFileName';

      final host = '${config.accountId}.r2.cloudflarestorage.com';
      final endpointUri = Uri.parse('https://$host/${config.bucketName}/$objectKey');

      final now = DateTime.now().toUtc();
      final amzDate = DateFormat("yyyyMMdd'T'HHmmss'Z'").format(now);
      final dateStamp = DateFormat('yyyyMMdd').format(now);
      final region = 'auto';
      final service = 's3';

      final payloadHash = sha256.convert(uploadBytes).toString();

      final canonicalHeaders =
          'host:$host\nx-amz-content-sha256:$payloadHash\nx-amz-date:$amzDate\n';
      const signedHeaders = 'host;x-amz-content-sha256;x-amz-date';

      final canonicalRequest = [
        'PUT',
        '/${config.bucketName}/$objectKey',
        '',
        canonicalHeaders,
        signedHeaders,
        payloadHash,
      ].join('\n');

      final credentialScope = '$dateStamp/$region/$service/aws4_request';
      final stringToSign = [
        'AWS4-HMAC-SHA256',
        amzDate,
        credentialScope,
        sha256.convert(utf8.encode(canonicalRequest)).toString(),
      ].join('\n');

      final kDate = _hmacSha256(utf8.encode('AWS4${config.secretAccessKey}'), dateStamp);
      final kRegion = _hmacSha256(kDate, region);
      final kService = _hmacSha256(kRegion, service);
      final kSigning = _hmacSha256(kService, 'aws4_request');

      final signature =
          _hmacSha256(kSigning, stringToSign).map((b) => b.toRadixString(16).padLeft(2, '0')).join();

      final authorization =
          'AWS4-HMAC-SHA256 Credential=${config.accessKeyId}/$credentialScope, SignedHeaders=$signedHeaders, Signature=$signature';

      final response = await http.put(
        endpointUri,
        headers: {
          'Host': host,
          'x-amz-date': amzDate,
          'x-amz-content-sha256': payloadHash,
          'Authorization': authorization,
          'Content-Type': _guessContentType(fileName),
        },
        body: uploadBytes,
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        String baseUrl = config.publicDomain.trim();
        if (baseUrl.endsWith('/')) {
          baseUrl = baseUrl.substring(0, baseUrl.length - 1);
        }
        if (baseUrl.isEmpty) {
          baseUrl = 'https://$host/${config.bucketName}';
        }
        final finalUrl = '$baseUrl/$objectKey';
        debugPrint('R2 Upload Success: $finalUrl');
        return finalUrl;
      } else {
        debugPrint('R2 Upload Failed [${response.statusCode}]: ${response.body}');
        return null;
      }
    } catch (e) {
      debugPrint('R2 Upload Exception: $e');
      return null;
    }
  }

  static List<int> _hmacSha256(List<int> key, String data) {
    final hmac = Hmac(sha256, key);
    return hmac.convert(utf8.encode(data)).bytes;
  }

  static String _guessContentType(String fileName) {
    final ext = fileName.toLowerCase();
    if (ext.endsWith('.png')) return 'image/png';
    if (ext.endsWith('.jpg') || ext.endsWith('.jpeg')) return 'image/jpeg';
    if (ext.endsWith('.webp')) return 'image/webp';
    if (ext.endsWith('.gif')) return 'image/gif';
    return 'application/octet-stream';
  }
}

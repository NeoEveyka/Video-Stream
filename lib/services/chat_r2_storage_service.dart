import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'r2_storage_service.dart';

class ChatR2UploadResult {
  final bool success;
  final String? url;
  final DateTime expiresAt;
  final String? error;

  ChatR2UploadResult({
    required this.success,
    this.url,
    required this.expiresAt,
    this.error,
  });
}

class ChatR2StorageService {
  static const String _defaultWorkerEndpoint =
      'https://2ndbackendterastrem.baniarohan009.workers.dev';

  /// Upload chat media (Image/Video/Audio) to Cloudflare R2 with 30-Day Auto-Expiry
  /// Automatically uploads to Cloudflare Edge R2 bucket `terastream-media`
  static Future<ChatR2UploadResult> uploadChatMedia({
    required Uint8List bytes,
    required String fileName,
    int expiryDays = 30,
  }) async {
    final now = DateTime.now();
    final expiresAt = now.add(Duration(days: expiryDays));
    final dateFolder = DateFormat('yyyyMMdd').format(now);
    final folderPath = 'chat_media/$dateFolder';

    // 1. Direct Edge Worker R2 Upload (Zero Config, 100% Native)
    try {
      final uploadUri = Uri.parse(
        '$_defaultWorkerEndpoint/api/upload?filename=${Uri.encodeComponent(fileName)}&folder=$folderPath',
      );

      final response = await http.post(
        uploadUri,
        headers: {
          'Content-Type': fileName.endsWith('.webp') ? 'image/webp' : 'application/octet-stream',
        },
        body: bytes,
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        if (data['success'] == true && data['url'] != null) {
          debugPrint("Cloudflare R2 Direct Upload Success: ${data['url']}");
          return ChatR2UploadResult(
            success: true,
            url: data['url'],
            expiresAt: expiresAt,
          );
        }
      }
    } catch (edgeErr) {
      debugPrint("Edge worker direct upload error: $edgeErr, falling back to S3 client...");
    }

    // 2. Fallback to S3 SigV4 client if configured
    try {
      final mediaUrl = await R2StorageService.uploadImage(
        bytes: bytes,
        fileName: fileName,
        folder: folderPath,
      );

      if (mediaUrl != null && mediaUrl.isNotEmpty) {
        return ChatR2UploadResult(
          success: true,
          url: mediaUrl,
          expiresAt: expiresAt,
        );
      } else {
        return ChatR2UploadResult(
          success: false,
          expiresAt: expiresAt,
          error: "Cloudflare R2 upload returned empty URL.",
        );
      }
    } catch (e) {
      debugPrint("ChatR2StorageService upload error: $e");
      return ChatR2UploadResult(
        success: false,
        expiresAt: expiresAt,
        error: e.toString(),
      );
    }
  }
}

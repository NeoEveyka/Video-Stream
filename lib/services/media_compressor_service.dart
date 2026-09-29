import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/return_code.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffprobe_kit.dart';

class VideoCompressionResult {
  final bool success;
  final String? error;
  final File? compressedFile;
  final int durationSeconds;
  final int fileSizeBytes;
  final Uint8List? thumbnailBytes;

  VideoCompressionResult({
    required this.success,
    this.error,
    this.compressedFile,
    this.durationSeconds = 0,
    this.fileSizeBytes = 0,
    this.thumbnailBytes,
  });
}

class MediaCompressorService {
  static const int maxVideoDurationSeconds = 1800; // 30 Minutes Limit

  /// Get Video Duration in Seconds using FFprobe
  static Future<int> getVideoDurationSeconds(String filePath) async {
    try {
      final mediaInfo = await FFprobeKit.getMediaInformation(filePath);
      final info = mediaInfo.getMediaInformation();
      if (info != null && info.getDuration() != null) {
        final durationDouble = double.tryParse(info.getDuration()!) ?? 0.0;
        return durationDouble.round();
      }
    } catch (e) {
      debugPrint("Error reading video duration: $e");
    }
    return 0;
  }

  /// Compress Video & Enforce 30-Minute Limit
  static Future<VideoCompressionResult> compressVideo({
    required File inputFile,
    Function(double progress)? onProgress,
  }) async {
    if (!inputFile.existsSync()) {
      return VideoCompressionResult(success: false, error: "File does not exist");
    }

    try {
      // 1. Check Duration Limit (Max 30 min)
      final duration = await getVideoDurationSeconds(inputFile.path);
      if (duration > maxVideoDurationSeconds) {
        return VideoCompressionResult(
          success: false,
          error: "Video duration exceeds 30 minutes limit (${(duration / 60).toStringAsFixed(1)} mins)",
          durationSeconds: duration,
        );
      }

      final tempDir = await getTemporaryDirectory();
      final outputPath = p.join(
        tempDir.path,
        "comp_${DateTime.now().millisecondsSinceEpoch}.mp4",
      );
      final thumbPath = p.join(
        tempDir.path,
        "thumb_${DateTime.now().millisecondsSinceEpoch}.jpg",
      );

      // 2. Extract 1st Frame Thumbnail
      try {
        await FFmpegKit.execute(
          '-ss 00:00:01 -i "${inputFile.path}" -vframes 1 -q:v 2 "$thumbPath" -y',
        );
      } catch (e) {
        debugPrint("Thumbnail extraction error: $e");
      }

      Uint8List? thumbBytes;
      final thumbFile = File(thumbPath);
      if (thumbFile.existsSync()) {
        thumbBytes = await thumbFile.readAsBytes();
      }

      // 3. Compress Video with H.264 CRF 26 (Fast, Crisp 720p scaling, High compression)
      final cmd = '-i "${inputFile.path}" -vf "scale=\'min(1280,iw)\':-2" -c:v libx264 -preset veryfast -crf 26 -c:a aac -b:a 128k -movflags +faststart "$outputPath" -y';
      
      final session = await FFmpegKit.execute(cmd);
      final returnCode = await session.getReturnCode();

      if (ReturnCode.isSuccess(returnCode)) {
        final compressedFile = File(outputPath);
        final size = await compressedFile.length();
        final originalSize = await inputFile.length();

        // 🛡️ CRITICAL GUARD: Never allow compressed file to be larger than original!
        if (size >= originalSize) {
          debugPrint("MediaCompressor: Compressed size ($size) >= Original ($originalSize). Keeping original file.");
          try {
            await compressedFile.delete();
          } catch (_) {}
          return VideoCompressionResult(
            success: true,
            compressedFile: inputFile,
            durationSeconds: duration,
            fileSizeBytes: originalSize,
            thumbnailBytes: thumbBytes,
          );
        }

        return VideoCompressionResult(
          success: true,
          compressedFile: compressedFile,
          durationSeconds: duration,
          fileSizeBytes: size,
          thumbnailBytes: thumbBytes,
        );
      } else {
        // Fallback to original file if compression had issues
        final originalSize = await inputFile.length();
        return VideoCompressionResult(
          success: true,
          compressedFile: inputFile,
          durationSeconds: duration,
          fileSizeBytes: originalSize,
          thumbnailBytes: thumbBytes,
        );
      }
    } catch (e) {
      debugPrint("Video compression error: $e");
      final originalSize = inputFile.existsSync() ? inputFile.lengthSync() : 0;
      return VideoCompressionResult(
        success: true,
        compressedFile: inputFile,
        durationSeconds: 0,
        fileSizeBytes: originalSize,
      );
    }
  }
}

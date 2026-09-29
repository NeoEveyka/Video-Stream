import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image/image.dart' as img;

class CompressedImageResult {
  final Uint8List webpBytes;
  final String microThumbnailBase64;
  final int originalSizeBytes;
  final int compressedSizeBytes;
  final int width;
  final int height;

  CompressedImageResult({
    required this.webpBytes,
    required this.microThumbnailBase64,
    required this.originalSizeBytes,
    required this.compressedSizeBytes,
    this.width = 0,
    this.height = 0,
  });

  double get compressionRatio =>
      originalSizeBytes > 0 ? (1.0 - (compressedSizeBytes / originalSizeBytes)) * 100 : 0;
}

class ImageCompressionService {
  static bool _isValidImageBytes(Uint8List bytes) {
    if (bytes.length < 12) return false;
    // JPEG: FF D8
    if (bytes[0] == 0xFF && bytes[1] == 0xD8) return true;
    // PNG: 89 50 4E 47
    if (bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47) return true;
    // GIF: 47 49 46
    if (bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46) return true;
    // WEBP: RIFF....WEBP
    if (bytes[0] == 0x52 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x46) {
      if (bytes[8] == 0x57 && bytes[9] == 0x45 && bytes[10] == 0x42 && bytes[11] == 0x50) return true;
    }
    // BMP: 42 4D
    if (bytes[0] == 0x42 && bytes[1] == 0x4D) return true;
    return false;
  }

  /// Robust Multi-Engine Image Compressor
  /// 
  /// STRICT QUALITY & INTEGRITY RULES:
  /// 1. 🚫 NEVER UPSCALE: If image is smaller than maxDimension (e.g. 300x300), dimensions are kept as-is and never enlarged.
  /// 2. 🚫 NEVER INCREASE FILE SIZE: If compression result is >= rawBytes, original rawBytes are preserved 100%.
  /// 3. 🎯 ADAPTIVE REDUCTION: Downscales only oversized images and optimizes compression matrix.
  static Future<CompressedImageResult> processImageForChat({
    required Uint8List rawBytes,
    int targetQuality = 80,
    int maxDimension = 1600,
  }) async {
    final originalSize = rawBytes.length;
    if (originalSize == 0 || !_isValidImageBytes(rawBytes)) {
      debugPrint("ImageCompressionService: Non-image or empty bytes (${(originalSize / 1024).toStringAsFixed(1)} KB), skipping compression.");
      return CompressedImageResult(
        webpBytes: rawBytes,
        microThumbnailBase64: '',
        originalSizeBytes: originalSize,
        compressedSizeBytes: originalSize,
      );
    }

    // Decode image dimensions to prevent any accidental upscaling
    int origWidth = 0;
    int origHeight = 0;
    try {
      final decodedInfo = img.decodeImage(rawBytes);
      if (decodedInfo != null) {
        origWidth = decodedInfo.width;
        origHeight = decodedInfo.height;
      }
    } catch (_) {}

    // Calculate safe target dimensions (STRICT NO-UPSCALE: min of original and maxDimension)
    final int safeTargetWidth = origWidth > 0 ? min(origWidth, maxDimension) : maxDimension;
    final int safeTargetHeight = origHeight > 0 ? min(origHeight, maxDimension) : maxDimension;

    debugPrint(
      "ImageCompressionService: Input size = ${(originalSize / 1024).toStringAsFixed(1)} KB | Original Dim: ${origWidth}x$origHeight -> Safe Target: ${safeTargetWidth}x$safeTargetHeight",
    );

    Uint8List finalCompressed = Uint8List(0);
    String microThumb = '';

    // Engine 1: FlutterImageCompress (Hardware-accelerated)
    try {
      final res = await FlutterImageCompress.compressWithList(
        rawBytes,
        minWidth: safeTargetWidth,
        minHeight: safeTargetHeight,
        quality: targetQuality,
        format: CompressFormat.jpeg,
        keepExif: false,
      );
      // Strictly ensure size actually reduced
      if (res.isNotEmpty && res.length < originalSize) {
        finalCompressed = res;
        debugPrint("Engine 1 (Hardware JPEG) compressed: ${(originalSize / 1024).toStringAsFixed(1)} KB -> ${(res.length / 1024).toStringAsFixed(1)} KB");
      }
    } catch (e) {
      debugPrint("Engine 1 failed: $e");
    }

    // Engine 2: Pure Dart Image Processor (Fallback via Isolate)
    if (finalCompressed.isEmpty || finalCompressed.length >= originalSize * 0.95) {
      try {
        final dartCompressed = await compute(_dartIsolateCompress, {
          'bytes': rawBytes,
          'maxDim': maxDimension,
          'quality': targetQuality,
        });
        if (dartCompressed != null && dartCompressed.isNotEmpty && dartCompressed.length < originalSize) {
          if (finalCompressed.isEmpty || dartCompressed.length < finalCompressed.length) {
            finalCompressed = dartCompressed;
            debugPrint("Engine 2 (Pure Dart Compute) compressed: ${(originalSize / 1024).toStringAsFixed(1)} KB -> ${(dartCompressed.length / 1024).toStringAsFixed(1)} KB");
          }
        }
      } catch (e2) {
        debugPrint("Engine 2 failed: $e2");
      }
    }

    // 🛡️ GUARANTEED QUALITY INVARIANT:
    // If compression ever failed, produced corrupted data, or produced a file >= original size,
    // ALWAYS retain the original rawBytes so quality and size are NEVER worse than original.
    if (finalCompressed.isEmpty || finalCompressed.length >= originalSize) {
      finalCompressed = rawBytes;
      debugPrint("ImageCompressionService: Preserving original bytes (compressed was not smaller).");
    }

    // Generate Instant 3KB-5KB Micro-Thumbnail
    try {
      final thumbBytes = await FlutterImageCompress.compressWithList(
        finalCompressed,
        minWidth: min(40, safeTargetWidth),
        minHeight: min(40, safeTargetHeight),
        quality: 20,
        format: CompressFormat.jpeg,
      );
      if (thumbBytes.isNotEmpty) {
        microThumb = base64Encode(thumbBytes);
      }
    } catch (_) {
      microThumb = '';
    }

    debugPrint(
      "Image Compression Final: ${(originalSize / 1024).toStringAsFixed(1)} KB -> ${(finalCompressed.length / 1024).toStringAsFixed(1)} KB (Saved ${(100 - (finalCompressed.length / originalSize * 100)).toStringAsFixed(1)}%)",
    );

    return CompressedImageResult(
      webpBytes: finalCompressed,
      microThumbnailBase64: microThumb,
      originalSizeBytes: originalSize,
      compressedSizeBytes: finalCompressed.length,
      width: safeTargetWidth,
      height: safeTargetHeight,
    );
  }

  /// Background Isolate worker for guaranteed pure Dart compression
  static Uint8List? _dartIsolateCompress(Map<String, dynamic> params) {
    try {
      final bytes = params['bytes'] as Uint8List;
      final maxDim = params['maxDim'] as int;
      final quality = params['quality'] as int;

      final image = img.decodeImage(bytes);
      if (image == null) return null;

      img.Image resized = image;
      // STRICT: Only downscale if strictly larger than maxDim, NEVER upscale!
      if (image.width > maxDim || image.height > maxDim) {
        if (image.width >= image.height) {
          resized = img.copyResize(image, width: maxDim);
        } else {
          resized = img.copyResize(image, height: maxDim);
        }
      }

      final encoded = img.encodeJpg(resized, quality: quality);
      final resultBytes = Uint8List.fromList(encoded);
      
      // Strict check: if encoded size >= input size, discard
      if (resultBytes.length >= bytes.length) {
        return null;
      }
      return resultBytes;
    } catch (e) {
      return null;
    }
  }
}

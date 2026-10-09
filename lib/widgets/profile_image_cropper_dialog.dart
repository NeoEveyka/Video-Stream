import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image/image.dart' as img;
import '../utils/constants.dart';
import '../services/image_compression_service.dart';

/// Shows an interactive 1:1 Aspect Ratio Cropper Dialog for Profile Avatars
Future<Uint8List?> showProfileImageCropperDialog({
  required BuildContext context,
  required Uint8List rawImageBytes,
}) async {
  return showDialog<Uint8List>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => ProfileImageCropperDialog(rawBytes: rawImageBytes),
  );
}

class ProfileImageCropperDialog extends StatefulWidget {
  final Uint8List rawBytes;

  const ProfileImageCropperDialog({
    super.key,
    required this.rawBytes,
  });

  @override
  State<ProfileImageCropperDialog> createState() => _ProfileImageCropperDialogState();
}

class _ProfileImageCropperDialogState extends State<ProfileImageCropperDialog> {
  final GlobalKey _cropKey = GlobalKey();
  final TransformationController _transformController = TransformationController();
  
  late Uint8List _currentBytes;
  int _rotationAngle = 0; // 0, 90, 180, 270
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _currentBytes = widget.rawBytes;
  }

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _rotateImage() {
    setState(() {
      _rotationAngle = (_rotationAngle + 90) % 360;
      _transformController.value = Matrix4.identity();
    });
  }

  void _resetTransform() {
    setState(() {
      _rotationAngle = 0;
      _transformController.value = Matrix4.identity();
    });
  }

  Future<void> _cropAndFinish() async {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);

    try {
      // 1. Capture WYSIWYG crop from RepaintBoundary
      final boundary = _cropKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        throw Exception("Render boundary not ready");
      }

      // High quality pixel capture
      final ui.Image image = await boundary.toImage(pixelRatio: 2.5);
      final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      
      if (byteData == null) {
        throw Exception("Failed to encode cropped image");
      }

      final pngBytes = byteData.buffer.asUint8List();

      // 2. Compress cropped 1:1 image to WebP/JPEG (Max 512x512, High Quality)
      final compressed = await ImageCompressionService.processImageForChat(
        rawBytes: pngBytes,
        targetQuality: 88,
        maxDimension: 512,
      );

      if (mounted) {
        Navigator.pop(context, compressed.webpBytes);
      }
    } catch (e) {
      debugPrint("Crop error: $e, using fallback pure-Dart crop");
      // Fallback: Pure Dart 1:1 Center Crop
      try {
        final decoded = img.decodeImage(_currentBytes);
        if (decoded != null) {
          final minSide = min(decoded.width, decoded.height);
          final x = (decoded.width - minSide) ~/ 2;
          final y = (decoded.height - minSide) ~/ 2;
          final cropped = img.copyCrop(decoded, x: x, y: y, width: minSide, height: minSide);
          final resized = img.copyResize(cropped, width: 512, height: 512);
          final jpgBytes = Uint8List.fromList(img.encodeJpg(resized, quality: 85));
          if (mounted) {
            Navigator.pop(context, jpgBytes);
            return;
          }
        }
      } catch (fallbackErr) {
        debugPrint("Fallback crop error: $fallbackErr");
      }

      if (mounted) {
        Navigator.pop(context, widget.rawBytes);
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final double cropBoxSize = min(min(size.width - 48, size.height - 320), 340.0);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.glassBorder, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.6),
              blurRadius: 30,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 16, 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      gradient: AppColors.primaryGradient,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.crop_rotate_rounded, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Crop Profile Photo (1:1)",
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          "Pinch to zoom & drag to position",
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: AppColors.textMuted, size: 22),
                    onPressed: _isProcessing ? null : () => Navigator.pop(context, null),
                  ),
                ],
              ),
            ),

            const Divider(height: 1, color: Colors.white10),

            // 1:1 Interactive Crop Box Area
            Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: Container(
                  width: cropBoxSize,
                  height: cropBoxSize,
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.5), width: 1.5),
                  ),
                  clipBehavior: Clip.hardEdge,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Interactive Image View with RepaintBoundary
                      RepaintBoundary(
                        key: _cropKey,
                        child: Container(
                          width: cropBoxSize,
                          height: cropBoxSize,
                          color: Colors.black,
                          child: InteractiveViewer(
                            transformationController: _transformController,
                            minScale: 0.8,
                            maxScale: 4.0,
                            panEnabled: true,
                            scaleEnabled: true,
                            clipBehavior: Clip.hardEdge,
                            child: Center(
                              child: RotatedBox(
                                quarterTurns: _rotationAngle ~/ 90,
                                child: Image.memory(
                                  _currentBytes,
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Circular & Grid Overlay Mask (Non-interactive visual helper)
                      IgnorePointer(
                        child: CustomPaint(
                          size: Size(cropBoxSize, cropBoxSize),
                          painter: _CropOverlayPainter(
                            primaryColor: AppColors.primaryLight,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Controls: Rotate, Zoom, Reset
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Rotate Button
                  OutlinedButton.icon(
                    onPressed: _isProcessing ? null : _rotateImage,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      side: BorderSide(color: AppColors.glassBorder),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    icon: const Icon(Icons.rotate_90_degrees_cw_rounded, size: 16),
                    label: const Text("Rotate 90°", style: TextStyle(fontSize: 12)),
                  ),

                  // Reset Button
                  TextButton.icon(
                    onPressed: _isProcessing ? null : _resetTransform,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.textMuted,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text("Reset", style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Bottom Actions: Cancel & Set Profile Photo
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: OutlinedButton(
                        onPressed: _isProcessing ? null : () => Navigator.pop(context, null),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textMuted,
                          side: BorderSide(color: AppColors.glassBorder),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text("Cancel", style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 44,
                      child: ElevatedButton(
                        onPressed: _isProcessing ? null : _cropAndFinish,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 3,
                        ),
                        child: _isProcessing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.check_rounded, size: 18),
                                  SizedBox(width: 6),
                                  Text(
                                    "Save & Apply",
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Custom Painter to draw circular avatar mask guideline and subtle 1:1 grid
class _CropOverlayPainter extends CustomPainter {
  final Color primaryColor;

  _CropOverlayPainter({required this.primaryColor});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    // 1. Darken outer area outside the circle slightly to guide avatar focus
    final path = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addOval(Rect.fromCircle(center: center, radius: radius - 2))
      ..fillType = PathFillType.evenOdd;

    final dimPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, dimPaint);

    // 2. Circular Guide Line
    final circlePaint = Paint()
      ..color = primaryColor.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    canvas.drawCircle(center, radius - 2, circlePaint);

    // 3. Grid Lines (Rule of thirds)
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.15)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;

    final thirdW = size.width / 3;
    final thirdH = size.height / 3;

    canvas.drawLine(Offset(thirdW, 0), Offset(thirdW, size.height), gridPaint);
    canvas.drawLine(Offset(thirdW * 2, 0), Offset(thirdW * 2, size.height), gridPaint);
    canvas.drawLine(Offset(0, thirdH), Offset(size.width, thirdH), gridPaint);
    canvas.drawLine(Offset(0, thirdH * 2), Offset(size.width, thirdH * 2), gridPaint);

    // 4. Corner Guide Accents
    final cornerPaint = Paint()
      ..color = primaryColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;

    const cornerLen = 16.0;

    // Top-Left
    canvas.drawLine(const Offset(2, 2), const Offset(2 + cornerLen, 2), cornerPaint);
    canvas.drawLine(const Offset(2, 2), const Offset(2, 2 + cornerLen), cornerPaint);

    // Top-Right
    canvas.drawLine(Offset(size.width - 2, 2), Offset(size.width - 2 - cornerLen, 2), cornerPaint);
    canvas.drawLine(Offset(size.width - 2, 2), Offset(size.width - 2, 2 + cornerLen), cornerPaint);

    // Bottom-Left
    canvas.drawLine(Offset(2, size.height - 2), Offset(2 + cornerLen, size.height - 2), cornerPaint);
    canvas.drawLine(Offset(2, size.height - 2), Offset(2, size.height - 2 - cornerLen), cornerPaint);

    // Bottom-Right
    canvas.drawLine(Offset(size.width - 2, size.height - 2), Offset(size.width - 2 - cornerLen, size.height - 2), cornerPaint);
    canvas.drawLine(Offset(size.width - 2, size.height - 2), Offset(size.width - 2, size.height - 2 - cornerLen), cornerPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

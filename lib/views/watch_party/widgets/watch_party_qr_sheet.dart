import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../../utils/constants.dart';

/// Shows Watch Party QR Code Scan / Upload / PIN sheet
void showWatchPartyQrSheet(
  BuildContext context, {
  Function(String code)? onCodeScanned,
}) {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => _WatchPartyQrSheet(onCodeScanned: onCodeScanned),
  );
}

class _WatchPartyQrSheet extends StatefulWidget {
  final Function(String code)? onCodeScanned;

  const _WatchPartyQrSheet({this.onCodeScanned});

  @override
  State<_WatchPartyQrSheet> createState() => _WatchPartyQrSheetState();
}

class _WatchPartyQrSheetState extends State<_WatchPartyQrSheet>
    with TickerProviderStateMixin {
  int _selectedTab = 0; // 0 = Scan QR, 1 = Enter PIN
  final TextEditingController _pinController = TextEditingController();
  final FocusNode _pinFocusNode = FocusNode();
  MobileScannerController? _scannerController;

  bool _isConnecting = false;
  bool _hasScanned = false;
  bool _isTorchOn = false;
  CameraFacing _cameraFacing = CameraFacing.back;
  late AnimationController _laserAnimController;
  late Animation<double> _laserAnimation;

  bool get isCameraSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS);

  @override
  void initState() {
    super.initState();

    _pinController.addListener(() {
      if (mounted) setState(() {});
    });

    _laserAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _laserAnimation = Tween<double>(begin: 0.1, end: 0.9).animate(
      CurvedAnimation(parent: _laserAnimController, curve: Curves.easeInOut),
    );

    if (isCameraSupported) {
      _startCamera();
    }
  }

  void _startCamera() {
    if (!isCameraSupported) return;
    try {
      _hasScanned = false;
      _scannerController ??= MobileScannerController(
        autoStart: true,
        detectionSpeed: DetectionSpeed.normal,
        facing: CameraFacing.back,
        torchEnabled: false,
      );
      _laserAnimController.repeat(reverse: true);
    } catch (e) {
      debugPrint("Watch Party Scanner setup note: $e");
    }
  }

  void _stopCamera() {
    try {
      _laserAnimController.stop();
      _scannerController?.stop();
    } catch (_) {}
  }

  @override
  void dispose() {
    _laserAnimController.dispose();
    try {
      _scannerController?.dispose();
    } catch (_) {}
    _pinFocusNode.dispose();
    _pinController.dispose();
    super.dispose();
  }

  String _extractPartyCode(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';

    // 1. JSON payload
    if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
      try {
        final data = jsonDecode(trimmed) as Map<String, dynamic>;
        final code = data['code']?.toString() ?? data['roomCode']?.toString();
        if (code != null && code.isNotEmpty) {
          return code.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').trim();
        }
      } catch (_) {}
    }

    // 2. Query param ?code=... or fragment #/room?code=...
    try {
      final uri = Uri.parse(trimmed);
      final codeParam = uri.queryParameters['code'];
      if (codeParam != null && codeParam.isNotEmpty) {
        return codeParam.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').trim();
      }
      if (uri.fragment.contains('code=')) {
        final match = RegExp(r'code=([a-zA-Z0-9]+)').firstMatch(uri.fragment);
        if (match != null) return match.group(1)!;
      }
      for (final segment in uri.pathSegments) {
        final cleanSeg = segment.replaceAll('#', '').trim();
        if (RegExp(r'^\d{6}$').hasMatch(cleanSeg)) {
          return cleanSeg;
        }
      }
    } catch (_) {}

    // 3. Regex match for code=123456 or pin=123456
    final match = RegExp(r'(?:code|pin|room)=([a-zA-Z0-9]{4,10})', caseSensitive: false).firstMatch(trimmed);
    if (match != null) {
      return match.group(1)!;
    }

    // 4. Exactly 6 digits anywhere in text
    final sixMatch = RegExp(r'\b(\d{6})\b').firstMatch(trimmed);
    if (sixMatch != null) {
      return sixMatch.group(1)!;
    }

    // 5. Clean alphanumeric fallback
    return trimmed.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').trim();
  }

  void _submitCode(String code) {
    final clean = _extractPartyCode(code);
    if (clean.isNotEmpty) {
      _stopCamera();
      Navigator.of(context).pop();
      widget.onCodeScanned?.call(clean);
    }
  }

  void _onBarcodeDetected(BarcodeCapture capture) {
    if (_hasScanned || _isConnecting) return;

    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw != null && raw.isNotEmpty) {
        final parsed = _extractPartyCode(raw);
        if (parsed.isNotEmpty) {
          _hasScanned = true;
          HapticFeedback.heavyImpact();
          _submitCode(parsed);
          break;
        }
      }
    }
  }

  /// 🖼️ Pick a QR code image from gallery and auto-connect to Watch Party
  Future<void> _pickAndScanQrImage() async {
    try {
      final picker = ImagePicker();
      final XFile? image = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        maxHeight: 2048,
      );
      if (image == null) return;

      setState(() => _isConnecting = true);

      _scannerController ??= MobileScannerController(
        autoStart: true,
        detectionSpeed: DetectionSpeed.normal,
      );

      final BarcodeCapture? capture = await _scannerController!.analyzeImage(
        image.path,
      );

      if (!mounted) return;

      String? targetFound;
      if (capture != null && capture.barcodes.isNotEmpty) {
        for (final barcode in capture.barcodes) {
          final raw = barcode.rawValue;
          if (raw != null && raw.isNotEmpty) {
            final parsed = _extractPartyCode(raw);
            if (parsed.isNotEmpty) {
              targetFound = parsed;
              break;
            }
          }
        }
      }

      if (targetFound != null) {
        setState(() => _isConnecting = false);
        HapticFeedback.heavyImpact();
        _submitCode(targetFound);
        return;
      }

      setState(() => _isConnecting = false);
      HapticFeedback.vibrate();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.errorRed,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          margin: const EdgeInsets.all(16),
          content: const Row(
            children: [
              Icon(
                Icons.qr_code_scanner_rounded,
                color: Colors.white,
                size: 20,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  "No valid Watch Party QR code found in selected image. Please try another image.",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isConnecting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.errorRed,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          margin: const EdgeInsets.all(16),
          content: Text(
            "Failed to read image: $e",
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
        ),
      );
    }
  }

  void _switchToPinTab() {
    setState(() {
      _selectedTab = 1;
    });
    _stopCamera();
    Future.delayed(const Duration(milliseconds: 100), () {
      if (mounted) {
        FocusScope.of(context).requestFocus(_pinFocusNode);
      }
    });
  }

  void _switchToScanTab() {
    FocusScope.of(context).unfocus();
    setState(() {
      _selectedTab = 0;
    });
    if (isCameraSupported) {
      _startCamera();
    }
  }

  @override
  Widget build(BuildContext context) {
    final keyboardHeight = MediaQuery.of(context).viewInsets.bottom;
    final primaryColor = AppColors.primary;

    return AnimatedPadding(
      padding: EdgeInsets.only(bottom: keyboardHeight),
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOutCubic,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(top: BorderSide(color: AppColors.glassBorder)),
          boxShadow: [
            BoxShadow(
              color: AppColors.shadowColor,
              blurRadius: 30,
              offset: const Offset(0, -10),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                // Drag Handle
                Center(
                  child: Container(
                    width: 44,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: AppColors.textMuted.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Header with dynamic highlight
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: primaryColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: primaryColor.withValues(alpha: 0.3)),
                        ),
                        child: Icon(
                          _selectedTab == 0
                              ? Icons.qr_code_scanner_rounded
                              : Icons.pin_rounded,
                          color: primaryColor,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _selectedTab == 0
                                  ? "Scan Watch Party QR"
                                  : "Enter 6-Digit PIN",
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                letterSpacing: -0.3,
                              ),
                            ),
                            Text(
                              _selectedTab == 0
                                  ? "Point camera at party QR or upload screenshot"
                                  : "Type the 6-digit PIN shared by the party host",
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(
                          Icons.close_rounded,
                          color: AppColors.textSecondary,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Mode Selector Tabs (Scan QR vs Enter PIN)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceLight,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.glassBorder),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: _switchToScanTab,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              decoration: BoxDecoration(
                                color: _selectedTab == 0 ? primaryColor : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: _selectedTab == 0
                                    ? [
                                        BoxShadow(
                                          color: primaryColor.withValues(alpha: 0.3),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.qr_code_scanner_rounded,
                                    size: 16,
                                    color: _selectedTab == 0 ? Colors.white : AppColors.textSecondary,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    "Scan QR Code",
                                    style: GoogleFonts.outfit(
                                      fontSize: 13,
                                      fontWeight: _selectedTab == 0 ? FontWeight.bold : FontWeight.w600,
                                      color: _selectedTab == 0 ? Colors.white : AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: GestureDetector(
                            onTap: _switchToPinTab,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              decoration: BoxDecoration(
                                color: _selectedTab == 1 ? primaryColor : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: _selectedTab == 1
                                    ? [
                                        BoxShadow(
                                          color: primaryColor.withValues(alpha: 0.3),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.pin_rounded,
                                    size: 16,
                                    color: _selectedTab == 1 ? Colors.white : AppColors.textSecondary,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    "Enter PIN",
                                    style: GoogleFonts.outfit(
                                      fontSize: 13,
                                      fontWeight: _selectedTab == 1 ? FontWeight.bold : FontWeight.w600,
                                      color: _selectedTab == 1 ? Colors.white : AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // View Body: Either Scanner or Dedicated PIN Input
                if (_selectedTab == 0)
                  _buildCameraScannerView(primaryColor)
                else
                  _buildDedicatedPinInputView(primaryColor),

                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 📷 Tab 0: Camera Viewfinder with controls
  Widget _buildCameraScannerView(Color primaryColor) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: SizedBox(
              height: 280,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (isCameraSupported)
                    MobileScanner(
                      controller: _scannerController,
                      onDetect: _onBarcodeDetected,
                      errorBuilder: (context, error) {
                        return Container(
                          color: const Color(0xFF1E293B),
                          padding: const EdgeInsets.all(24),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.videocam_off_rounded,
                                  color: Colors.amberAccent,
                                  size: 40,
                                ),
                                const SizedBox(height: 10),
                                const Text(
                                  "Camera Unavailable",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  "Please allow camera access, upload a QR screenshot, or enter the 6-digit PIN.",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11.5,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: primaryColor,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 9,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  onPressed: _isConnecting
                                      ? null
                                      : _pickAndScanQrImage,
                                  icon: const Icon(
                                    Icons.photo_library_rounded,
                                    size: 16,
                                  ),
                                  label: const Text(
                                    "Upload QR Image",
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    )
                  else
                    Container(
                      color: const Color(0xFF1E293B),
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: primaryColor.withValues(alpha: 0.2),
                              ),
                              child: Icon(
                                Icons.desktop_windows_rounded,
                                color: primaryColor,
                                size: 36,
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              "Desktop / PC Mode",
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              "Upload a party QR screenshot from files or switch to the PIN tab.",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryColor,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 9,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: _isConnecting
                                  ? null
                                  : _pickAndScanQrImage,
                              icon: const Icon(
                                Icons.photo_library_rounded,
                                size: 16,
                              ),
                              label: const Text(
                                "Upload QR Screenshot",
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Cutout overlay
                  if (isCameraSupported)
                    CustomPaint(
                      painter: _WatchPartyScannerOverlayPainter(accentColor: primaryColor),
                    ),

                  // Laser line
                  if (isCameraSupported)
                    AnimatedBuilder(
                      animation: _laserAnimation,
                      builder: (context, child) {
                        return LayoutBuilder(
                          builder: (context, constraints) {
                            final scanSize = (constraints.maxWidth * 0.72)
                                .clamp(140.0, (constraints.maxHeight * 0.82).clamp(140.0, 260.0));
                            final topOffset = ((constraints.maxHeight - scanSize) / 2.2)
                                .clamp(0.0, constraints.maxHeight - scanSize);
                            final leftOffset = (constraints.maxWidth - scanSize) / 2;

                            return Positioned(
                              top: topOffset + (scanSize * _laserAnimation.value),
                              left: leftOffset + 12,
                              right: leftOffset + 12,
                              child: Container(
                                height: 2.5,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Colors.transparent,
                                      primaryColor,
                                      Colors.transparent,
                                    ],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: primaryColor.withValues(alpha: 0.8),
                                      blurRadius: 10,
                                      spreadRadius: 1.5,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),

                  // Camera controls (top right: Gallery, Flash, Flip)
                  if (isCameraSupported)
                    Positioned(
                      top: 12,
                      right: 12,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton.filledTonal(
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.black54,
                              foregroundColor: Colors.white,
                            ),
                            tooltip: "Upload from Gallery",
                            onPressed: _isConnecting ? null : _pickAndScanQrImage,
                            icon: const Icon(
                              Icons.photo_library_rounded,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton.filledTonal(
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.black54,
                              foregroundColor: _isTorchOn
                                  ? const Color(0xFFFBBF24)
                                  : Colors.white,
                            ),
                            onPressed: () async {
                              await _scannerController?.toggleTorch();
                              setState(() => _isTorchOn = !_isTorchOn);
                            },
                            icon: Icon(
                              _isTorchOn
                                  ? Icons.flash_on_rounded
                                  : Icons.flash_off_rounded,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton.filledTonal(
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.black54,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () async {
                              await _scannerController?.switchCamera();
                              setState(() {
                                _cameraFacing = _cameraFacing == CameraFacing.back
                                    ? CameraFacing.front
                                    : CameraFacing.back;
                              });
                            },
                            icon: const Icon(
                              Icons.flip_camera_ios_rounded,
                              size: 18,
                            ),
                          ),
                        ],
                      ),
                    ),

                  // Loading overlay
                  if (_isConnecting)
                    Container(
                      color: Colors.black87,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(
                              valueColor: AlwaysStoppedAnimation<Color>(primaryColor),
                              strokeWidth: 3,
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              "Joining Watch Party...",
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Quick button to switch to PIN entry
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: InkWell(
            onTap: _switchToPinTab,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.surfaceLight,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: Row(
                children: [
                  Icon(Icons.pin_rounded, color: primaryColor, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "Have a 6-digit PIN? Enter it here",
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: AppColors.textMuted, size: 20),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 🔢 Tab 1: Dedicated 6-Digit PIN Display & Numpad Entry (Never hidden by keyboard)
  Widget _buildDedicatedPinInputView(Color primaryColor) {
    final currentText = _pinController.text;
    final isComplete = currentText.length == 6;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 6),
          // 6 PIN DIGIT BOXES with Real Full-Size TextField Overlay
          SizedBox(
            height: 58,
            child: Stack(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: List.generate(6, (index) {
                    final hasDigit = index < currentText.length;
                    final isCurrent = index == currentText.length;
                    final digit = hasDigit ? currentText[index] : '';

                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: 48,
                      height: 56,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceLight,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: hasDigit || isCurrent ? primaryColor : AppColors.glassBorder,
                          width: isCurrent ? 2.0 : 1.2,
                        ),
                        boxShadow: isCurrent
                            ? [
                                BoxShadow(
                                  color: primaryColor.withValues(alpha: 0.3),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ]
                            : null,
                      ),
                      child: Text(
                        hasDigit ? digit : (isCurrent ? '|' : '•'),
                        style: GoogleFonts.outfit(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: hasDigit
                              ? AppColors.textPrimary
                              : (isCurrent ? primaryColor : AppColors.textMuted.withValues(alpha: 0.5)),
                        ),
                      ),
                    );
                  }),
                ),

                // Real TextField layered directly over all 6 boxes to guarantee instant keyboard popup
                Positioned.fill(
                  child: TextField(
                    controller: _pinController,
                    focusNode: _pinFocusNode,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    autofocus: true,
                    showCursor: false,
                    enableInteractiveSelection: false,
                    style: const TextStyle(
                      color: Colors.transparent,
                      fontSize: 1,
                      height: 1,
                    ),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      fillColor: Colors.transparent,
                      filled: true,
                      contentPadding: EdgeInsets.zero,
                      counterText: '',
                    ),
                    onChanged: (val) {
                      setState(() {});
                      if (val.trim().length == 6) {
                        _submitCode(val.trim());
                      }
                    },
                    onSubmitted: (val) {
                      if (val.trim().length == 6) {
                        _submitCode(val.trim());
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Quick Action Bar: Paste from clipboard & Clear
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton.icon(
                onPressed: () async {
                  final data = await Clipboard.getData('text/plain');
                  if (data?.text != null && data!.text!.trim().isNotEmpty) {
                    final extracted = _extractPartyCode(data.text!.trim());
                    if (extracted.isNotEmpty) {
                      _pinController.text = extracted.length > 6 ? extracted.substring(0, 6) : extracted;
                    }
                  }
                },
                icon: Icon(Icons.content_paste_rounded, size: 16, color: primaryColor),
                label: Text(
                  "Paste PIN",
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: primaryColor,
                  ),
                ),
              ),
              if (currentText.isNotEmpty) ...[
                const SizedBox(width: 12),
                TextButton.icon(
                  onPressed: () => _pinController.clear(),
                  icon: Icon(Icons.cancel_rounded, size: 16, color: AppColors.textMuted),
                  label: Text(
                    "Clear",
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),

          // Big Glowing Join Party Button
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: isComplete && !_isConnecting
                  ? () => _submitCode(_pinController.text.trim())
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                disabledBackgroundColor: primaryColor.withValues(alpha: 0.35),
                disabledForegroundColor: Colors.white.withValues(alpha: 0.5),
                elevation: isComplete ? 3 : 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              ),
              child: _isConnecting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          "Join Party Room",
                          style: GoogleFonts.outfit(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.arrow_forward_rounded, size: 18),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Custom Viewfinder Overlay Painter with dynamic highlight color
class _WatchPartyScannerOverlayPainter extends CustomPainter {
  final Color accentColor;

  _WatchPartyScannerOverlayPainter({required this.accentColor});

  @override
  void paint(Canvas canvas, Size size) {
    final scanSize = (size.width * 0.72).clamp(
      140.0,
      (size.height * 0.82).clamp(140.0, 260.0),
    );
    final left = (size.width - scanSize) / 2;
    final top = ((size.height - scanSize) / 2.2).clamp(
      0.0,
      size.height - scanSize,
    );
    final rect = Rect.fromLTWH(left, top, scanSize, scanSize);

    // Subtle reticle border around scanning area (NO dark background fill to avoid Android texture alpha corruption)
    final framePaint = Paint()
      ..color = accentColor.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(20)), framePaint);

    // Corner Accents using dynamic highlight
    final cornerPaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    const cornerLength = 22.0;

    // Top-Left
    canvas.drawLine(
      Offset(left, top + cornerLength),
      Offset(left, top),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(left, top),
      Offset(left + cornerLength, top),
      cornerPaint,
    );

    // Top-Right
    canvas.drawLine(
      Offset(left + scanSize - cornerLength, top),
      Offset(left + scanSize, top),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(left + scanSize, top),
      Offset(left + scanSize, top + cornerLength),
      cornerPaint,
    );

    // Bottom-Left
    canvas.drawLine(
      Offset(left, top + scanSize - cornerLength),
      Offset(left, top + scanSize),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(left, top + scanSize),
      Offset(left + cornerLength, top + scanSize),
      cornerPaint,
    );

    // Bottom-Right
    canvas.drawLine(
      Offset(left + scanSize - cornerLength, top + scanSize),
      Offset(left + scanSize, top + scanSize),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(left + scanSize, top + scanSize),
      Offset(left + scanSize, top + scanSize - cornerLength),
      cornerPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _WatchPartyScannerOverlayPainter oldDelegate) =>
      oldDelegate.accentColor != accentColor;
}

import 'dart:convert';
import 'dart:io' show Platform;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import '../../../models/user_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/direct_chat_provider.dart';
import '../../../services/deep_link_service.dart';
import '../../../services/direct_chat_service.dart';
import '../../../utils/constants.dart';
import '../direct_chat_screen.dart';

class ChatQrConnectSheet extends StatefulWidget {
  final int initialTabIndex; // 0: My QR, 1: Scan QR
  final UserModel? targetUser;
  final String? targetConnectCode;
  final String? targetUsername;

  const ChatQrConnectSheet({
    super.key,
    this.initialTabIndex = 0,
    this.targetUser,
    this.targetConnectCode,
    this.targetUsername,
  });

  static Future<void> show(
    BuildContext context, {
    int initialTabIndex = 0,
    UserModel? targetUser,
    String? targetConnectCode,
    String? targetUsername,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ChatQrConnectSheet(
        initialTabIndex: initialTabIndex,
        targetUser: targetUser,
        targetConnectCode: targetConnectCode,
        targetUsername: targetUsername,
      ),
    );
  }

  @override
  State<ChatQrConnectSheet> createState() => _ChatQrConnectSheetState();
}

class _ChatQrConnectSheetState extends State<ChatQrConnectSheet>
    with TickerProviderStateMixin {
  TabController? _tabController;
  final TextEditingController _manualPinController = TextEditingController();
  final FocusNode _pinFocusNode = FocusNode();
  MobileScannerController? _scannerController;

  String? _targetCode;
  bool _isConnecting = false;
  bool _hasScanned = false;
  bool _isTorchOn = false;
  bool _isScannerActive = false;
  bool _isPinInputMode = false;
  CameraFacing _cameraFacing = CameraFacing.back;
  late AnimationController _laserAnimController;
  late Animation<double> _laserAnimation;

  void _onPinChanged() {
    if (mounted) setState(() {});
  }

  bool get isCameraSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS);

  bool get _isViewingOtherUser => widget.targetUser != null;

  @override
  void initState() {
    super.initState();

    _manualPinController.addListener(_onPinChanged);
    _pinFocusNode.addListener(_onPinChanged);

    // Fast deterministic fallback derived from UID hash so code is immediately available
    if (widget.targetUser != null) {
      if (widget.targetConnectCode != null && widget.targetConnectCode!.isNotEmpty) {
        _targetCode = widget.targetConnectCode;
      } else {
        final hash = widget.targetUser!.uid.hashCode.abs();
        _targetCode = (100000 + (hash % 900000)).toString();
        // Fetch or register official code on Cloudflare / Relay
        DirectChatService.instance
            .getOrGenerateUserConnectCode(widget.targetUser!)
            .then((code) {
          if (mounted && code.isNotEmpty && code != _targetCode) {
            setState(() {
              _targetCode = code;
            });
          }
        });
      }
    }

    _isScannerActive = !_isViewingOtherUser && widget.initialTabIndex == 1;

    if (!_isViewingOtherUser) {
      _tabController = TabController(
        length: 2,
        vsync: this,
        initialIndex: widget.initialTabIndex,
      );
      _tabController?.addListener(_handleTabChange);
    }

    _laserAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );

    _laserAnimation = Tween<double>(begin: 0.1, end: 0.9).animate(
      CurvedAnimation(parent: _laserAnimController, curve: Curves.easeInOut),
    );

    if (_isScannerActive && isCameraSupported) {
      // Delay camera init slightly after modal slide-in transition finishes for ultra-smooth 60fps
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted && _tabController?.index == 1) {
          _startCamera();
        }
      });
    }
  }

  void _handleTabChange() {
    if (!mounted || _tabController == null) return;
    if (_tabController!.index == 1) {
      if (!_isScannerActive) {
        setState(() {
          _isScannerActive = true;
        });
        if (isCameraSupported) {
          _startCamera();
        }
      }
    } else {
      if (_isScannerActive) {
        _stopCamera();
        setState(() {
          _isScannerActive = false;
        });
      }
    }
  }

  void _startCamera() async {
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
      // Wait if controller is not already started
      try {
        await _scannerController?.start();
      } catch (e) {
        debugPrint("Scanner controller start note: $e");
      }
    } catch (e) {
      debugPrint("Scanner setup note: $e");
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
    _manualPinController.removeListener(_onPinChanged);
    _pinFocusNode.removeListener(_onPinChanged);
    _pinFocusNode.dispose();
    _tabController?.removeListener(_handleTabChange);
    _laserAnimController.dispose();
    try {
      _scannerController?.dispose();
    } catch (_) {}
    _tabController?.dispose();
    _manualPinController.dispose();
    super.dispose();
  }

  void _copyToClipboard(String text, String message) {
    HapticFeedback.lightImpact();
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF1E293B),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        margin: const EdgeInsets.all(16),
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String _generateQrPayload(UserModel user, String connectCode) {
    return DeepLinkService.createConnectUrl(
      connectCode: connectCode,
      uid: user.uid,
      displayName: user.displayName,
      photoUrl: user.photoUrl,
    );
  }

  String _extractCodeOrUid(String rawValue) {
    final trimmed = rawValue.trim();
    if (trimmed.isEmpty) return '';

    // 1. Check URI schemes (https, cnevoz, linkstream, heyev)
    if (trimmed.contains('://') ||
        trimmed.contains('/connect') ||
        trimmed.contains('/c')) {
      try {
        final uri = Uri.parse(trimmed);
        final code = uri.queryParameters['code'];
        final uid = uri.queryParameters['uid'] ?? uri.queryParameters['userId'];
        if (code != null && code.isNotEmpty) return code;
        if (uid != null && uid.isNotEmpty) return uid;

        if (uri.pathSegments.isNotEmpty &&
            (uri.pathSegments.first == 'c' ||
                uri.pathSegments.first == 'connect')) {
          if (uri.pathSegments.length > 1 && uri.pathSegments[1].isNotEmpty) {
            return uri.pathSegments[1];
          }
        }
        if (uri.fragment.contains('code=')) {
          final match = RegExp(r'code=([a-zA-Z0-9]+)').firstMatch(uri.fragment);
          if (match != null) return match.group(1)!;
        }
        if (uri.fragment.contains('uid=')) {
          final match = RegExp(r'uid=([a-zA-Z0-9_-]+)').firstMatch(uri.fragment);
          if (match != null) return match.group(1)!;
        }
      } catch (_) {}
    }

    // 2. Check JSON payload
    if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
      try {
        final data = jsonDecode(trimmed) as Map<String, dynamic>;
        final code = data['code']?.toString();
        final uid = data['uid']?.toString();
        if (code != null && code.isNotEmpty) return code;
        if (uid != null && uid.isNotEmpty) return uid;
      } catch (_) {}
    }

    // 3. Regex match for 6-digit PIN
    final sixMatch = RegExp(r'\b(\d{6})\b').firstMatch(trimmed);
    if (sixMatch != null) {
      return sixMatch.group(1)!;
    }

    // 4. Plain connect code or UID (clean # or spaces)
    return trimmed.replaceAll('#', '').trim();
  }

  Future<void> _processConnect(String target) async {
    if (target.isEmpty || _isConnecting) return;

    setState(() {
      _isConnecting = true;
    });

    HapticFeedback.mediumImpact();
    final chatProvider = context.read<DirectChatProvider>();
    final conn = await chatProvider.connectWithFriend(target);

    if (!mounted) return;

    setState(() {
      _isConnecting = false;
    });

    if (conn != null) {
      HapticFeedback.heavyImpact();
      Navigator.of(context).pop(); // Close bottom sheet
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => DirectChatScreen(connection: conn),
        ),
      );
    } else {
      HapticFeedback.vibrate();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          margin: const EdgeInsets.all(16),
          content: const Row(
            children: [
              Icon(Icons.error_outline_rounded, color: Colors.white, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  "Could not connect. Please check the code or QR code and try again.",
                  style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
          duration: const Duration(seconds: 3),
        ),
      );
      setState(() {
        _hasScanned = false;
      });
    }
  }

  void _onBarcodeDetected(BarcodeCapture capture) {
    if (_hasScanned || _isConnecting) return;

    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw != null && raw.isNotEmpty) {
        final parsed = _extractCodeOrUid(raw);
        if (parsed.isNotEmpty) {
          _hasScanned = true;
          _processConnect(parsed);
          break;
        }
      }
    }
  }

  /// 🖼️ Pick a QR code image from gallery and auto-connect
  Future<void> _pickAndScanQrImage() async {
    try {
      final picker = ImagePicker();
      final XFile? image = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        maxHeight: 2048,
      );
      if (image == null) return;

      setState(() {
        _isConnecting = true;
      });

      _scannerController ??= MobileScannerController(
        autoStart: false,
        detectionSpeed: DetectionSpeed.normal,
      );

      final BarcodeCapture? capture = await _scannerController!.analyzeImage(image.path);

      if (!mounted) return;

      String? targetFound;
      if (capture != null && capture.barcodes.isNotEmpty) {
        for (final barcode in capture.barcodes) {
          final raw = barcode.rawValue;
          if (raw != null && raw.isNotEmpty) {
            final parsed = _extractCodeOrUid(raw);
            if (parsed.isNotEmpty) {
              targetFound = parsed;
              break;
            }
          }
        }
      }

      if (targetFound != null) {
        setState(() {
          _isConnecting = false;
        });
        _processConnect(targetFound);
        return;
      }

      setState(() {
        _isConnecting = false;
      });

      HapticFeedback.vibrate();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          margin: const EdgeInsets.all(16),
          content: const Row(
            children: [
              Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  "No valid QR code found in selected image. Please try another image or enter the PIN manually.",
                  style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isConnecting = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          margin: const EdgeInsets.all(16),
          content: Text(
            "Could not read image: $e",
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final chatProvider = context.watch<DirectChatProvider>();
    final currentUser = auth.userModel;

    final isTarget = widget.targetUser != null && widget.targetUser!.uid != currentUser.uid;
    final displayUser = isTarget ? widget.targetUser! : currentUser;

    final displayCode = isTarget
        ? (_targetCode ??
            (widget.targetUser!.uid.length >= 6
                ? widget.targetUser!.uid.substring(0, 6).toUpperCase()
                : widget.targetUser!.uid))
        : (chatProvider.userConnectCode.isNotEmpty
            ? chatProvider.userConnectCode
            : (currentUser.uid.length >= 6
                ? currentUser.uid.substring(0, 6).toUpperCase()
                : currentUser.uid));

    final keyboardHeight = MediaQuery.of(context).viewInsets.bottom;
    final screenHeight = MediaQuery.of(context).size.height;
    final topPadding = MediaQuery.of(context).padding.top;
    final isKeyboardOpen = keyboardHeight > 0;

    // Available space between status bar and top of keyboard
    final availableHeight = (screenHeight - topPadding - keyboardHeight - 20).clamp(320.0, screenHeight);

    final double sheetHeight;
    if (isTarget) {
      sheetHeight = (isKeyboardOpen ? availableHeight : screenHeight * 0.78).clamp(380.0, 680.0);
    } else {
      sheetHeight = (isKeyboardOpen ? availableHeight : screenHeight * 0.82).clamp(340.0, 720.0);
    }

    return AnimatedPadding(
      padding: EdgeInsets.only(bottom: keyboardHeight),
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOutCubic,
      child: GestureDetector(
        onTap: () {
          if (!_isPinInputMode) {
            FocusScope.of(context).unfocus();
          }
        },
        behavior: HitTestBehavior.translucent,
        child: Container(
          height: sheetHeight,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border(top: BorderSide(color: AppColors.glassBorder)),
            boxShadow: [
              BoxShadow(
                color: AppColors.shadowColor,
                blurRadius: 30,
                offset: const Offset(0, -10),
              ),
            ],
          ),
          child: Column(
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

          // Top Header & Close
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isTarget
                            ? "${displayUser.displayName}'s QR Code"
                            : "Add & Connect Friends",
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          letterSpacing: -0.3,
                        ),
                      ),
                      Text(
                        isTarget
                            ? "Scan QR code or enter 6-digit PIN to connect"
                            : "Scan QR code or enter 6-digit PIN",
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: AppColors.textSecondary),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (!isTarget && _tabController != null) ...[
            // Glassy Tab Bar for Self / General Connect
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 20),
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.surfaceLight,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: TabBar(
                controller: _tabController!,
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                indicator: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF6366F1), Color(0xFF4F46E5)],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                labelColor: Colors.white,
                unselectedLabelColor: AppColors.textSecondary,
                labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
                tabs: const [
                  Tab(
                    iconMargin: EdgeInsets.only(bottom: 2),
                    icon: Icon(Icons.qr_code_2_rounded, size: 18),
                    text: "My QR Code",
                  ),
                  Tab(
                    iconMargin: EdgeInsets.only(bottom: 2),
                    icon: Icon(Icons.camera_alt_rounded, size: 18),
                    text: "Scan Friend's QR",
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Tab Views
            Expanded(
              child: TabBarView(
                controller: _tabController!,
                children: [
                  _buildMyQrTab(displayUser, displayCode, isSelf: true),
                  _buildScanQrTab(),
                ],
              ),
            ),
          ] else ...[
            // Directly show the target user's QR view
            Expanded(
              child: _buildMyQrTab(
                displayUser,
                displayCode,
                isSelf: false,
                username: widget.targetUsername,
              ),
            ),
          ],
        ],
      ),
    ),
  ),
);
  }

  /// 📱 Tab 1: QR Code Display
  Widget _buildMyQrTab(
    UserModel user,
    String myCode, {
    required bool isSelf,
    String? username,
  }) {
    final qrData = _generateQrPayload(user, myCode);

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Column(
        children: [
          // QR Card Container
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: AppColors.glassBorder, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: AppColors.shadowColor,
                  blurRadius: 25,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              children: [
                // User Profile Mini Header
                Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: AppColors.primary,
                      backgroundImage: user.photoUrl.isNotEmpty ? CachedNetworkImageProvider(user.photoUrl) : null,
                      child: user.photoUrl.isEmpty
                          ? Text(
                              user.displayName.isNotEmpty ? user.displayName[0].toUpperCase() : '?',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                            )
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.displayName.isNotEmpty ? user.displayName : (isSelf ? "CNEVOZ User" : "User"),
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (username != null && username.isNotEmpty) ...[
                            const SizedBox(height: 1),
                            Text(
                              username,
                              style: const TextStyle(
                                color: Color(0xFF0284C7),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF10B981),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                isSelf ? "Ready to Connect" : "Scan to Connect",
                                style: const TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Beautiful QR Code with White Frame
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 15,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: QrImageView(
                    data: qrData,
                    version: QrVersions.auto,
                    size: 190,
                    backgroundColor: Colors.white,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: Color(0xFF0F172A),
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // 6-digit Connect Code Box
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isSelf ? "YOUR CONNECT PIN" : "CONNECT PIN",
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            "#$myCode",
                            style: TextStyle(
                              color: AppColors.primary,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 2.0,
                            ),
                          ),
                        ],
                      ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 0,
                        ),
                        onPressed: () => _copyToClipboard(
                          myCode,
                          isSelf
                              ? "Connect PIN #$myCode copied!"
                              : "${user.displayName}'s PIN #$myCode copied!",
                        ),
                        icon: const Icon(Icons.copy_rounded, size: 14),
                        label: const Text(
                          "Copy PIN",
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Copy & Share Connect Link
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          side: BorderSide(
                            color: AppColors.primary.withValues(alpha: 0.4),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 9.5),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () => _copyToClipboard(
                          qrData,
                          "Connect link copied! Anyone can tap to connect.",
                        ),
                        icon: const Icon(Icons.link_rounded, size: 16),
                        label: const Text(
                          "Copy Connect Link",
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.3),
                        ),
                      ),
                      child: IconButton(
                        style: IconButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          padding: const EdgeInsets.all(9),
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          SharePlus.instance.share(
                            ShareParams(
                              text:
                                  "👋 Let's connect on CNEVOZ Direct Chat!\n\n"
                                  "Tap this link to connect with ${user.displayName}:\n$qrData\n\n"
                                  "Or enter PIN: #$myCode directly in the app.",
                              subject:
                                  "Connect with ${user.displayName} on CNEVOZ",
                            ),
                          );
                        },
                        icon: const Icon(Icons.share_rounded, size: 16),
                        tooltip: "Share Connect Link",
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Quick Helper Hint
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded, color: AppColors.textSecondary, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isSelf
                        ? "Have your friend scan this QR code or share your 6-digit PIN to connect directly."
                        : "Have your friend scan this QR code or share ${user.displayName}'s 6-digit PIN to connect directly.",
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5, height: 1.3),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  /// 📷 Tab 2: Live Camera QR Scanner (Mobile) & Direct PIN Connect (Never hidden by keyboard)
  Widget _buildScanQrTab() {
    final keyboardHeight = MediaQuery.of(context).viewInsets.bottom;
    final isKeyboardOpen = keyboardHeight > 0 || _pinFocusNode.hasFocus || _isPinInputMode;
    final currentText = _manualPinController.text;
    final isComplete = currentText.length >= 6;
    final primaryColor = AppColors.primary;

    if (isKeyboardOpen || _isPinInputMode) {
      // 🔢 Dedicated PIN Entry Mode: Camera is collapsed so keyboard NEVER hides the PIN!
      return SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Top switch back to camera pill
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () {
                  setState(() {
                    _isPinInputMode = false;
                  });
                  FocusScope.of(context).unfocus();
                  _startCamera();
                },
                icon: Icon(Icons.qr_code_scanner_rounded, size: 16, color: primaryColor),
                label: Text(
                  "Switch to Camera Scanner",
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: primaryColor,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // 6 PIN DIGIT BOXES (High-Visibility Large Digits) with Real Full-Size TextField Overlay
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
                        width: 46,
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
                      controller: _manualPinController,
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
                        if (val.trim().length >= 6) {
                          final parsed = _extractCodeOrUid(val.trim());
                          if (parsed.isNotEmpty) {
                            _processConnect(parsed);
                          }
                        }
                      },
                      onSubmitted: (val) {
                        final parsed = _extractCodeOrUid(val.trim());
                        if (parsed.isNotEmpty) {
                          _processConnect(parsed);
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
                      final extracted = _extractCodeOrUid(data.text!.trim());
                      if (extracted.isNotEmpty) {
                        _manualPinController.text = extracted.length > 6 ? extracted.substring(0, 6) : extracted;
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
                    onPressed: () => _manualPinController.clear(),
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

            // Big Glowing Connect Button
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: isComplete && !_isConnecting
                    ? () {
                        final pin = _extractCodeOrUid(_manualPinController.text.trim());
                        if (pin.isNotEmpty) _processConnect(pin);
                      }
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
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            "Connect with Friend",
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

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          // Live Camera Scanner Box or Desktop Connect Panel
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (isCameraSupported && _isScannerActive)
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
                                const Icon(Icons.videocam_off_rounded, color: Colors.amberAccent, size: 48),
                                const SizedBox(height: 12),
                                const Text(
                                  "Camera Scan Unavailable",
                                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  "Please allow camera access, upload a QR image, or enter the 6-digit PIN below.",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.white70, fontSize: 12),
                                ),
                                const SizedBox(height: 14),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: primaryColor,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                  onPressed: _isConnecting ? null : _pickAndScanQrImage,
                                  icon: const Icon(Icons.photo_library_rounded, size: 18),
                                  label: const Text(
                                    "Upload QR from Gallery",
                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    )
                  else if (!isCameraSupported)
                    Container(
                      color: const Color(0xFF1E293B),
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: primaryColor.withValues(alpha: 0.2),
                              ),
                              child: Icon(Icons.desktop_windows_rounded, color: primaryColor, size: 42),
                            ),
                            const SizedBox(height: 18),
                            const Text(
                              "PC & Desktop Connect",
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              "Upload a QR code screenshot from your files, or enter your friend's 6-digit PIN below to connect instantly!",
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.4),
                            ),
                            const SizedBox(height: 14),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryColor,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: _isConnecting ? null : _pickAndScanQrImage,
                              icon: const Icon(Icons.photo_library_rounded, size: 18),
                              label: const Text(
                                "Upload QR Image",
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Container(
                      color: const Color(0xFF1E293B),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: primaryColor,
                          strokeWidth: 2.5,
                        ),
                      ),
                    ),

                  // Scanner Dark Overlay with Cutout
                  if (isCameraSupported)
                    CustomPaint(
                      painter: _ScannerOverlayPainter(accentColor: primaryColor),
                    ),

                  // Animated Laser Scanner Line
                  if (isCameraSupported && _isScannerActive)
                    AnimatedBuilder(
                      animation: _laserAnimation,
                      builder: (context, child) {
                        return LayoutBuilder(
                          builder: (context, constraints) {
                            final scanSize = (constraints.maxWidth * 0.72)
                                .clamp(140.0, (constraints.maxHeight * 0.82).clamp(140.0, 320.0));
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

                  // Scanner Controls (Upload QR from Gallery, Flash & Flip)
                  if (isCameraSupported && _isScannerActive)
                    Positioned(
                      top: 14,
                      right: 14,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton.filledTonal(
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.black54,
                              foregroundColor: Colors.white,
                            ),
                            tooltip: "Upload QR from Gallery",
                            onPressed: _isConnecting ? null : _pickAndScanQrImage,
                            icon: const Icon(Icons.photo_library_rounded, size: 20),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.black54,
                              foregroundColor: _isTorchOn ? const Color(0xFFFBBF24) : Colors.white,
                            ),
                            onPressed: () async {
                              await _scannerController?.toggleTorch();
                              setState(() {
                                _isTorchOn = !_isTorchOn;
                              });
                            },
                            icon: Icon(_isTorchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded, size: 20),
                          ),
                          const SizedBox(width: 8),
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
                            icon: const Icon(Icons.flip_camera_ios_rounded, size: 20),
                          ),
                        ],
                      ),
                    ),

                  // Floating Upload QR Button
                  if (isCameraSupported && _isScannerActive && !isKeyboardOpen)
                    Positioned(
                      bottom: 14,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: _isConnecting ? null : _pickAndScanQrImage,
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8.5),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: Colors.white24),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.4),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.photo_library_rounded, color: Colors.white, size: 16),
                                  SizedBox(width: 8),
                                  Text(
                                    "Upload QR from Gallery",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                  // Loading Overlay on Connect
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
                              "Connecting with Friend...",
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              "Establishing secure encrypted channel",
                              style: TextStyle(color: Colors.white60, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Tap to Enter 6-digit Code Bar
          InkWell(
            onTap: () {
              setState(() {
                _isPinInputMode = true;
              });
              _stopCamera();
              Future.delayed(const Duration(milliseconds: 100), () {
                if (mounted) {
                  FocusScope.of(context).requestFocus(_pinFocusNode);
                }
              });
            },
            borderRadius: BorderRadius.circular(18),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.surfaceLight,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: Row(
                children: [
                  Icon(Icons.pin_rounded, color: primaryColor, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "Have a 6-digit PIN? Tap to type",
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
          const SizedBox(height: 14),
        ],
      ),
    );
  }
}

/// Custom Viewfinder Overlay Painter (Clean 100% crisp camera preview without milky alpha blending)
class _ScannerOverlayPainter extends CustomPainter {
  final Color accentColor;

  _ScannerOverlayPainter({required this.accentColor});

  @override
  void paint(Canvas canvas, Size size) {
    final scanSize = (size.width * 0.72)
        .clamp(140.0, (size.height * 0.82).clamp(140.0, 320.0));
    final left = (size.width - scanSize) / 2;
    final top = ((size.height - scanSize) / 2.2).clamp(0.0, size.height - scanSize);
    final rect = Rect.fromLTWH(left, top, scanSize, scanSize);

    // Subtle reticle border around scanning area (NO dark background fill to avoid Android texture alpha corruption)
    final framePaint = Paint()
      ..color = accentColor.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(20)), framePaint);

    // Corner Accents using dynamic theme highlight
    final cornerPaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    const cornerLength = 22.0;

    // Top-Left
    canvas.drawLine(Offset(left, top + cornerLength), Offset(left, top), cornerPaint);
    canvas.drawLine(Offset(left, top), Offset(left + cornerLength, top), cornerPaint);

    // Top-Right
    canvas.drawLine(Offset(left + scanSize - cornerLength, top), Offset(left + scanSize, top), cornerPaint);
    canvas.drawLine(Offset(left + scanSize, top), Offset(left + scanSize, top + cornerLength), cornerPaint);

    // Bottom-Left
    canvas.drawLine(Offset(left, top + scanSize - cornerLength), Offset(left, top + scanSize), cornerPaint);
    canvas.drawLine(Offset(left, top + scanSize), Offset(left + cornerLength, top + scanSize), cornerPaint);

    // Bottom-Right
    canvas.drawLine(Offset(left + scanSize - cornerLength, top + scanSize), Offset(left + scanSize, top + scanSize), cornerPaint);
    canvas.drawLine(Offset(left + scanSize, top + scanSize), Offset(left + scanSize, top + scanSize - cornerLength), cornerPaint);
  }

  @override
  bool shouldRepaint(covariant _ScannerOverlayPainter oldDelegate) =>
      oldDelegate.accentColor != accentColor;
}

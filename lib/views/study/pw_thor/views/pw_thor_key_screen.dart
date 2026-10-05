import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../services/study_key_service.dart';
import '../pw_thor_theme.dart';
import '../pw_thor_top_bar.dart';

class PWThorKeyScreen extends StatefulWidget {
  final bool showAppBar;

  const PWThorKeyScreen({
    super.key,
    this.showAppBar = true,
  });

  @override
  State<PWThorKeyScreen> createState() => _PWThorKeyScreenState();
}


class _PWThorKeyScreenState extends State<PWThorKeyScreen> {
  final TextEditingController _keyInputController = TextEditingController();
  final StudyKeyService _keyService = StudyKeyService.instance;
  StudyKeyInfo? _currentKeyInfo;
  Timer? _countdownTimer;
  bool _isSaving = false;
  bool _isSyncing = false;

  @override
  void initState() {
    super.initState();
    _loadKeyInfo();
    _startTicker();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _keyInputController.dispose();
    super.dispose();
  }

  void _startTicker() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  Future<void> _loadKeyInfo({bool forceRefresh = false}) async {
    setState(() => _isSyncing = true);
    final info = await _keyService.getActiveKeyInfo(forceRefresh: forceRefresh);
    if (mounted) {
      setState(() {
        _currentKeyInfo = info;
        _isSyncing = false;
      });
    }
  }

  bool _isRealSuccessKeyUrl(String url) {
    final lower = url.toLowerCase();
    // Do NOT trigger on the starting generation page or tokens
    if (lower.contains('keygenrate') || lower.contains('keygen')) {
      return false;
    }
    // Check if it redirected to the final addsuccess page with key
    if (lower.contains('addsuccess') && (url.contains('key=eyJ') || url.contains('key='))) {
      return true;
    }
    // Check if URL has a real completed JWT key parameter (>30 chars)
    final match = RegExp(r'[?&]key=(eyJ[A-Za-z0-9_\-\.]+)').firstMatch(url);
    if (match != null && (match.group(1)?.length ?? 0) > 30) {
      return true;
    }
    return false;
  }

  /// In-App Auto Capturing WebView modal with full controls & accurate redirect listener
  void _openInAppGenerator() {
    final url = _keyService.keyGenerationUrl;
    bool isCaptured = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      isDismissible: false,
      backgroundColor: Colors.black,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (modalCtx) {
        final ValueNotifier<double> progressNotifier = ValueNotifier<double>(0.0);
        final controller = WebViewController()
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setUserAgent('Mozilla/5.0 (Linux; Android 13; SM-S918B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36')
          ..setNavigationDelegate(
            NavigationDelegate(
              onProgress: (progress) {
                progressNotifier.value = progress / 100.0;
              },
              onNavigationRequest: (request) {
                final reqUrl = request.url;
                if (_isRealSuccessKeyUrl(reqUrl)) {
                  if (!isCaptured) {
                    isCaptured = true;
                    _handleAutoCapturedKey(reqUrl, modalCtx);
                  }
                }
                return NavigationDecision.navigate;
              },
              onPageStarted: (pageUrl) {
                if (_isRealSuccessKeyUrl(pageUrl)) {
                  if (!isCaptured) {
                    isCaptured = true;
                    _handleAutoCapturedKey(pageUrl, modalCtx);
                  }
                }
              },
            ),
          )
          ..loadRequest(Uri.parse(url));

        return SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.90,
            child: Column(
              children: [
                // Top Toolbar
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: const BoxDecoration(
                    color: Color(0xFF0F141F),
                    borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white70, size: 18),
                        onPressed: () async {
                          if (await controller.canGoBack()) {
                            await controller.goBack();
                          }
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white70, size: 18),
                        onPressed: () async {
                          if (await controller.canGoForward()) {
                            await controller.goForward();
                          }
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.refresh_rounded, color: Colors.white70, size: 20),
                        onPressed: () => controller.reload(),
                      ),
                      const SizedBox(width: 4),
                      const Expanded(
                        child: Text(
                          "Key Generator",
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, color: Colors.white, size: 22),
                        onPressed: () => Navigator.pop(modalCtx),
                      ),
                    ],
                  ),
                ),

                // Linear Loading Progress Bar
                ValueListenableBuilder<double>(
                  valueListenable: progressNotifier,
                  builder: (context, progress, _) {
                    if (progress >= 1.0 || progress <= 0.0) {
                      return const SizedBox.shrink();
                    }
                    return LinearProgressIndicator(
                      value: progress,
                      backgroundColor: Colors.transparent,
                      valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF10B981)),
                      minHeight: 2.5,
                    );
                  },
                ),

                // Live WebView Page
                Expanded(
                  child: WebViewWidget(controller: controller),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _handleAutoCapturedKey(String urlWithKey, BuildContext modalContext) async {
    try {
      Navigator.pop(modalContext);
    } catch (_) {}

    final auth = context.read<AuthProvider>();
    final user = auth.userModel;
    final userName = user.displayName.isNotEmpty
        ? user.displayName
        : (user.email.isNotEmpty ? user.email.split('@').first : "Student User");

    final success = await _keyService.saveNewKey(urlWithKey, generatedBy: userName);
    if (mounted) {
      if (success) {
        _loadKeyInfo(forceRefresh: true);
        HapticFeedback.heavyImpact();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "🎉 Key Auto-Captured & Activated for 24 Hours!",
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            backgroundColor: Color(0xFF10B981),
            duration: Duration(seconds: 4),
          ),
        );
      }
    }
  }

  Future<void> _openVerificationUrl() async {
    final url = _keyService.keyGenerationUrl;
    final uri = Uri.parse(url);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Open URL in browser: $url"),
            backgroundColor: PWThorColors.surfaceCard,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Failed to open browser: $e"),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && data!.text!.trim().isNotEmpty) {
      setState(() {
        _keyInputController.text = data.text!.trim();
      });
      HapticFeedback.selectionClick();
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Clipboard is empty!"),
          backgroundColor: PWThorColors.surfaceCard,
        ),
      );
    }
  }

  Future<void> _saveAndActivateKey() async {
    final rawKey = _keyInputController.text.trim();
    if (rawKey.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please paste or enter the generated key first."),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
      return;
    }

    setState(() {
      _isSaving = true;
    });

    final auth = context.read<AuthProvider>();
    final user = auth.userModel;
    final userName = user.displayName.isNotEmpty
        ? user.displayName
        : (user.email.isNotEmpty ? user.email.split('@').first : "Student User");

    final success = await _keyService.saveNewKey(rawKey, generatedBy: userName);

    if (mounted) {
      setState(() {
        _isSaving = false;
        _keyInputController.clear();
      });

      if (success) {
        _loadKeyInfo(forceRefresh: true);
        HapticFeedback.heavyImpact();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "🎉 Key Activated! Valid for 24 Hours across all devices.",
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            backgroundColor: Color(0xFF10B981),
            duration: Duration(seconds: 4),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Invalid Key format. Please re-check the token."),
            backgroundColor: Color(0xFFEF4444),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = _currentKeyInfo;
    final bool isValid = info?.isValid ?? false;
    final remDuration = info?.remainingDuration ?? Duration.zero;

    final int hours = remDuration.inHours.clamp(0, 24);
    final int minutes = remDuration.inMinutes.remainder(60);
    final int seconds = remDuration.inSeconds.remainder(60);

    final content = RefreshIndicator(
      color: const Color(0xFF10B981),
      backgroundColor: PWThorColors.surfaceCard,
      onRefresh: () => _loadKeyInfo(forceRefresh: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          // ── 1. Live Countdown Timer Card ─────────────────────────────────
          _buildTimerCard(isValid, hours, minutes, seconds, info),

          const SizedBox(height: 18),

          // ── 2. Cloudflare Global Sharing Banner ───────────────────────────
          _buildGlobalSharingBanner(),

          const SizedBox(height: 20),

          // ── 3. Step-by-Step Generator Section ─────────────────────────────
          _buildStepByStepSection(),

          const SizedBox(height: 20),

          // ── 4. Key Input & Activation Form ───────────────────────────────
          _buildActivationForm(),

          const SizedBox(height: 24),

          // ── 5. Current Key Details & Cloudflare Status ────────────────────
          if (info != null && isValid) _buildActiveKeyDetails(info),
        ],
      ),
    );

    if (!widget.showAppBar) {
      return Container(
        color: PWThorColors.background,
        child: content,
      );
    }

    return Scaffold(
      backgroundColor: PWThorColors.background,
      appBar: PWThorTopBar(
        title: "24h Study Key Generator",
        showKeyBadge: false,
        onBack: () => Navigator.pop(context),
      ),
      body: content,
    );

  }

  Widget _buildTimerCard(
    bool isValid,
    int hours,
    int minutes,
    int seconds,
    StudyKeyInfo? info,
  ) {
    final statusColor = isValid
        ? (hours < 2 ? const Color(0xFFF59E0B) : const Color(0xFF10B981))
        : const Color(0xFFEF4444);

    final statusText = isValid
        ? (hours < 2 ? "Expiring Soon" : "24h Pass Active")
        : "Pass Expired";

    final expireFormatted = info != null
        ? DateFormat('dd MMM, hh:mm a').format(info.expiresAt)
        : "Not Available";

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: PWThorColors.surfaceCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: statusColor.withValues(alpha: 0.4), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: statusColor.withValues(alpha: 0.15),
            blurRadius: 20,
            spreadRadius: 2,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Status Badge Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: statusColor.withValues(alpha: 0.5)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: statusColor.withValues(alpha: 0.8),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      statusText,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: _isSyncing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white70,
                        ),
                      )
                    : const Icon(Icons.sync_rounded, color: Colors.white70, size: 20),
                tooltip: "Sync with Cloudflare",
                onPressed: () => _loadKeyInfo(forceRefresh: true),
              ),
            ],
          ),

          const SizedBox(height: 18),

          // Digital Timer Blocks
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildTimeUnit(hours.toString().padLeft(2, '0'), "HOURS", statusColor),
              _buildColon(),
              _buildTimeUnit(minutes.toString().padLeft(2, '0'), "MINS", statusColor),
              _buildColon(),
              _buildTimeUnit(seconds.toString().padLeft(2, '0'), "SECS", statusColor),
            ],
          ),

          const SizedBox(height: 16),

          // 24-Hour Pass Progress Bar
          if (isValid && info != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: info.progressFraction,
                minHeight: 6,
                backgroundColor: const Color(0xFF0F141F),
                valueColor: AlwaysStoppedAnimation<Color>(statusColor),
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Expiry details badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF0F141F),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: PWThorColors.border),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isValid ? Icons.alarm_on_rounded : Icons.alarm_off_rounded,
                  color: isValid ? statusColor : PWThorColors.textSecondary,
                  size: 15,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    isValid ? "Valid until: $expireFormatted" : "Enter a generated 24h key below to start timer",
                    style: TextStyle(
                      color: isValid ? Colors.white70 : PWThorColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }


  Widget _buildTimeUnit(String value, String label, Color color) {
    return Column(
      children: [
        Container(
          width: 72,
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: const Color(0xFF0F141F),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withValues(alpha: 0.35), width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                color: color,
                fontSize: 28,
                fontWeight: FontWeight.w900,
                letterSpacing: 1,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(
            color: PWThorColors.textMuted,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }

  Widget _buildColon() {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      child: Text(
        ":",
        style: TextStyle(
          color: Colors.white38,
          fontSize: 24,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }

  Widget _buildGlobalSharingBanner() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF6366F1).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          Icon(Icons.cloud_done_rounded, color: Color(0xFF818CF8), size: 22),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              "Central Cloudflare Sync: Kisi bhi ek user ke key generate karne par sabhi app users agle 24 ghante tak bina kisi restriction ke live videos watch kar sakte hain.",
              style: TextStyle(
                color: Color(0xFFC7D2FE),
                fontSize: 12.5,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepByStepSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "How to Generate 24h Pass Key",
          style: TextStyle(
            color: PWThorColors.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 12),
        _buildStepCard(
          step: 1,
          title: "Generate Access Key",
          subtitle: "Use In-App Auto Capturing or open in your external browser.",
          action: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: _openInAppGenerator,
                icon: const Icon(Icons.bolt_rounded, size: 16),
                label: const Text("In-App Auto Capture", style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white24),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: _openVerificationUrl,
                icon: const Icon(Icons.open_in_browser_rounded, size: 16),
                label: const Text("Open in Browser", style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _buildStepCard(
          step: 2,
          title: "Complete Quick Verification",
          subtitle: "Wait for the 24h key to generate and copy it to clipboard.",
        ),
        const SizedBox(height: 10),
        _buildStepCard(
          step: 3,
          title: "Paste & Broadcast to Cloudflare",
          subtitle: "Paste the key below and tap 'Activate 24h Pass'.",
        ),
      ],
    );
  }

  Widget _buildStepCard({
    required int step,
    required String title,
    required String subtitle,
    Widget? action,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PWThorColors.surfaceCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PWThorColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: 0.2),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.6)),
            ),
            child: Center(
              child: Text(
                "$step",
                style: const TextStyle(
                  color: Color(0xFF34D399),
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: PWThorColors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: PWThorColors.textSecondary,
                    fontSize: 12,
                    height: 1.3,
                  ),
                ),
                if (action != null) ...[
                  const SizedBox(height: 10),
                  action,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivationForm() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PWThorColors.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PWThorColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Paste Generated Token / Key",
            style: TextStyle(
              color: PWThorColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _keyInputController,
            maxLines: 2,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontFamily: 'monospace',
            ),
            decoration: InputDecoration(
              hintText: "Paste key (e.g. eyJhbGciOiJIUzI1NiIsIn...)",
              hintStyle: const TextStyle(color: PWThorColors.textMuted, fontSize: 12),
              filled: true,
              fillColor: const Color(0xFF0F141F),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: PWThorColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: PWThorColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFF10B981)),
              ),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.content_paste_rounded, color: Color(0xFF6366F1), size: 20),
                    tooltip: "Paste from Clipboard",
                    onPressed: _pasteFromClipboard,
                  ),
                  if (_keyInputController.text.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.clear_rounded, color: Colors.white54, size: 18),
                      onPressed: () => setState(() => _keyInputController.clear()),
                    ),
                ],
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 3,
              ),
              onPressed: _isSaving ? null : _saveAndActivateKey,
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.bolt_rounded, color: Colors.white, size: 22),
              label: Text(
                _isSaving ? "Broadcasting to Cloudflare..." : "Activate Key for 24 Hours",
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.3,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveKeyDetails(StudyKeyInfo info) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0F141F),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PWThorColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.verified_user_rounded, color: Color(0xFF10B981), size: 16),
              const SizedBox(width: 6),
              const Text(
                "Active Token Snapshot",
                style: TextStyle(
                  color: PWThorColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                "By: ${info.generatedBy}",
                style: const TextStyle(
                  color: PWThorColors.textMuted,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    info.token,
                    style: const TextStyle(
                      color: Colors.white60,
                      fontSize: 11,
                      fontFamily: 'monospace',
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.copy_rounded, color: Colors.white70, size: 16),
                  tooltip: "Copy Key",
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: info.token));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("Key copied to clipboard!"),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFEF4444),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              ),
              icon: const Icon(Icons.delete_outline_rounded, size: 16),
              label: const Text("Reset / Clear Key", style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              onPressed: () async {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (dCtx) => AlertDialog(
                    backgroundColor: PWThorColors.surfaceCard,
                    title: const Text("Reset Key Pass?", style: TextStyle(color: Colors.white)),
                    content: const Text("Kya aap apna current active key pass clear karna chahte hain?", style: TextStyle(color: PWThorColors.textSecondary)),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dCtx, false),
                        child: const Text("Cancel"),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
                        onPressed: () => Navigator.pop(dCtx, true),
                        child: const Text("Reset Key"),
                      ),
                    ],
                  ),
                );
                if (confirm == true) {
                  await _keyService.clearKey();
                  if (mounted) {
                    _loadKeyInfo(forceRefresh: true);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text("Key cleared successfully.")),
                    );
                  }
                }
              },
            ),
          ),
        ],
      ),
    );
  }

}

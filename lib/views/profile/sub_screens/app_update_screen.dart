import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../providers/update_provider.dart';
import '../../../utils/constants.dart';

class AppUpdateScreen extends StatefulWidget {
  final bool autoTriggerCheck;

  const AppUpdateScreen({
    super.key,
    this.autoTriggerCheck = false,
  });

  @override
  State<AppUpdateScreen> createState() => _AppUpdateScreenState();
}

class _AppUpdateScreenState extends State<AppUpdateScreen> with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  final TextEditingController _customUrlController = TextEditingController();
  bool _showCustomLinkField = false;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<UpdateProvider>();
      if (widget.autoTriggerCheck || provider.state == UpdateProcessState.idle) {
        provider.checkForUpdates(force: true);
      }
    });
  }

  @override
  void dispose() {
    _animController.dispose();
    _customUrlController.dispose();
    super.dispose();
  }

  String _formatDateTime(DateTime? dt) {
    if (dt == null) return 'Never';
    return DateFormat('dd MMM yyyy, hh:mm a').format(dt);
  }

  String _formatShortTime(DateTime? dt) {
    if (dt == null) return 'Never';
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return DateFormat('dd MMM').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0B111E) : const Color(0xFFF8FAFC),
      appBar: _buildAppBar(context, isDark),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 580),
                child: Consumer<UpdateProvider>(
                  builder: (context, provider, _) {
                    return ListView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
                      children: [
                        // 1. Systematic App Identity & Version Summary Card
                        _buildAppIdentityCard(context, provider, isDark),
                        const SizedBox(height: 10),

                        // 2. Active Status & Action Card (Main State Banner)
                        _buildActiveStatusCard(context, provider, isDark),
                        const SizedBox(height: 10),

                        // 3. Direct APK Link Downloader (Collapsible Tool)
                        _buildDirectLinkAccordion(context, provider, isDark),
                        const SizedBox(height: 10),

                        // 4. Update Preferences & System Diagnostics
                        _buildPreferencesCard(context, provider, isDark),
                        const SizedBox(height: 16),

                        // 5. Minimal Footer Brand Tag
                        _buildMinimalFooter(isDark),
                      ],
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // ── Sleek Compact AppBar ──────────────────────────────────────────────────
  PreferredSizeWidget _buildAppBar(BuildContext context, bool isDark) {
    return AppBar(
      backgroundColor: isDark ? const Color(0xFF0B111E) : const Color(0xFFF8FAFC),
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      leadingWidth: 50,
      leading: Padding(
        padding: const EdgeInsets.only(left: 10),
        child: Center(
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
                ),
              ),
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 15,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
          ),
        ),
      ),
      title: Text(
        "Software Update",
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: isDark ? Colors.white : const Color(0xFF0F172A),
          letterSpacing: 0.2,
        ),
      ),
      centerTitle: true,
      actions: [
        Consumer<UpdateProvider>(
          builder: (context, provider, _) {
            final isBusy = provider.isChecking || provider.isDownloading;
            return Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Center(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: isBusy
                      ? null
                      : () {
                          HapticFeedback.lightImpact();
                          provider.checkForUpdates(force: true);
                        },
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
                      ),
                    ),
                    child: Center(
                      child: provider.isChecking
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF2AABEE)),
                            )
                          : Icon(
                              Icons.refresh_rounded,
                              size: 17,
                              color: isDark ? Colors.white70 : const Color(0xFF334155),
                            ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  // ── 1. Compact App Identity & Version Summary Card ────────────────────────
  Widget _buildAppIdentityCard(BuildContext context, UpdateProvider provider, bool isDark) {
    final (statusLabel, statusColor, statusBg) = _getStatusBadgeMeta(provider);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141F32) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          // Compact App Logo with subtle pulsating glow
          AnimatedBuilder(
            animation: _animController,
            builder: (context, child) {
              return Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  gradient: const LinearGradient(
                    colors: [Color(0xFF2AABEE), Color(0xFF6366F1)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF2AABEE).withValues(alpha: 0.2 + (_animController.value * 0.2)),
                      blurRadius: 6 + (_animController.value * 4),
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: child,
              );
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Image.asset(
                'assets/images/app_logo.png',
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => const Icon(
                  Icons.system_update_alt_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),

          // App Details (Name + Platform + Version)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        AppConstants.appName,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white.withValues(alpha: 0.07) : Colors.black.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        Platform.isAndroid ? "Android APK" : (Platform.isWindows ? "Windows 64" : "Desktop"),
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      size: 11.5,
                      color: const Color(0xFF10B981).withValues(alpha: 0.9),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      "Installed: v${AppConstants.appVersion}",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white70 : const Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Status Badge Pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: statusColor.withValues(alpha: 0.3), width: 0.8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: statusColor,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  (String, Color, Color) _getStatusBadgeMeta(UpdateProvider provider) {
    switch (provider.state) {
      case UpdateProcessState.checking:
        return ("Checking...", const Color(0xFF2AABEE), const Color(0xFF2AABEE).withValues(alpha: 0.12));
      case UpdateProcessState.downloading:
        final pct = (provider.downloadProgress * 100).toInt();
        return ("$pct%", const Color(0xFF2AABEE), const Color(0xFF2AABEE).withValues(alpha: 0.12));
      case UpdateProcessState.downloadCompleted:
      case UpdateProcessState.installing:
        return ("Ready", const Color(0xFF10B981), const Color(0xFF10B981).withValues(alpha: 0.12));
      case UpdateProcessState.updateAvailable:
        return ("New v${provider.latestUpdate?.version ?? ''}", const Color(0xFFF59E0B), const Color(0xFFF59E0B).withValues(alpha: 0.12));
      case UpdateProcessState.upToDate:
        return ("Up to Date", const Color(0xFF10B981), const Color(0xFF10B981).withValues(alpha: 0.12));
      case UpdateProcessState.error:
        return ("Error", const Color(0xFFEF4444), const Color(0xFFEF4444).withValues(alpha: 0.12));
      case UpdateProcessState.idle:
        return ("Idle", Colors.grey, Colors.grey.withValues(alpha: 0.12));
    }
  }

  // ── 2. Active Status & Action Card (Main State Banner) ────────────────────
  Widget _buildActiveStatusCard(BuildContext context, UpdateProvider provider, bool isDark) {
    switch (provider.state) {
      case UpdateProcessState.checking:
        return _buildCheckingCard(context, isDark);
      case UpdateProcessState.downloading:
        return _buildDownloadingCard(context, provider, isDark);
      case UpdateProcessState.downloadCompleted:
      case UpdateProcessState.installing:
        return _buildReadyToInstallCard(context, provider, isDark);
      case UpdateProcessState.updateAvailable:
        return _buildUpdateAvailableCard(context, provider, isDark);
      case UpdateProcessState.upToDate:
        return _buildUpToDateCard(context, provider, isDark);
      case UpdateProcessState.error:
        return _buildErrorCard(context, provider, isDark);
      case UpdateProcessState.idle:
        return _buildIdleCard(context, provider, isDark);
    }
  }

  // ── State A: Up to Date Card ──────────────────────────────────────────────
  Widget _buildUpToDateCard(BuildContext context, UpdateProvider provider, bool isDark) {
    return _buildCompactGlassCard(
      isDark: isDark,
      borderColor: const Color(0xFF10B981).withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF10B981).withValues(alpha: 0.15),
                  border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.4), width: 1),
                ),
                child: const Icon(Icons.check_rounded, color: Color(0xFF10B981), size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "App is Up to Date",
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      "Current release (v${AppConstants.appVersion}) is the latest version.",
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  HapticFeedback.lightImpact();
                  provider.checkForUpdates(force: true);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2AABEE).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF2AABEE).withValues(alpha: 0.25)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.refresh_rounded, size: 12, color: Color(0xFF2AABEE)),
                      SizedBox(width: 4),
                      Text(
                        "Check Again",
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF2AABEE),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.025),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildCompactMetaItem(
                  icon: Icons.history_rounded,
                  label: "Checked",
                  value: _formatShortTime(provider.lastCheckedTime),
                  tooltip: _formatDateTime(provider.lastCheckedTime),
                  isDark: isDark,
                ),
                Container(width: 1, height: 16, color: isDark ? Colors.white10 : Colors.black12),
                _buildCompactMetaItem(
                  icon: Icons.hub_outlined,
                  label: "Channel",
                  value: "GitHub Release",
                  isDark: isDark,
                ),
                Container(width: 1, height: 16, color: isDark ? Colors.white10 : Colors.black12),
                _buildCompactMetaItem(
                  icon: Icons.verified_user_outlined,
                  label: "Integrity",
                  value: "Verified Safe",
                  isDark: isDark,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── State B: Checking Card ────────────────────────────────────────────────
  Widget _buildCheckingCard(BuildContext context, bool isDark) {
    return _buildCompactGlassCard(
      isDark: isDark,
      borderColor: const Color(0xFF2AABEE).withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF2AABEE)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Checking for Updates...",
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      "Querying GitHub releases and direct package servers",
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: const LinearProgressIndicator(
              minHeight: 2.5,
              backgroundColor: Colors.transparent,
              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF2AABEE)),
            ),
          ),
        ],
      ),
    );
  }

  // ── State C: Update Available Card ────────────────────────────────────────
  Widget _buildUpdateAvailableCard(BuildContext context, UpdateProvider provider, bool isDark) {
    final update = provider.latestUpdate!;
    final notes = update.cleanNotesLines;

    return _buildCompactGlassCard(
      isDark: isDark,
      borderColor: const Color(0xFF2AABEE).withValues(alpha: 0.55),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Row (Version + Tag)
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9),
                  gradient: const LinearGradient(
                    colors: [Color(0xFF2AABEE), Color(0xFF6366F1)],
                  ),
                ),
                child: const Icon(Icons.rocket_launch_rounded, color: Colors.white, size: 17),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            "New Version: v${update.version}",
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.4)),
                          ),
                          child: const Text(
                            "NEW",
                            style: TextStyle(
                              color: Color(0xFF10B981),
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      update.title,
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Systematic Specs Metrics Row (Size, Date, Format)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.025),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildCompactMetaItem(
                  icon: Icons.folder_zip_outlined,
                  label: "File Size",
                  value: update.formattedSize,
                  isDark: isDark,
                ),
                Container(width: 1, height: 16, color: isDark ? Colors.white10 : Colors.black12),
                _buildCompactMetaItem(
                  icon: Icons.calendar_today_outlined,
                  label: "Released",
                  value: update.formattedDate,
                  isDark: isDark,
                ),
                Container(width: 1, height: 16, color: isDark ? Colors.white10 : Colors.black12),
                _buildCompactMetaItem(
                  icon: Icons.android_rounded,
                  label: "Format",
                  value: Platform.isAndroid ? "Direct APK" : "Desktop Binary",
                  isDark: isDark,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Compact Release Notes
          Text(
            "WHAT'S NEW IN THIS VERSION",
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white54 : const Color(0xFF64748B),
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 5),
          Container(
            constraints: const BoxConstraints(maxHeight: 130),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0C1422) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.05),
              ),
            ),
            child: ListView(
              shrinkWrap: true,
              physics: const BouncingScrollPhysics(),
              children: notes.map((note) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2.5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 3.5, right: 6),
                        child: Icon(Icons.check_circle_outline_rounded, size: 12, color: Color(0xFF2AABEE)),
                      ),
                      Expanded(
                        child: Text(
                          note,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isDark ? Colors.white70 : const Color(0xFF334155),
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),

          // Primary Download & Install CTA
          _buildCompactActionButton(
            label: "Download & Install Update (${update.formattedSize})",
            icon: Icons.download_rounded,
            onTap: () {
              HapticFeedback.mediumImpact();
              provider.startDownload();
            },
          ),
          const SizedBox(height: 6),

          // Secondary Fallback Actions
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  icon: const Icon(Icons.open_in_browser_rounded, size: 14),
                  label: const Text("Open in Browser", style: TextStyle(fontSize: 11.5)),
                  style: TextButton.styleFrom(
                    foregroundColor: isDark ? Colors.white60 : Colors.black54,
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    launchUrl(
                      Uri.parse(update.releaseWebUrl),
                      mode: LaunchMode.externalApplication,
                    );
                  },
                ),
              ),
              Expanded(
                child: TextButton.icon(
                  icon: const Icon(Icons.visibility_off_outlined, size: 14),
                  label: const Text("Skip Version", style: TextStyle(fontSize: 11.5)),
                  style: TextButton.styleFrom(
                    foregroundColor: isDark ? Colors.white60 : Colors.black54,
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => provider.ignoreCurrentUpdate(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── State D: Downloading Card (Live Telemetry) ────────────────────────────
  Widget _buildDownloadingCard(BuildContext context, UpdateProvider provider, bool isDark) {
    final progressPct = (provider.downloadProgress * 100).clamp(0.0, 100.0);
    final recMb = (provider.receivedBytes / (1024 * 1024)).toStringAsFixed(1);
    final totMb = provider.totalBytes > 0
        ? (provider.totalBytes / (1024 * 1024)).toStringAsFixed(1)
        : (provider.latestUpdate?.formattedSize ?? '?? MB');

    return _buildCompactGlassCard(
      isDark: isDark,
      borderColor: const Color(0xFF2AABEE),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF2AABEE).withValues(alpha: 0.15),
                ),
                child: const Center(
                  child: Icon(Icons.downloading_rounded, color: Color(0xFF2AABEE), size: 18),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Downloading Update...",
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      provider.latestUpdate?.downloadFileName ?? "Direct APK Package",
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Text(
                "${progressPct.toStringAsFixed(0)}%",
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF2AABEE),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Modern Progress Bar
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: provider.downloadProgress > 0 ? provider.downloadProgress : null,
              minHeight: 6,
              backgroundColor: isDark ? Colors.white10 : Colors.black12,
              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF2AABEE)),
            ),
          ),
          const SizedBox(height: 8),

          // Telemetry Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.speed_rounded, size: 12, color: Color(0xFF2AABEE)),
                  const SizedBox(width: 3),
                  Text(
                    provider.speedText,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                ],
              ),
              Text(
                "$recMb MB / $totMb",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
              Row(
                children: [
                  const Icon(Icons.timer_outlined, size: 12, color: Color(0xFF2AABEE)),
                  const SizedBox(width: 3),
                  Text(
                    provider.timeRemaining,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Cancel Download Button
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => provider.cancelDownload(),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.6), width: 1),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.close_rounded, size: 14, color: Color(0xFFEF4444)),
                  SizedBox(width: 6),
                  Text(
                    "Cancel Download",
                    style: TextStyle(
                      color: Color(0xFFEF4444),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── State E: Download Completed / Ready to Install Card ───────────────────
  Widget _buildReadyToInstallCard(BuildContext context, UpdateProvider provider, bool isDark) {
    final isInstalling = provider.state == UpdateProcessState.installing;

    return _buildCompactGlassCard(
      isDark: isDark,
      borderColor: const Color(0xFF10B981).withValues(alpha: 0.6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF10B981).withValues(alpha: 0.2),
                ),
                child: const Center(
                  child: Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 19),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Package Ready to Install! 🚀",
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF10B981),
                      ),
                    ),
                    Text(
                      "APK downloaded & verified locally.",
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (provider.downloadedFilePath != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.03),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.insert_drive_file_outlined, size: 13, color: Color(0xFF2AABEE)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      provider.downloadedFilePath!,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontFamily: 'monospace',
                        color: isDark ? Colors.white60 : Colors.black87,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),

          // Primary Big Install Button
          _buildCompactActionButton(
            label: isInstalling ? "Opening Installer..." : "Install Update Now",
            icon: isInstalling ? Icons.hourglass_top_rounded : Icons.system_update_rounded,
            gradientColors: const [Color(0xFF10B981), Color(0xFF059669)],
            onTap: isInstalling
                ? null
                : () {
                    HapticFeedback.heavyImpact();
                    provider.installDownloadedUpdate();
                  },
          ),
          const SizedBox(height: 6),

          Text(
            "Note: Android will launch the package installer. Your data will be kept intact.",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10.5,
              color: isDark ? Colors.white54 : Colors.black45,
            ),
          ),
          const SizedBox(height: 4),

          Center(
            child: TextButton.icon(
              icon: const Icon(Icons.replay_rounded, size: 13),
              label: const Text("Re-download Package", style: TextStyle(fontSize: 11)),
              style: TextButton.styleFrom(
                foregroundColor: isDark ? Colors.white54 : Colors.black54,
                padding: const EdgeInsets.symmetric(vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () => provider.startDownload(),
            ),
          ),
        ],
      ),
    );
  }

  // ── State F: Error Card ───────────────────────────────────────────────────
  Widget _buildErrorCard(BuildContext context, UpdateProvider provider, bool isDark) {
    return _buildCompactGlassCard(
      isDark: isDark,
      borderColor: const Color(0xFFEF4444).withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                ),
                child: const Icon(Icons.error_outline_rounded, color: Color(0xFFEF4444), size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Update Check Failed",
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      provider.errorMessage ?? "An unexpected error occurred while checking updates.",
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildCompactActionButton(
                  label: "Try Again",
                  icon: Icons.refresh_rounded,
                  onTap: () => provider.checkForUpdates(force: true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildCompactActionButton(
                  label: "Open GitHub",
                  icon: Icons.open_in_browser_rounded,
                  isSecondary: true,
                  onTap: () {
                    launchUrl(
                      Uri.parse(AppConstants.githubReleasesWebUrl),
                      mode: LaunchMode.externalApplication,
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── State G: Idle Card ────────────────────────────────────────────────────
  Widget _buildIdleCard(BuildContext context, UpdateProvider provider, bool isDark) {
    return _buildCompactGlassCard(
      isDark: isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF2AABEE).withValues(alpha: 0.15),
                ),
                child: const Icon(Icons.cloud_sync_rounded, color: Color(0xFF2AABEE), size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Check for New Versions",
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      "Get the latest features, improvements & direct APK updates.",
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildCompactActionButton(
            label: "Check for Updates Now",
            icon: Icons.search_rounded,
            onTap: () => provider.checkForUpdates(force: true),
          ),
        ],
      ),
    );
  }

  // ── 3. Direct APK Link Downloader (Collapsible Tool) ──────────────────────
  Widget _buildDirectLinkAccordion(BuildContext context, UpdateProvider provider, bool isDark) {
    return _buildCompactGlassCard(
      isDark: isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              setState(() {
                _showCustomLinkField = !_showCustomLinkField;
              });
            },
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.link_rounded, color: Color(0xFF6366F1), size: 16),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Direct APK Mirror Downloader",
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        "Download & install from custom URL or direct mirror",
                        style: TextStyle(
                          fontSize: 10.5,
                          color: isDark ? Colors.white60 : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  _showCustomLinkField ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                  color: isDark ? Colors.white60 : Colors.black54,
                  size: 20,
                ),
              ],
            ),
          ),
          if (_showCustomLinkField) ...[
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0C1422) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.08),
                ),
              ),
              child: Row(
                children: [
                  const Padding(
                    padding: EdgeInsets.only(left: 10),
                    child: Icon(Icons.download_for_offline_rounded, size: 17, color: Color(0xFF6366F1)),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _customUrlController,
                      style: TextStyle(fontSize: 12, color: isDark ? Colors.white : Colors.black),
                      decoration: InputDecoration(
                        hintText: "https://domain.com/update.apk",
                        hintStyle: TextStyle(fontSize: 11.5, color: isDark ? Colors.white38 : Colors.black38),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        isDense: true,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.paste_rounded, size: 16),
                    tooltip: "Paste from clipboard",
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                    color: const Color(0xFF6366F1),
                    onPressed: () async {
                      final data = await Clipboard.getData(Clipboard.kTextPlain);
                      if (data?.text != null) {
                        _customUrlController.text = data!.text!.trim();
                      }
                    },
                  ),
                  if (_customUrlController.text.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.clear_rounded, size: 15),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      color: isDark ? Colors.white54 : Colors.black45,
                      onPressed: () => _customUrlController.clear(),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _buildCompactActionButton(
              label: "Download & Install from Direct Link",
              icon: Icons.install_mobile_rounded,
              gradientColors: const [Color(0xFF6366F1), Color(0xFF8B5CF6)],
              onTap: () {
                final url = _customUrlController.text.trim();
                if (url.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text("Please enter a valid direct APK download URL")),
                  );
                  return;
                }
                provider.downloadFromDirectLink(url);
              },
            ),
          ],
        ],
      ),
    );
  }

  // ── 4. Update Preferences & System Diagnostics ────────────────────────────
  Widget _buildPreferencesCard(BuildContext context, UpdateProvider provider, bool isDark) {
    return _buildCompactGlassCard(
      isDark: isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.tune_rounded, size: 16, color: Color(0xFF2AABEE)),
              const SizedBox(width: 7),
              Text(
                "PREFERENCES & SYSTEM",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Auto-check on launch switch
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Check for Updates on Launch",
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      "Automatically notify when a new release is available",
                      style: TextStyle(
                        fontSize: 10.5,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
              Transform.scale(
                scale: 0.8,
                child: Switch(
                  activeTrackColor: const Color(0xFF2AABEE).withValues(alpha: 0.5),
                  activeThumbColor: const Color(0xFF2AABEE),
                  value: provider.autoCheckEnabled,
                  onChanged: (val) => provider.toggleAutoCheck(val),
                ),
              ),
            ],
          ),
          Divider(color: isDark ? Colors.white10 : Colors.black12, height: 14),

          // Repository & Channel Rows
          _buildInfoKeyValueRow(
            key: "Release Repository",
            value: "${AppConstants.githubOwner}/${AppConstants.githubRepo}",
            isDark: isDark,
          ),
          const SizedBox(height: 6),
          _buildInfoKeyValueRow(
            key: "Update Channel",
            value: "Public Stable",
            badge: "PROD",
            isDark: isDark,
          ),
          const SizedBox(height: 6),
          _buildInfoKeyValueRow(
            key: "Target Binary",
            value: Platform.isAndroid ? "ARM64 / Universal APK" : "Windows x64",
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  Widget _buildInfoKeyValueRow({
    required String key,
    required String value,
    String? badge,
    required bool isDark,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          key,
          style: TextStyle(
            fontSize: 11.5,
            color: isDark ? Colors.white60 : Colors.black54,
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (badge != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFF2AABEE).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF2AABEE),
                  ),
                ),
              ),
              const SizedBox(width: 5),
            ],
            Text(
              value,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── 5. Minimal Footer Brand Tag ───────────────────────────────────────────
  Widget _buildMinimalFooter(bool isDark) {
    return Center(
      child: Text(
        "${AppConstants.appName} In-App Updater Engine • Direct Releases",
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w500,
          color: isDark ? Colors.white30 : Colors.black26,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  // ── Systematic Helper Components ──────────────────────────────────────────
  Widget _buildCompactGlassCard({
    required Widget child,
    required bool isDark,
    Color? borderColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141F32) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: borderColor ?? (isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0)),
          width: borderColor != null ? 1.0 : 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _buildCompactMetaItem({
    required IconData icon,
    required String label,
    required String value,
    required bool isDark,
    String? tooltip,
  }) {
    final item = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: const Color(0xFF2AABEE)),
        const SizedBox(width: 5),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 9.5,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
          ],
        ),
      ],
    );

    if (tooltip != null) {
      return Tooltip(message: tooltip, child: item);
    }
    return item;
  }

  Widget _buildCompactActionButton({
    required String label,
    required IconData icon,
    VoidCallback? onTap,
    List<Color>? gradientColors,
    bool isSecondary = false,
  }) {
    if (isSecondary) {
      return OutlinedButton.icon(
        icon: Icon(icon, size: 14, color: const Color(0xFF2AABEE)),
        label: Text(
          label,
          style: const TextStyle(
            color: Color(0xFF2AABEE),
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: Color(0xFF2AABEE), width: 1),
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: onTap,
      );
    }

    final colors = gradientColors ?? const [Color(0xFF2AABEE), Color(0xFF0088CC)];

    return Container(
      height: 38,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        gradient: LinearGradient(
          colors: onTap == null ? [Colors.grey, Colors.grey] : colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: onTap == null
            ? null
            : [
                BoxShadow(
                  color: colors.first.withValues(alpha: 0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: Colors.white, size: 16),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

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
      duration: const Duration(seconds: 2),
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgGradient = isDark
        ? const LinearGradient(
            colors: [Color(0xFF0F172A), Color(0xFF1E293B), Color(0xFF0F172A)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          )
        : const LinearGradient(
            colors: [Color(0xFFF1F5F9), Color(0xFFE2E8F0), Color(0xFFF8FAFC)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          );

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        systemOverlayStyle: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        leading: IconButton(
          icon: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.black.withValues(alpha: 0.05),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 18,
              color: isDark ? Colors.white : const Color(0xFF1E293B),
            ),
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          "Software Update",
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : const Color(0xFF1E293B),
            letterSpacing: 0.3,
          ),
        ),
        centerTitle: true,
        actions: [
          Consumer<UpdateProvider>(
            builder: (context, provider, _) {
              return IconButton(
                icon: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.black.withValues(alpha: 0.05),
                    shape: BoxShape.circle,
                  ),
                  child: provider.isChecking
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF2AABEE)),
                        )
                      : Icon(
                          Icons.refresh_rounded,
                          size: 20,
                          color: isDark ? Colors.white : const Color(0xFF1E293B),
                        ),
                ),
                tooltip: "Check for Updates",
                onPressed: provider.isDownloading || provider.isChecking
                    ? null
                    : () => provider.checkForUpdates(force: true),
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(gradient: bgGradient),
        child: SafeArea(
          child: Consumer<UpdateProvider>(
            builder: (context, provider, _) {
              return ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: [
                  _buildAppHeroHeader(context, isDark),
                  const SizedBox(height: 18),
                  _buildMainStatusSection(context, provider, isDark),
                  const SizedBox(height: 20),
                  _buildCustomDirectLinkSection(context, provider, isDark),
                  const SizedBox(height: 20),
                  _buildUpdateSettingsSection(context, provider, isDark),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // ── Hero Header: App Identity & Current Version ───────────────────────────
  Widget _buildAppHeroHeader(BuildContext context, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B).withValues(alpha: 0.7) : Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.05),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              AnimatedBuilder(
                animation: _animController,
                builder: (context, child) {
                  return Container(
                    width: 86 + (_animController.value * 6),
                    height: 86 + (_animController.value * 6),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          const Color(0xFF2AABEE).withValues(alpha: 0.35 * (1 - _animController.value * 0.4)),
                          const Color(0xFF6366F1).withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  );
                },
              ),
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: const LinearGradient(
                    colors: [Color(0xFF2AABEE), Color(0xFF6366F1)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF2AABEE).withValues(alpha: 0.4),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: Image.asset(
                    'assets/images/app_logo.png',
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => const Icon(
                      Icons.system_update_alt_rounded,
                      color: Colors.white,
                      size: 40,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            AppConstants.appName,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF2AABEE).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: const Color(0xFF2AABEE).withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.verified_rounded, size: 13, color: Color(0xFF2AABEE)),
                    const SizedBox(width: 5),
                    Text(
                      "Installed: v${AppConstants.appVersion}",
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF2AABEE),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  Platform.isAndroid ? "Android APK" : (Platform.isWindows ? "Windows 64-bit" : "Desktop"),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Main Status Section ───────────────────────────────────────────────────
  Widget _buildMainStatusSection(BuildContext context, UpdateProvider provider, bool isDark) {
    switch (provider.state) {
      case UpdateProcessState.checking:
        return _buildCheckingCard(context, isDark);
      case UpdateProcessState.downloading:
        return _buildDownloadingCard(context, provider, isDark);
      case UpdateProcessState.downloadCompleted:
      case UpdateProcessState.installing:
        return _buildDownloadCompletedCard(context, provider, isDark);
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

  // 1. Idle Card
  Widget _buildIdleCard(BuildContext context, UpdateProvider provider, bool isDark) {
    return _buildGlassCard(
      isDark: isDark,
      child: Column(
        children: [
          const Icon(Icons.cloud_sync_rounded, size: 48, color: Color(0xFF2AABEE)),
          const SizedBox(height: 12),
          Text(
            "Check for New Versions",
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "Get the latest features, improvements, and direct APK updates.",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white60 : Colors.black54,
            ),
          ),
          const SizedBox(height: 18),
          _buildActionButton(
            label: "Check for Updates",
            icon: Icons.search_rounded,
            onTap: () => provider.checkForUpdates(force: true),
          ),
        ],
      ),
    );
  }

  // 2. Checking Card
  Widget _buildCheckingCard(BuildContext context, bool isDark) {
    return _buildGlassCard(
      isDark: isDark,
      child: Column(
        children: [
          const SizedBox(height: 8),
          SizedBox(
            width: 52,
            height: 52,
            child: Stack(
              alignment: Alignment.center,
              children: [
                const CircularProgressIndicator(
                  strokeWidth: 3.5,
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF2AABEE)),
                ),
                Icon(
                  Icons.sync_rounded,
                  color: const Color(0xFF2AABEE).withValues(alpha: 0.9),
                  size: 26,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            "Checking for Updates...",
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "Connecting to GitHub releases & direct servers...",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white60 : Colors.black54,
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  // 3. Up to Date Card
  Widget _buildUpToDateCard(BuildContext context, UpdateProvider provider, bool isDark) {
    return _buildGlassCard(
      isDark: isDark,
      borderColor: const Color(0xFF10B981).withValues(alpha: 0.4),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF10B981).withValues(alpha: 0.15),
              border: Border.all(color: const Color(0xFF10B981), width: 1.5),
            ),
            child: const Icon(
              Icons.check_rounded,
              color: Color(0xFF10B981),
              size: 36,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            "Your App is Up to Date! 🎉",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "You are currently using the latest stable release (v${AppConstants.appVersion}).",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.access_time_rounded,
                  size: 14,
                  color: isDark ? Colors.white54 : Colors.black45,
                ),
                const SizedBox(width: 6),
                Text(
                  "Last checked: ${_formatDateTime(provider.lastCheckedTime)}",
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _buildActionButton(
            label: "Check Again",
            icon: Icons.refresh_rounded,
            isSecondary: true,
            onTap: () => provider.checkForUpdates(force: true),
          ),
        ],
      ),
    );
  }

  // 4. Update Available Card
  Widget _buildUpdateAvailableCard(BuildContext context, UpdateProvider provider, bool isDark) {
    final update = provider.latestUpdate!;
    final notesLines = update.cleanNotesLines;

    return _buildGlassCard(
      isDark: isDark,
      borderColor: const Color(0xFF2AABEE).withValues(alpha: 0.6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF2AABEE), Color(0xFF6366F1)],
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.rocket_launch_rounded, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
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
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.5)),
                          ),
                          child: const Text(
                            "NEW",
                            style: TextStyle(
                              color: Color(0xFF10B981),
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      update.title,
                      style: TextStyle(
                        fontSize: 12.5,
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
          const SizedBox(height: 14),

          // Meta specs row (Size, Date, Format)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildInfoColumn("File Size", update.formattedSize, Icons.folder_zip_outlined, isDark),
                Container(width: 1, height: 24, color: isDark ? Colors.white12 : Colors.black12),
                _buildInfoColumn("Released", update.formattedDate, Icons.calendar_today_outlined, isDark),
                Container(width: 1, height: 24, color: isDark ? Colors.white12 : Colors.black12),
                _buildInfoColumn("Package", Platform.isAndroid ? "APK" : "EXE", Icons.android_rounded, isDark),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Release Notes / Changelog
          Text(
            "What's New in this Version:",
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A).withValues(alpha: 0.6) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.06),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: notesLines.map((note) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3.5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 4, right: 8),
                        child: Icon(Icons.check_circle_outline_rounded, size: 14, color: Color(0xFF2AABEE)),
                      ),
                      Expanded(
                        child: Text(
                          note,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isDark ? Colors.white70 : const Color(0xFF334155),
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 20),

          // Primary Direct Download & Install Button
          _buildActionButton(
            label: "Download & Install Update",
            icon: Icons.download_rounded,
            onTap: () => provider.startDownload(),
          ),
          const SizedBox(height: 10),

          // Secondary Browser Download Fallback
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  icon: const Icon(Icons.open_in_browser_rounded, size: 16),
                  label: const Text("Open in Browser", style: TextStyle(fontSize: 12.5)),
                  style: TextButton.styleFrom(
                    foregroundColor: isDark ? Colors.white60 : Colors.black54,
                    padding: const EdgeInsets.symmetric(vertical: 10),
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
                  icon: const Icon(Icons.visibility_off_outlined, size: 16),
                  label: const Text("Skip Version", style: TextStyle(fontSize: 12.5)),
                  style: TextButton.styleFrom(
                    foregroundColor: isDark ? Colors.white60 : Colors.black54,
                    padding: const EdgeInsets.symmetric(vertical: 10),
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

  // 5. Downloading Card (Live Stream with Progress, Speed & Time Left)
  Widget _buildDownloadingCard(BuildContext context, UpdateProvider provider, bool isDark) {
    final progressPct = (provider.downloadProgress * 100).clamp(0.0, 100.0);
    final recMb = (provider.receivedBytes / (1024 * 1024)).toStringAsFixed(1);
    final totMb = provider.totalBytes > 0
        ? (provider.totalBytes / (1024 * 1024)).toStringAsFixed(1)
        : (provider.latestUpdate?.formattedSize ?? '?? MB');

    return _buildGlassCard(
      isDark: isDark,
      borderColor: const Color(0xFF2AABEE),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF2AABEE).withValues(alpha: 0.15),
                ),
                child: const Center(
                  child: Icon(Icons.downloading_rounded, color: Color(0xFF2AABEE), size: 24),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Downloading Update...",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      provider.latestUpdate?.downloadFileName ?? "Direct APK Package",
                      style: TextStyle(
                        fontSize: 12,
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
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF2AABEE),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Animated Linear Progress Bar
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: provider.downloadProgress > 0 ? provider.downloadProgress : null,
              minHeight: 12,
              backgroundColor: isDark ? Colors.white10 : Colors.black12,
              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF2AABEE)),
            ),
          ),
          const SizedBox(height: 14),

          // Speed, Transferred Bytes, and Estimated Time Remaining
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.speed_rounded, size: 14, color: Color(0xFF2AABEE)),
                  const SizedBox(width: 4),
                  Text(
                    provider.speedText,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                ],
              ),
              Text(
                "$recMb MB / $totMb",
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
              Row(
                children: [
                  const Icon(Icons.timer_outlined, size: 14, color: Color(0xFF2AABEE)),
                  const SizedBox(width: 4),
                  Text(
                    provider.timeRemaining,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Cancel Download Button
          OutlinedButton.icon(
            icon: const Icon(Icons.close_rounded, size: 18, color: Color(0xFFEF4444)),
            label: const Text(
              "Cancel Download",
              style: TextStyle(color: Color(0xFFEF4444), fontWeight: FontWeight.bold),
            ),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Color(0xFFEF4444), width: 1.2),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () => provider.cancelDownload(),
          ),
        ],
      ),
    );
  }

  // 6. Download Completed / Ready to Install Card
  Widget _buildDownloadCompletedCard(BuildContext context, UpdateProvider provider, bool isDark) {
    final isInstalling = provider.state == UpdateProcessState.installing;

    return _buildGlassCard(
      isDark: isDark,
      borderColor: const Color(0xFF10B981).withValues(alpha: 0.7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF10B981).withValues(alpha: 0.2),
                ),
                child: const Center(
                  child: Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 30),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Update Ready to Install! 🚀",
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF10B981),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "APK downloaded and verified successfully.",
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // File path info box
          if (provider.downloadedFilePath != null)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.03),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.insert_drive_file_outlined, size: 16, color: Color(0xFF2AABEE)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      provider.downloadedFilePath!,
                      style: TextStyle(
                        fontSize: 11.5,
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
          const SizedBox(height: 16),

          // Big Install Button
          _buildActionButton(
            label: isInstalling ? "Opening Installer..." : "Install Update Now",
            icon: isInstalling ? Icons.hourglass_top_rounded : Icons.system_update_rounded,
            gradientColors: const [Color(0xFF10B981), Color(0xFF059669)],
            onTap: isInstalling ? null : () => provider.installDownloadedUpdate(),
          ),
          const SizedBox(height: 8),

          Text(
            "Note: Android will launch the package installer. Your settings and data will remain safe.",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              color: isDark ? Colors.white54 : Colors.black45,
            ),
          ),
          const SizedBox(height: 12),

          // Re-download button
          Center(
            child: TextButton.icon(
              icon: const Icon(Icons.replay_rounded, size: 16),
              label: const Text("Re-download Package", style: TextStyle(fontSize: 12)),
              style: TextButton.styleFrom(
                foregroundColor: isDark ? Colors.white54 : Colors.black54,
              ),
              onPressed: () => provider.startDownload(),
            ),
          ),
        ],
      ),
    );
  }

  // 7. Error Card
  Widget _buildErrorCard(BuildContext context, UpdateProvider provider, bool isDark) {
    return _buildGlassCard(
      isDark: isDark,
      borderColor: const Color(0xFFEF4444).withValues(alpha: 0.5),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFFEF4444).withValues(alpha: 0.15),
            ),
            child: const Icon(Icons.error_outline_rounded, color: Color(0xFFEF4444), size: 30),
          ),
          const SizedBox(height: 12),
          Text(
            "Update Check Failed",
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            provider.errorMessage ?? "An unexpected error occurred while checking updates.",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              color: isDark ? Colors.white60 : Colors.black54,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _buildActionButton(
                  label: "Try Again",
                  icon: Icons.refresh_rounded,
                  onTap: () => provider.checkForUpdates(force: true),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildActionButton(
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

  // ── Custom Direct APK Link Card ───────────────────────────────────────────
  Widget _buildCustomDirectLinkSection(BuildContext context, UpdateProvider provider, bool isDark) {
    return _buildGlassCard(
      isDark: isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              setState(() {
                _showCustomLinkField = !_showCustomLinkField;
              });
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.link_rounded, color: Color(0xFF6366F1), size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Direct APK Link Downloader",
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          "Download & install from custom URL or direct mirror",
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.white60 : Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _showCustomLinkField ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ],
              ),
            ),
          ),
          if (_showCustomLinkField) ...[
            const SizedBox(height: 14),
            TextField(
              controller: _customUrlController,
              style: TextStyle(fontSize: 13, color: isDark ? Colors.white : Colors.black),
              decoration: InputDecoration(
                hintText: "https://domain.com/path/to/update.apk",
                hintStyle: TextStyle(fontSize: 12, color: isDark ? Colors.white38 : Colors.black38),
                prefixIcon: const Icon(Icons.download_for_offline_rounded, size: 20, color: Color(0xFF6366F1)),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.clear_rounded, size: 18),
                  onPressed: () => _customUrlController.clear(),
                ),
                filled: true,
                fillColor: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(
                    color: isDark ? Colors.white12 : Colors.black12,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFF6366F1), width: 1.5),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
            const SizedBox(height: 12),
            _buildActionButton(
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

  // ── Update Settings Card ──────────────────────────────────────────────────
  Widget _buildUpdateSettingsSection(BuildContext context, UpdateProvider provider, bool isDark) {
    return _buildGlassCard(
      isDark: isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.tune_rounded, size: 20, color: Color(0xFF2AABEE)),
              const SizedBox(width: 8),
              Text(
                "Update Preferences",
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              "Check for Updates on Launch",
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            subtitle: Text(
              "Automatically notify when a new release is published",
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
            activeTrackColor: const Color(0xFF2AABEE).withValues(alpha: 0.5),
            activeThumbColor: const Color(0xFF2AABEE),
            value: provider.autoCheckEnabled,
            onChanged: (val) => provider.toggleAutoCheck(val),
          ),
          Divider(color: isDark ? Colors.white10 : Colors.black12, height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Update Source",
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
              Text(
                "${AppConstants.githubOwner}/${AppConstants.githubRepo}",
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Helper Widgets ────────────────────────────────────────────────────────
  Widget _buildGlassCard({
    required Widget child,
    required bool isDark,
    Color? borderColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B).withValues(alpha: 0.8) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: borderColor ?? (isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06)),
          width: borderColor != null ? 1.2 : 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _buildInfoColumn(String title, String value, IconData icon, bool isDark) {
    return Column(
      children: [
        Icon(icon, size: 16, color: const Color(0xFF2AABEE)),
        const SizedBox(height: 4),
        Text(
          title,
          style: TextStyle(
            fontSize: 10.5,
            color: isDark ? Colors.white54 : Colors.black45,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required String label,
    required IconData icon,
    VoidCallback? onTap,
    List<Color>? gradientColors,
    bool isSecondary = false,
  }) {
    if (isSecondary) {
      return OutlinedButton.icon(
        icon: Icon(icon, size: 18, color: const Color(0xFF2AABEE)),
        label: Text(
          label,
          style: const TextStyle(
            color: Color(0xFF2AABEE),
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: Color(0xFF2AABEE), width: 1.2),
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        onPressed: onTap,
      );
    }

    final colors = gradientColors ?? const [Color(0xFF2AABEE), Color(0xFF0088CC)];

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          colors: onTap == null ? [Colors.grey, Colors.grey] : colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: onTap == null
            ? null
            : [
                BoxShadow(
                  color: colors.first.withValues(alpha: 0.35),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.3,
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

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../services/cloudflare_db_service.dart';
import '../../models/album_model.dart';
import '../../models/link_model.dart';
import '../../models/coupon_model.dart';
import '../../models/wallet_model.dart';
import '../../providers/album_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/link_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../providers/coupon_provider.dart';
import '../../services/r2_storage_service.dart';
import '../../services/razorpay_service.dart';
import '../../utils/constants.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/custom_text_field.dart';
import '../../widgets/in_app_notification.dart';
import '../albums/album_detail_screen.dart';
import 'admin_hotpic_cdn_screen.dart';
import 'admin_plugins_control_screen.dart';
import 'admin_stickers_gifs_screen.dart';
import 'admin_app_version_screen.dart';
import '../../utils/back_to_top_helper.dart';

/// Helper to pop screen safely without crashing if stack is empty
void _safePop(BuildContext context) {
  if (BackToTopHelper.maybeScrollToTop(context)) {
    return;
  }
  final navigator = Navigator.of(context);
  if (navigator.canPop()) {
    navigator.pop();
  }
}

class AdminPanelScreen extends StatefulWidget {
  final bool isAdminUnlocked;
  const AdminPanelScreen({super.key, this.isAdminUnlocked = false});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  bool _isR2Enabled = false;
  bool _isLoadingR2Status = true;
  late bool _unlockedState;

  @override
  void initState() {
    super.initState();
    _unlockedState = widget.isAdminUnlocked;
    _checkR2Status();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<WalletProvider>().listenToAdminWithdrawals();
    });
  }

  Future<void> _checkR2Status() async {
    final config = await R2StorageService.getConfig();
    if (mounted) {
      setState(() {
        _isR2Enabled = config.isEnabled && config.isValid;
        _isLoadingR2Status = false;
      });
    }
  }

  void _showPinUnlockDialog() {
    final pinController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.lock_open_rounded, color: AppColors.secondary, size: 22),
            const SizedBox(width: 8),
            const Text("Unlock Admin Console", style: TextStyle(color: Colors.white, fontSize: 16)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Enter 4-digit Admin Master PIN:", style: TextStyle(color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 12),
            TextField(
              controller: pinController,
              autofocus: true,
              keyboardType: TextInputType.number,
              obscureText: true,
              style: const TextStyle(color: Colors.white, letterSpacing: 6, fontSize: 18, fontWeight: FontWeight.bold),
              decoration: InputDecoration(
                hintText: "••••",
                hintStyle: TextStyle(color: AppColors.textMuted),
                filled: true,
                fillColor: AppColors.background,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppColors.glassBorder)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text("Cancel", style: TextStyle(color: AppColors.textSecondary))),
          ElevatedButton(
            onPressed: () {
              final pin = pinController.text.trim();
              if (pin == '9900' || pin == '0000') {
                Navigator.pop(ctx);
                setState(() => _unlockedState = true);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("✅ Admin Console Unlocked!"), backgroundColor: Colors.green),
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("❌ Invalid Admin PIN"), backgroundColor: Colors.red),
                );
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.secondary, foregroundColor: Colors.black),
            child: const Text("Unlock"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProv = context.watch<AuthProvider>();
    final user = authProv.userModel;
    final isAdmin = _unlockedState || authProv.isAdmin;

    if (!isAdmin) {
      return PopScope(
        canPop: true,
        child: Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            title: const Text("Admin Access"),
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: () => _safePop(context),
            ),
          ),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.admin_panel_settings_rounded,
                      size: 64, color: AppColors.danger),
                  const SizedBox(height: 16),
                  Text(
                    "Access Restricted",
                    style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "Log in with jupiterbania009@gmail.com or enter Master Admin PIN to access the management console.",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: _showPinUnlockDialog,
                    icon: const Icon(Icons.key_rounded, size: 18),
                    label: const Text("Unlock with Admin PIN (9900)"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.secondary,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final linkProvider = context.watch<LinkProvider>();
    final albumProvider = context.watch<AlbumProvider>();

    final totalAlbums =
        albumProvider.userAlbums.length + albumProvider.publicAlbums.length;
    final totalLinks =
        linkProvider.publicLinks.length + linkProvider.uploadedLinks.length;

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _safePop(context);
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
            onPressed: () => _safePop(context),
          ),
          title: Row(
            children: [
              Icon(Icons.shield_rounded, color: Colors.amber, size: 22),
              SizedBox(width: 10),
              Text(
                "Admin Control Panel",
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            ],
          ),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Admin Superadmin Welcome Banner
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.primary.withValues(alpha: 0.85),
                      AppColors.surface,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.glassBorder),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.amber, width: 1.5),
                      ),
                      child: const Icon(Icons.verified_user_rounded,
                          color: Colors.amber, size: 28),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                user.displayName.isNotEmpty
                                    ? user.displayName
                                    : "Admin",
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.amber.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: Colors.amber, width: 0.8),
                                ),
                                child: const Text(
                                  "SUPERADMIN",
                                  style: TextStyle(
                                    color: Colors.amber,
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            user.email,
                            style: TextStyle(
                                color: AppColors.textMuted, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              Row(
                children: [
                  Icon(Icons.dashboard_rounded,
                      color: AppColors.primaryLight, size: 18),
                  SizedBox(width: 8),
                  Text(
                    "Admin Management Modules",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 2x2 Feature Cards Grid
              Row(
                children: [
                  // 1. Cloudflare R2 Card
                  Expanded(
                    child: _AdminBigCard(
                      title: "Cloudflare R2",
                      subtitle: "Upload & CDN Config",
                      icon: Icons.cloud_upload_rounded,
                      badgeText: _isLoadingR2Status
                          ? "Checking..."
                          : (_isR2Enabled ? "R2 Active" : "Config R2"),
                      gradientColors: const [Color(0xFF6D28D9), Color(0xFF4F46E5)],
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AdminR2ConfigScreen(),
                          ),
                        );
                        _checkR2Status();
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  // 2. Manage Albums Card
                  Expanded(
                    child: _AdminBigCard(
                      title: "Manage Albums",
                      subtitle: "$totalAlbums Collections",
                      icon: Icons.folder_special_rounded,
                      badgeText: "Public & Private",
                      gradientColors: const [Color(0xFFC2410C), Color(0xFFEA580C)],
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AdminAlbumsScreen(),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  // 3. Manage Links Card
                  Expanded(
                    child: _AdminBigCard(
                      title: "Manage Links",
                      subtitle: "$totalLinks System Links",
                      icon: Icons.link_rounded,
                      badgeText: "Streams & Links",
                      gradientColors: const [Color(0xFF1E40AF), Color(0xFF0284C7)],
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AdminLinksScreen(),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  // 4. System Overview Card
                  Expanded(
                    child: _AdminBigCard(
                      title: "Overview",
                      subtitle: "Stats & Analytics",
                      icon: Icons.analytics_rounded,
                      badgeText: "Live Metrics",
                      gradientColors: const [Color(0xFF047857), Color(0xFF10B981)],
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AdminOverviewScreen(),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  // 5. Razorpay Config Card
                  Expanded(
                    child: _AdminBigCard(
                      title: "Razorpay Config",
                      subtitle: "Payment Gateway",
                      icon: Icons.payment_rounded,
                      badgeText: "API Keys",
                      gradientColors: const [Color(0xFFD97706), Color(0xFFB45309)],
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AdminRazorpayScreen(),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  // 6. User Wallets & Withdrawals Card
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        final walletProvider = context.watch<WalletProvider>();
                        final pendingCount = walletProvider.allAdminWithdrawals
                            .where((w) => w.status == 'pending')
                            .length;
                        final badgeText = pendingCount > 0
                            ? "🔴 $pendingCount Pending"
                            : "Withdrawals";
                        return _AdminBigCard(
                          title: "Wallets & Payouts",
                          subtitle: "User Earnings & Credit",
                          icon: Icons.account_balance_wallet_rounded,
                          badgeText: badgeText,
                          alertCount: pendingCount,
                          gradientColors: const [Color(0xFF7C3AED), Color(0xFF5B21B6)],
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const AdminWalletsScreen(),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  // 7. Admin Global Coupons Card
                  Expanded(
                    child: _AdminBigCard(
                      title: "Admin Coupons",
                      subtitle: "Global Offers (AM...)",
                      icon: Icons.local_offer_rounded,
                      badgeText: "App-wide Discount",
                      gradientColors: const [Color(0xFFBE185D), Color(0xFF9D174D)],
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AdminCouponsScreen(),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  // 8. Feedbacks & User Reports Card
                  Expanded(
                    child: StreamBuilder<List<Map<String, dynamic>>>(
                      stream: CloudflareDbService.instance.getFeedbacksStream(),
                      builder: (context, snapshot) {
                        final list = snapshot.data ?? [];
                        final pendingCount = list.where((f) => (f['status'] ?? 'Pending') == 'Pending').length;
                        final badgeText = pendingCount > 0 ? "🔴 $pendingCount New" : "${list.length} Total";
                        return _AdminBigCard(
                          title: "User Feedbacks",
                          subtitle: "Reports & Issues",
                          icon: Icons.feedback_rounded,
                          badgeText: badgeText,
                          alertCount: pendingCount,
                          gradientColors: const [Color(0xFFE11D48), Color(0xFF991B1B)],
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const AdminFeedbacksScreen(),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  // 9. Failed Stream Reports Card
                  Expanded(
                    child: StreamBuilder<List<Map<String, dynamic>>>(
                      stream: CloudflareDbService.instance.getFailedPlaybackReportsStream(),
                      builder: (context, snapshot) {
                        final list = snapshot.data ?? [];
                        final unresolvedCount = list.where((f) => (f['status'] ?? 'Unresolved') == 'Unresolved').length;
                        final badgeText = unresolvedCount > 0 ? "🔴 $unresolvedCount Broken" : "${list.length} Total";
                        return _AdminBigCard(
                          title: "Failed Stream Reports",
                          subtitle: "Broken Link Alerts",
                          icon: Icons.report_problem_rounded,
                          badgeText: badgeText,
                          alertCount: unresolvedCount,
                          gradientColors: const [Color(0xFFDC2626), Color(0xFF991B1B)],
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const AdminPlaybackFailuresScreen(),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  // 10. HotPic CDN & Playing Domain Card
                  Expanded(
                    child: _AdminBigCard(
                      title: "HotPic CDN Domains",
                      subtitle: "Playing Domain & Mirrors",
                      icon: Icons.dns_rounded,
                      badgeText: "Live Sync",
                      gradientColors: const [Color(0xFF0D9488), Color(0xFF059669)],
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AdminHotPicCdnScreen(),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  // 11. Plugins & Extensions Manager Card
                  Expanded(
                    child: _AdminBigCard(
                      title: "Plugins & Extensions",
                      subtitle: "Git Store, Rules & Moderation",
                      icon: Icons.extension_rounded,
                      badgeText: "Git Store",
                      gradientColors: const [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AdminPluginsControlScreen(),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  // 12. Stickers & GIFs Hub Card
                  Expanded(
                    child: _AdminBigCard(
                      title: "Stickers & GIFs",
                      subtitle: "Animated Packs & Catalog",
                      icon: Icons.sticky_note_2_rounded,
                      badgeText: "Chat Assets",
                      gradientColors: const [Color(0xFFEC4899), Color(0xFFD946EF)],
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AdminStickersGifsScreen(),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  // 13. App Version & Force Update Control Card
                  Expanded(
                    child: FutureBuilder<Map<String, String>>(
                      future: CloudflareDbService.instance.getAppSettings(),
                      builder: (context, snapshot) {
                        final minVer = (snapshot.data?['min_version_required'] ?? '1.0.0').trim();
                        final latestVer = (snapshot.data?['latest_version'] ?? AppConstants.appVersion).trim();
                        return _AdminBigCard(
                          title: "App Version Control",
                          subtitle: "Min: v$minVer • Latest: v$latestVer",
                          icon: Icons.system_update_rounded,
                          badgeText: "Force & Flexible",
                          gradientColors: const [Color(0xFFF59E0B), Color(0xFFD97706)],
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const AdminAppVersionScreen(),
                              ),
                            );
                            setState(() {});
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── 1. Cloudflare R2 Storage Configuration Screen ────────────────────────────
class AdminR2ConfigScreen extends StatefulWidget {
  const AdminR2ConfigScreen({super.key});

  @override
  State<AdminR2ConfigScreen> createState() => _AdminR2ConfigScreenState();
}

class _AdminR2ConfigScreenState extends State<AdminR2ConfigScreen> {
  final _accountIdController = TextEditingController();
  final _accessKeyIdController = TextEditingController();
  final _secretAccessKeyController = TextEditingController();
  final _bucketNameController = TextEditingController();
  final _publicDomainController = TextEditingController();
  bool _isR2Enabled = false;
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  Future<void> _loadConfig() async {
    final config = await R2StorageService.getConfig();
    if (mounted) {
      setState(() {
        _accountIdController.text = config.accountId;
        _accessKeyIdController.text = config.accessKeyId;
        _secretAccessKeyController.text = config.secretAccessKey;
        _bucketNameController.text = config.bucketName;
        _publicDomainController.text = config.publicDomain;
        _isR2Enabled = config.isEnabled;
        _isLoading = false;
      });
    }
  }

  Future<void> _saveConfig() async {
    setState(() => _isSaving = true);
    try {
      final config = R2ConfigModel(
        accountId: _accountIdController.text.trim(),
        accessKeyId: _accessKeyIdController.text.trim(),
        secretAccessKey: _secretAccessKeyController.text.trim(),
        bucketName: _bucketNameController.text.trim(),
        publicDomain: _publicDomainController.text.trim(),
        isEnabled: _isR2Enabled,
      );

      await R2StorageService.saveConfig(config);

      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Cloudflare R2 Settings Saved Successfully!"),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Failed to save R2 config: $e"),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _accountIdController.dispose();
    _accessKeyIdController.dispose();
    _secretAccessKeyController.dispose();
    _bucketNameController.dispose();
    _publicDomainController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _safePop(context);
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          leading: IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
            onPressed: () => _safePop(context),
          ),
          title: Row(
            children: [
              Icon(Icons.cloud_upload_rounded,
                  color: AppColors.primaryLight, size: 20),
              SizedBox(width: 8),
              Text("Cloudflare R2 Configuration"),
            ],
          ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.glassBorder),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.cloud_done_rounded,
                                color: AppColors.primaryLight, size: 24),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  "Cloudflare R2 Storage",
                                  style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  "Configure bucket keys for uploading album covers & media assets.",
                                  style: TextStyle(
                                      color: AppColors.textMuted, fontSize: 11.5),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    CustomTextField(
                      controller: _accountIdController,
                      label: "Cloudflare Account ID",
                      hint: "e.g. 8a7b6c5d4e3f2a1b",
                      prefixIcon: Icons.badge_rounded,
                    ),
                    const SizedBox(height: 14),

                    CustomTextField(
                      controller: _accessKeyIdController,
                      label: "R2 Access Key ID",
                      hint: "e.g. 7c8d9e0f...",
                      prefixIcon: Icons.key_rounded,
                    ),
                    const SizedBox(height: 14),

                    CustomTextField(
                      controller: _secretAccessKeyController,
                      label: "R2 Secret Access Key",
                      hint: "e.g. 1a2b3c4d5e6f7a...",
                      prefixIcon: Icons.lock_rounded,
                    ),
                    const SizedBox(height: 14),

                    CustomTextField(
                      controller: _bucketNameController,
                      label: "R2 Bucket Name",
                      hint: "e.g. linkstream-storage",
                      prefixIcon: Icons.storage_rounded,
                    ),
                    const SizedBox(height: 14),

                    CustomTextField(
                      controller: _publicDomainController,
                      label: "Public Domain / CDN Base URL",
                      hint: "e.g. https://pub-xxxx.r2.dev or https://cdn.mysite.com",
                      prefixIcon: Icons.public_rounded,
                    ),
                    const SizedBox(height: 16),

                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.glassBorder),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.power_settings_new_rounded,
                                  color: AppColors.successGreen, size: 20),
                              SizedBox(width: 10),
                              Text(
                                "Enable R2 Cloud Storage",
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ),
                          Switch(
                            value: _isR2Enabled,
                            activeThumbColor: AppColors.primaryLight,
                            onChanged: (val) => setState(() => _isR2Enabled = val),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    PrimaryGradientButton(
                      text: "Save R2 Configuration",
                      icon: Icons.save_rounded,
                      isLoading: _isSaving,
                      onPressed: _saveConfig,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

// ── 2. Manage Albums Screen ───────────────────────────────────────────────────
class AdminAlbumsScreen extends StatelessWidget {
  const AdminAlbumsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final albumProvider = context.watch<AlbumProvider>();

    final Set<String> seen = {};
    final List<AlbumModel> uniqueAlbums = [];
    for (final a in [...albumProvider.userAlbums, ...albumProvider.publicAlbums]) {
      if (!seen.contains(a.id)) {
        seen.add(a.id);
        uniqueAlbums.add(a);
      }
    }
    uniqueAlbums.sort((a, b) {
      final orderCompare = a.sortOrder.compareTo(b.sortOrder);
      if (orderCompare != 0) return orderCompare;
      return b.createdAt.compareTo(a.createdAt);
    });

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _safePop(context);
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          leading: IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
            onPressed: () => _safePop(context),
          ),
          title: Text("Manage Albums (${uniqueAlbums.length})"),
          actions: [
            if (uniqueAlbums.isNotEmpty)
              TextButton.icon(
                icon: Icon(Icons.low_priority_rounded, color: AppColors.primaryLight, size: 18),
                label: Text("Set Sequence", style: TextStyle(color: AppColors.primaryLight, fontWeight: FontWeight.bold, fontSize: 12.5)),
                onPressed: () => _showReorderAlbumsSheet(context, uniqueAlbums),
              ),
            const SizedBox(width: 8),
          ],
        ),
        body: uniqueAlbums.isEmpty
            ? Center(
                child: Text("No albums registered in the system.",
                    style: TextStyle(color: AppColors.textMuted)),
              )
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: uniqueAlbums.length,
                itemBuilder: (context, index) {
                  final album = uniqueAlbums[index];
                  final rank = index + 1;
                  return Card(
                    color: AppColors.surface,
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: AppColors.glassBorder)),
                    child: ListTile(
                      leading: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: rank == 1
                              ? Colors.amber.withValues(alpha: 0.2)
                              : AppColors.primary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: rank == 1 ? Colors.amber : AppColors.primaryLight.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          "#$rank",
                          style: TextStyle(
                            color: rank == 1 ? Colors.amber : AppColors.primaryLight,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(
                              album.title,
                              style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.bold),
                            ),
                          ),
                          if (album.isPaid)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              margin: const EdgeInsets.only(left: 6),
                              decoration: BoxDecoration(
                                color: Colors.green.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                "₹${album.price.toInt()}",
                                style: const TextStyle(color: Colors.green, fontSize: 10, fontWeight: FontWeight.bold),
                              ),
                            ),
                        ],
                      ),
                      subtitle: Text(
                          "By ${album.userName} • ${album.linkIds.length} links • ${album.isPublic ? 'Public' : 'Private'}",
                          style: TextStyle(
                              color: AppColors.textMuted, fontSize: 11)),
                      trailing: IconButton(
                        icon: Icon(Icons.delete_outline_rounded,
                            color: AppColors.danger),
                        onPressed: () async {
                          await albumProvider.deleteAlbum(album.id);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text("Album deleted by Admin.")),
                            );
                          }
                        },
                      ),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => AlbumDetailScreen(album: album),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
      ),
    );
  }

  void _showReorderAlbumsSheet(BuildContext context, List<AlbumModel> originalList) {
    List<AlbumModel> reorderedList = List.from(originalList);
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            return Container(
              height: MediaQuery.of(modalCtx).size.height * 0.85,
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  // BottomSheet Handle Bar
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: AppColors.textMuted.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      const Icon(Icons.reorder_rounded, color: Colors.amber, size: 22),
                      const SizedBox(width: 8),
                      Text(
                        "Set Album Sequence (#1 Top Order)",
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: Icon(Icons.close_rounded, color: AppColors.textMuted),
                        onPressed: () => Navigator.pop(modalCtx),
                      ),
                    ],
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      "Drag handles or use ▲ ▼ buttons to select which album appears 1st (Top), 2nd, 3rd to all users.",
                      style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ReorderableListView.builder(
                      itemCount: reorderedList.length,
                      onReorderItem: (oldIndex, newIndex) {
                        setModalState(() {
                          final item = reorderedList.removeAt(oldIndex);
                          reorderedList.insert(newIndex, item);
                        });
                      },
                      itemBuilder: (context, index) {
                        final album = reorderedList[index];
                        final rank = index + 1;
                        return Container(
                          key: ValueKey(album.id),
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: rank == 1
                                ? Colors.amber.withValues(alpha: 0.12)
                                : AppColors.background,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: rank == 1
                                  ? Colors.amber.withValues(alpha: 0.5)
                                  : AppColors.glassBorder,
                            ),
                          ),
                          child: Row(
                            children: [
                              // Rank Chip
                              Container(
                                width: 50,
                                height: 32,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: rank == 1 ? Colors.amber : AppColors.primary,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  rank == 1 ? "#1 TOP" : "#$rank",
                                  style: TextStyle(
                                    color: rank == 1 ? Colors.black : Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: rank == 1 ? 10 : 12,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      album.title,
                                      style: TextStyle(
                                        color: AppColors.textPrimary,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13.5,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      "By ${album.userName} • ${album.linkIds.length} links ${album.isPaid ? '• ₹${album.price.toInt()}' : ''}",
                                      style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                              // Quick Move Up / Move Down buttons
                              IconButton(
                                icon: Icon(Icons.arrow_upward_rounded, size: 18, color: AppColors.primaryLight),
                                onPressed: index == 0
                                    ? null
                                    : () {
                                        setModalState(() {
                                          final item = reorderedList.removeAt(index);
                                          reorderedList.insert(index - 1, item);
                                        });
                                      },
                              ),
                              IconButton(
                                icon: Icon(Icons.arrow_downward_rounded, size: 18, color: AppColors.primaryLight),
                                onPressed: index == reorderedList.length - 1
                                    ? null
                                    : () {
                                        setModalState(() {
                                          final item = reorderedList.removeAt(index);
                                          reorderedList.insert(index + 1, item);
                                        });
                                      },
                              ),
                              // Drag Handle
                              ReorderableDragStartListener(
                                index: index,
                                child: Padding(
                                  padding: EdgeInsets.all(8.0),
                                  child: Icon(Icons.drag_handle_rounded, color: AppColors.textMuted),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: isSaving
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                          : const Icon(Icons.save_rounded, color: Colors.black),
                      label: Text(
                        isSaving ? "Saving Sequence..." : "Save Sequence (#1 Top to #${reorderedList.length})",
                        style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.amber,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: isSaving
                          ? null
                          : () async {
                              setModalState(() => isSaving = true);
                              try {
                                final List<Map<String, dynamic>> orderMapList = [];
                                for (int i = 0; i < reorderedList.length; i++) {
                                  orderMapList.add({
                                    'id': reorderedList[i].id,
                                    'sortOrder': i,
                                  });
                                }
                                await context.read<AlbumProvider>().updateAlbumsSequence(orderMapList);
                                if (modalCtx.mounted) {
                                  Navigator.pop(modalCtx);
                                }
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text("✅ Custom Album sequence updated! #${reorderedList.first.title} is now #1 TOP."),
                                      backgroundColor: AppColors.success,
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                }
                              } catch (e) {
                                setModalState(() => isSaving = false);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text("Failed to save sequence: ${e.toString()}"), backgroundColor: AppColors.danger),
                                  );
                                }
                              }
                            },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

// ── 3. Manage Links Screen ────────────────────────────────────────────────────
class AdminLinksScreen extends StatefulWidget {
  const AdminLinksScreen({super.key});

  @override
  State<AdminLinksScreen> createState() => _AdminLinksScreenState();
}

class _AdminLinksScreenState extends State<AdminLinksScreen> {
  String _filter = "All"; // "All", "Public", "Private"
  final _searchController = TextEditingController();
  String _searchQuery = "";

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final linkProvider = context.watch<LinkProvider>();

    final links = [
      ...linkProvider.publicLinks,
      ...linkProvider.uploadedLinks,
      ...linkProvider.savedLinks,
    ];
    final Set<String> seen = {};
    final List<LinkModel> uniqueLinks = [];
    for (final l in links) {
      if (!seen.contains(l.id)) {
        seen.add(l.id);
        uniqueLinks.add(l);
      }
    }

    final filteredLinks = uniqueLinks.where((l) {
      final matchesFilter = _filter == "All"
          ? true
          : (_filter == "Public" ? l.isPublic : !l.isPublic);

      final matchesSearch = _searchQuery.isEmpty ||
          l.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          l.userName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          l.originalUrl.toLowerCase().contains(_searchQuery.toLowerCase());

      return matchesFilter && matchesSearch;
    }).toList();

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _safePop(context);
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          leading: IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
            onPressed: () => _safePop(context),
          ),
          title: Text("Manage Links (${filteredLinks.length}/${uniqueLinks.length})"),
        ),
        body: Column(
          children: [
            // Search & Filter Header Section
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              color: AppColors.surface,
              child: Column(
                children: [
                  // Search TextField
                  TextField(
                    controller: _searchController,
                    onChanged: (val) => setState(() => _searchQuery = val.trim()),
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: "Search by link title, owner or URL...",
                      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 13),
                      prefixIcon: Icon(Icons.search_rounded,
                          color: AppColors.textMuted, size: 18),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: Icon(Icons.clear_rounded,
                                  color: AppColors.textMuted, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = "");
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: AppColors.cardBg,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: AppColors.glassBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: AppColors.glassBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Filter Chips (All, Public, Private)
                  Row(
                    children: [
                      _FilterChip(
                        label: "All Links (${uniqueLinks.length})",
                        isSelected: _filter == "All",
                        onTap: () => setState(() => _filter = "All"),
                      ),
                      const SizedBox(width: 8),
                      _FilterChip(
                        label:
                            "Public (${uniqueLinks.where((l) => l.isPublic).length})",
                        isSelected: _filter == "Public",
                        color: AppColors.primaryLight,
                        onTap: () => setState(() => _filter = "Public"),
                      ),
                      const SizedBox(width: 8),
                      _FilterChip(
                        label:
                            "Private (${uniqueLinks.where((l) => !l.isPublic).length})",
                        isSelected: _filter == "Private",
                        color: AppColors.warningYellow,
                        onTap: () => setState(() => _filter = "Private"),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Links List View
            Expanded(
              child: filteredLinks.isEmpty
                  ? Center(
                      child: Text(
                        _searchQuery.isNotEmpty
                            ? "No links match '$_searchQuery'"
                            : "No $_filter links found.",
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: filteredLinks.length,
                      itemBuilder: (context, index) {
                        final link = filteredLinks[index];
                        return _AdminLinkCard(
                          link: link,
                          onToggleVisibility: () async {
                            final newIsPublic = !link.isPublic;
                            final updated = link.copyWith(isPublic: newIsPublic);
                            await linkProvider.updateLink(updated);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    newIsPublic
                                        ? "Shifted '${link.title}' to Public mode!"
                                        : "Shifted '${link.title}' to Private mode!",
                                  ),
                                  backgroundColor: newIsPublic
                                      ? AppColors.primary
                                      : AppColors.warningYellow,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          },
                          onDelete: () async {
                            await linkProvider.deleteLink(link.id);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text("Link '${link.title}' deleted by Admin."),
                                  backgroundColor: AppColors.danger,
                                ),
                              );
                            }
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final Color? color;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.isSelected,
    this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final activeColor = color ?? AppColors.primaryLight;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected
              ? activeColor.withValues(alpha: 0.2)
              : AppColors.cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? activeColor : AppColors.glassBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? activeColor : AppColors.textMuted,
            fontSize: 11.5,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}

class _AdminLinkCard extends StatelessWidget {
  final LinkModel link;
  final VoidCallback onToggleVisibility;
  final VoidCallback onDelete;

  const _AdminLinkCard({
    required this.link,
    required this.onToggleVisibility,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.glassBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Thumbnail / Icon
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.glassBorder),
                ),
                child: link.thumbnailUrl.isNotEmpty
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.network(
                          link.thumbnailUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              Icon(Icons.play_circle_rounded,
                                  color: AppColors.primaryLight, size: 24),
                        ),
                      )
                    : Icon(
                        link.isPublic
                            ? Icons.public_rounded
                            : Icons.lock_outline_rounded,
                        color: link.isPublic
                            ? AppColors.primaryLight
                            : AppColors.warningYellow,
                        size: 24,
                      ),
              ),
              const SizedBox(width: 12),

              // Title & Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      link.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "Owner: ${link.userName.isNotEmpty ? link.userName : 'Anonymous'} • ${link.category}",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      link.originalUrl,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.primaryLight.withValues(alpha: 0.8),
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(color: AppColors.glassBorder, height: 1),
          const SizedBox(height: 8),

          // Actions Row (Visibility Toggle Button + Delete)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Current Status Badge + Shift Toggle Button
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: (link.isPublic
                              ? AppColors.primaryLight
                              : AppColors.warningYellow)
                          .withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: (link.isPublic
                                ? AppColors.primaryLight
                                : AppColors.warningYellow)
                            .withValues(alpha: 0.5),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          link.isPublic
                              ? Icons.public_rounded
                              : Icons.lock_outline_rounded,
                          size: 12,
                          color: link.isPublic
                              ? AppColors.primaryLight
                              : AppColors.warningYellow,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          link.isPublic ? "PUBLIC" : "PRIVATE",
                          style: TextStyle(
                            color: link.isPublic
                                ? AppColors.primaryLight
                                : AppColors.warningYellow,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Admin Toggle Button: Shift to Private / Shift to Public
                  InkWell(
                    onTap: onToggleVisibility,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: link.isPublic
                            ? AppColors.warningYellow.withValues(alpha: 0.2)
                            : AppColors.primaryLight.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: link.isPublic
                              ? AppColors.warningYellow
                              : AppColors.primaryLight,
                          width: 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            link.isPublic
                                ? Icons.lock_rounded
                                : Icons.public_rounded,
                            size: 13,
                            color: link.isPublic
                                ? AppColors.warningYellow
                                : AppColors.primaryLight,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            link.isPublic ? "Shift to Private" : "Shift to Public",
                            style: TextStyle(
                              color: link.isPublic
                                  ? AppColors.warningYellow
                                  : AppColors.primaryLight,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              // Delete Link Action Button
              IconButton(
                icon: Icon(Icons.delete_outline_rounded,
                    color: AppColors.danger, size: 20),
                tooltip: "Delete Link",
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      backgroundColor: AppColors.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: AppColors.glassBorder),
                      ),
                      title: Text("Delete Link?",
                          style: TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.bold)),
                      content: Text(
                        "Are you sure you want to remove '${link.title}' from the system?",
                        style: TextStyle(
                            color: AppColors.textSecondary, fontSize: 13),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: Text("Cancel",
                              style: TextStyle(color: AppColors.textMuted)),
                        ),
                        ElevatedButton(
                          onPressed: () {
                            Navigator.pop(ctx);
                            onDelete();
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.danger,
                            foregroundColor: Colors.white,
                          ),
                          child: const Text("Delete"),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── 4. System Overview & Analytics Screen ────────────────────────────────────
class AdminOverviewScreen extends StatelessWidget {
  const AdminOverviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final linkProvider = context.watch<LinkProvider>();
    final albumProvider = context.watch<AlbumProvider>();

    final totalAlbums =
        albumProvider.userAlbums.length + albumProvider.publicAlbums.length;
    final totalLinks =
        linkProvider.publicLinks.length + linkProvider.uploadedLinks.length;

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _safePop(context);
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          leading: IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
            onPressed: () => _safePop(context),
          ),
          title: const Text("System Overview & Stats"),
        ),
        body: Padding(
          padding: const EdgeInsets.all(16.0),
          child: GridView.count(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            children: [
              _StatCard(
                title: "Total Albums",
                value: "$totalAlbums",
                icon: Icons.folder_special_rounded,
                color: Colors.purpleAccent,
              ),
              _StatCard(
                title: "Total Links",
                value: "$totalLinks",
                icon: Icons.link_rounded,
                color: AppColors.primaryLight,
              ),
              _StatCard(
                title: "Extracted MP4s",
                value: "${linkProvider.extractedVideos.length}",
                icon: Icons.flash_on_rounded,
                color: AppColors.successGreen,
              ),
              _StatCard(
                title: "Admin System",
                value: "Active",
                icon: Icons.verified_user_rounded,
                color: AppColors.secondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Big Feature Navigation Card Widget ───────────────────────────────────────
// ── Big Feature Navigation Card Widget ───────────────────────────────────────
class _AdminBigCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final String badgeText;
  final List<Color> gradientColors;
  final VoidCallback onTap;
  final int alertCount;

  const _AdminBigCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.badgeText,
    required this.gradientColors,
    required this.onTap,
    this.alertCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    final hasAlert = alertCount > 0;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.all(14),
        height: 125,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            colors: hasAlert
                ? [const Color(0xFFDC2626), const Color(0xFF991B1B)]
                : gradientColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(
            color: hasAlert ? Colors.amber : Colors.white.withValues(alpha: 0.22),
            width: hasAlert ? 1.5 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: hasAlert
                  ? Colors.redAccent.withValues(alpha: 0.6)
                  : gradientColors.first.withValues(alpha: 0.4),
              blurRadius: hasAlert ? 16 : 12,
              spreadRadius: hasAlert ? 1.0 : 0.0,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, color: Colors.white, size: 22),
                    ),
                    if (hasAlert)
                      Positioned(
                        top: -4,
                        right: -4,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.amber,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.black, width: 1.5),
                            boxShadow: const [
                              BoxShadow(color: Colors.red, blurRadius: 6, spreadRadius: 1)
                            ],
                          ),
                          child: Text(
                            "$alertCount",
                            style: const TextStyle(
                              color: Colors.black,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: hasAlert
                          ? Colors.amber
                          : Colors.white.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: hasAlert
                          ? const [BoxShadow(color: Colors.black38, blurRadius: 4)]
                          : null,
                    ),
                    child: Text(
                      badgeText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: hasAlert ? Colors.black : Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 36, color: color),
          const SizedBox(height: 10),
          Text(
            value,
            style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 22,
                fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

// ── 5. Admin Razorpay Payment Gateway Configuration Screen ─────────────────
class AdminRazorpayScreen extends StatefulWidget {
  const AdminRazorpayScreen({super.key});

  @override
  State<AdminRazorpayScreen> createState() => _AdminRazorpayScreenState();
}

class _AdminRazorpayScreenState extends State<AdminRazorpayScreen> {
  final _keyIdController = TextEditingController();
  final _keySecretController = TextEditingController();
  bool _isEnabled = false;
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  @override
  void dispose() {
    _keyIdController.dispose();
    _keySecretController.dispose();
    super.dispose();
  }

  Future<void> _loadConfig() async {
    final config = await RazorpayService.getConfig();
    if (mounted) {
      setState(() {
        _keyIdController.text = config.keyId;
        _keySecretController.text = config.keySecret;
        _isEnabled = config.isEnabled;
        _isLoading = false;
      });
    }
  }

  Future<void> _saveConfig() async {
    final keyId = _keyIdController.text.trim();
    if (_isEnabled && keyId.isEmpty) {
      InAppNotification.show(
        context,
        title: "Key ID Required",
        message: "Razorpay Key ID is required when payment gateway is enabled.",
        type: NotificationType.error,
      );
      return;
    }

    setState(() => _isSaving = true);
    final newConfig = RazorpayConfigModel(
      keyId: keyId,
      keySecret: _keySecretController.text.trim(),
      isEnabled: _isEnabled,
    );

    await RazorpayService.saveConfig(newConfig);

    if (mounted) {
      setState(() => _isSaving = false);
      InAppNotification.show(
        context,
        title: "Razorpay Configuration Saved",
        message: _isEnabled
            ? "Razorpay Payment Gateway is now LIVE & ACTIVE!"
            : "Razorpay Payment Gateway is now TURNED OFF.",
        type: NotificationType.success,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _safePop(context);
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          leading: IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
            onPressed: () => _safePop(context),
          ),
          title: const Row(
            children: [
              Icon(Icons.payment_rounded, color: Colors.amber, size: 20),
              SizedBox(width: 8),
              Text("Razorpay Gateway Settings"),
            ],
          ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.glassBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                "Enable Razorpay Gateway",
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                              Switch(
                                value: _isEnabled,
                                activeThumbColor: Colors.amber,
                                onChanged: (val) => setState(() => _isEnabled = val),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          CustomTextField(
                            controller: _keyIdController,
                            label: "Razorpay Key ID",
                            hint: "rzp_live_... or rzp_test_...",
                            prefixIcon: Icons.key_rounded,
                          ),
                          const SizedBox(height: 14),
                          CustomTextField(
                            controller: _keySecretController,
                            label: "Razorpay Key Secret",
                            hint: "Enter Key Secret",
                            prefixIcon: Icons.lock_rounded,
                            obscureText: true,
                          ),
                          const SizedBox(height: 20),
                          PrimaryGradientButton(
                            text: "Save Razorpay Keys",
                            icon: Icons.save_rounded,
                            isLoading: _isSaving,
                            onPressed: _saveConfig,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

// ── 6. Admin User Wallets & Withdrawals Management Screen ────────────────────
class AdminWalletsScreen extends StatefulWidget {
  const AdminWalletsScreen({super.key});

  @override
  State<AdminWalletsScreen> createState() => _AdminWalletsScreenState();
}

class _AdminWalletsScreenState extends State<AdminWalletsScreen> {
  final _targetUserController = TextEditingController();
  final _creditAmountController = TextEditingController();
  final _creditReasonController = TextEditingController();
  bool _isCrediting = false;
  String _payoutFilter = 'All'; // 'All', 'Pending', 'Approved', 'Rejected'

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final walletProvider = context.read<WalletProvider>();
      walletProvider.listenToAdminWithdrawals();
      walletProvider.listenToAllAdminTransactions();
      walletProvider.listenToAllUserWallets();
    });
  }

  @override
  void dispose() {
    _targetUserController.dispose();
    _creditAmountController.dispose();
    _creditReasonController.dispose();
    super.dispose();
  }

  void _creditUserWallet() async {
    final targetInput = _targetUserController.text.trim();
    final amt = double.tryParse(_creditAmountController.text.trim());

    if (targetInput.isEmpty || amt == null || amt <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please enter a valid User ID or Email address and positive amount"),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isCrediting = true);

    final res = await context.read<WalletProvider>().adminCreditUserWalletOrEmail(
          targetInput,
          amt,
          _creditReasonController.text.trim(),
        );

    if (mounted) {
      setState(() => _isCrediting = false);
      final isSuccess = (res['success'] as bool?) ?? false;
      final msg = (res['message'] as String?) ?? 'Operation completed';

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: isSuccess ? AppColors.successGreen : AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );

      if (isSuccess) {
        _targetUserController.clear();
        _creditAmountController.clear();
        _creditReasonController.clear();
      }
    }
  }

  void _showRejectWithdrawalDialog(
      BuildContext context, WithdrawalRequestModel req, WalletProvider walletProvider) {
    final reasonController = TextEditingController();
    bool isSubmitting = false;

    final quickReasons = [
      "Invalid UPI ID / Payment Address",
      "Bank Account Number or IFSC Mismatch",
      "Account Holder Name Mismatch",
      "Suspected Activity / Failed Verification",
    ];

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return AlertDialog(
              backgroundColor: AppColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: AppColors.glassBorder),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.gavel_rounded, color: AppColors.danger, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "Reject Withdrawal",
                      style: TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 17),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline_rounded, color: AppColors.danger, size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            "₹${req.amount.toStringAsFixed(2)} will be automatically refunded back to ${req.userName}'s wallet balance.",
                            style: TextStyle(color: AppColors.textPrimary, fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    "Select or Enter Rejection Reason:",
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11.5, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: quickReasons.map((r) {
                      final isSelected = reasonController.text == r;
                      return ChoiceChip(
                        label: Text(r, style: TextStyle(fontSize: 10, color: isSelected ? Colors.white : AppColors.textPrimary)),
                        selected: isSelected,
                        selectedColor: AppColors.danger,
                        onSelected: (val) {
                          setModalState(() {
                            reasonController.text = r;
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  CustomTextField(
                    controller: reasonController,
                    label: "Rejection Reason",
                    hint: "Why is this withdrawal rejected?",
                    prefixIcon: Icons.edit_note_rounded,
                    maxLines: 2,
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text("Cancel", style: TextStyle(color: AppColors.textMuted)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.danger,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          final reason = reasonController.text.trim();
                          if (reason.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text("Please enter a rejection reason")),
                            );
                            return;
                          }
                          setModalState(() => isSubmitting = true);
                          final ok = await walletProvider.rejectWithdrawal(req, reason);
                          if (ok && context.mounted) {
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text("Withdrawal rejected & ₹${req.amount.toStringAsFixed(2)} refunded!"),
                                backgroundColor: AppColors.danger,
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        },
                  child: isSubmitting
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text("Confirm Reject & Refund"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final walletProvider = context.watch<WalletProvider>();
    final withdrawals = walletProvider.allAdminWithdrawals;
    final transactions = walletProvider.allAdminTransactions;

    // Filter withdrawals (Recent 1st at top)
    List<WithdrawalRequestModel> filteredWithdrawals = List.from(withdrawals);
    filteredWithdrawals.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    if (_payoutFilter == 'Pending') {
      filteredWithdrawals = filteredWithdrawals.where((w) => w.status == 'pending').toList();
    } else if (_payoutFilter == 'Approved') {
      filteredWithdrawals = filteredWithdrawals.where((w) => w.status == 'approved').toList();
    } else if (_payoutFilter == 'Rejected') {
      filteredWithdrawals = filteredWithdrawals.where((w) => w.status == 'rejected').toList();
    }

    final pendingCount = withdrawals.where((w) => w.status == 'pending').length;
    final pendingTotal = withdrawals
        .where((w) => w.status == 'pending')
        .fold(0.0, (acc, w) => acc + w.amount);
    final approvedTotal = withdrawals
        .where((w) => w.status == 'approved')
        .fold(0.0, (acc, w) => acc + w.netReceived);

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _safePop(context);
      },
      child: DefaultTabController(
        length: 3,
        child: Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            backgroundColor: AppColors.surface,
            leading: IconButton(
              icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
              onPressed: () => _safePop(context),
            ),
            title: const Row(
              children: [
                Icon(Icons.account_balance_wallet_rounded,
                    color: Colors.amber, size: 20),
                SizedBox(width: 8),
                Text("User Wallets & Payouts"),
              ],
            ),
            bottom: TabBar(
              indicatorColor: AppColors.primaryLight,
              labelColor: AppColors.primaryLight,
              unselectedLabelColor: AppColors.textMuted,
              tabs: [
                Tab(icon: Icon(Icons.outbox_rounded), text: "Payout Requests"),
                Tab(icon: Icon(Icons.receipt_long_rounded), text: "Live Feed"),
                Tab(icon: Icon(Icons.add_card_rounded), text: "Add Money"),
              ],
            ),
          ),
          body: TabBarView(
            children: [
              // ── SECTION 1: Payout Requests (Recent First at Top) ──
              Column(
                children: [
                  // Stat Summary Header
                  Container(
                    padding: const EdgeInsets.all(12),
                    color: AppColors.surface,
                    child: Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.amber.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text("Pending Payouts",
                                    style: TextStyle(color: AppColors.textMuted, fontSize: 10, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 2),
                                Text("$pendingCount (₹${pendingTotal.toStringAsFixed(0)})",
                                    style: const TextStyle(color: Colors.amber, fontSize: 13, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.successGreen.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.successGreen.withValues(alpha: 0.3)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text("Total Paid Out",
                                    style: TextStyle(color: AppColors.textMuted, fontSize: 10, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 2),
                                Text("₹${approvedTotal.toStringAsFixed(0)}",
                                    style: TextStyle(color: AppColors.successGreen, fontSize: 13, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Section Filter Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(
                      children: ['All', 'Pending', 'Approved', 'Rejected'].map((filter) {
                        final isSelected = _payoutFilter == filter;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(
                              filter == 'All'
                                  ? 'All Requests (Recent 1st)'
                                  : (filter == 'Pending'
                                      ? '⏳ Pending ($pendingCount)'
                                      : filter == 'Approved'
                                          ? '✅ Approved'
                                          : '❌ Rejected'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                color: isSelected ? Colors.white : AppColors.textPrimary,
                              ),
                            ),
                            selected: isSelected,
                            selectedColor: AppColors.primary,
                            onSelected: (val) {
                              if (val) setState(() => _payoutFilter = filter);
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),

                  // Payout Requests List
                  Expanded(
                    child: filteredWithdrawals.isEmpty
                        ? Center(
                            child: Text("No withdrawal requests found in this section.",
                                style: TextStyle(color: AppColors.textMuted)),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(14, 4, 14, 20),
                            itemCount: filteredWithdrawals.length,
                            itemBuilder: (context, index) {
                              final req = filteredWithdrawals[index];
                              final isPending = req.status == 'pending';
                              final isApproved = req.status == 'approved';

                              final statusColor = isPending
                                  ? Colors.orange
                                  : (isApproved ? AppColors.successGreen : AppColors.danger);

                              return Card(
                                color: AppColors.surface,
                                margin: const EdgeInsets.only(bottom: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  side: BorderSide(color: statusColor.withValues(alpha: 0.3)),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // Top User & Amount Row
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  req.userName,
                                                  style: TextStyle(
                                                    color: AppColors.textPrimary,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 15,
                                                  ),
                                                ),
                                                Text(
                                                  req.userEmail,
                                                  style: TextStyle(
                                                      color: AppColors.textMuted, fontSize: 11),
                                                ),
                                                Text(
                                                  "Requested: ${req.formattedDate}",
                                                  style: TextStyle(
                                                      color: AppColors.textMuted, fontSize: 10),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Column(
                                            crossAxisAlignment: CrossAxisAlignment.end,
                                            children: [
                                              Text(
                                                "₹${req.amount.toStringAsFixed(2)}",
                                                style: TextStyle(
                                                  color: AppColors.textPrimary,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 18,
                                                ),
                                              ),
                                              Text(
                                                "Payable: ₹${req.netReceived.toStringAsFixed(2)} (-15%)",
                                                style: const TextStyle(
                                                  color: Colors.amber,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 11,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),

                                      const SizedBox(height: 12),
                                      Divider(color: AppColors.glassBorder, height: 1),
                                      const SizedBox(height: 10),

                                      // PAYOUT DETAILS & DIRECT COPY
                                      Text("PAYOUT TARGET DETAILS:",
                                          style: TextStyle(
                                              color: AppColors.textMuted,
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              letterSpacing: 0.5)),
                                      const SizedBox(height: 6),

                                      // UPI ID Section
                                      if (req.upiId.isNotEmpty)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                          margin: const EdgeInsets.only(bottom: 8),
                                          decoration: BoxDecoration(
                                            color: AppColors.background,
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(color: AppColors.glassBorder),
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(Icons.qr_code_rounded,
                                                  color: AppColors.primaryLight, size: 18),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text("UPI ID",
                                                        style: TextStyle(
                                                            color: AppColors.textMuted, fontSize: 10)),
                                                    Text(
                                                      req.upiId,
                                                      style: TextStyle(
                                                          color: AppColors.textPrimary,
                                                          fontWeight: FontWeight.bold,
                                                          fontSize: 13),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              ElevatedButton.icon(
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor:
                                                      AppColors.primary.withValues(alpha: 0.2),
                                                  foregroundColor: AppColors.primaryLight,
                                                  elevation: 0,
                                                  padding: const EdgeInsets.symmetric(
                                                      horizontal: 8, vertical: 4),
                                                  minimumSize: Size.zero,
                                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                ),
                                                icon: const Icon(Icons.copy_rounded, size: 12),
                                                label: const Text("Copy UPI",
                                                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                                                onPressed: () {
                                                  Clipboard.setData(ClipboardData(text: req.upiId));
                                                  ScaffoldMessenger.of(context).showSnackBar(
                                                    SnackBar(
                                                      content: Text("Copied UPI ID: ${req.upiId}"),
                                                      behavior: SnackBarBehavior.floating,
                                                    ),
                                                  );
                                                },
                                              ),
                                            ],
                                          ),
                                        ),

                                      // Bank Details Section
                                      if (req.accountNumber.isNotEmpty || req.bankDetails.isNotEmpty)
                                        Container(
                                          padding: const EdgeInsets.all(10),
                                          decoration: BoxDecoration(
                                            color: AppColors.background,
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(color: AppColors.glassBorder),
                                          ),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                                children: [
                                                  Text(
                                                    "BANK: ${req.bankName.isNotEmpty ? req.bankName : 'Bank Transfer'}",
                                                    style: TextStyle(
                                                        color: AppColors.primaryLight,
                                                        fontWeight: FontWeight.bold,
                                                        fontSize: 11),
                                                  ),
                                                  ElevatedButton.icon(
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor:
                                                          AppColors.primary.withValues(alpha: 0.2),
                                                      foregroundColor: AppColors.primaryLight,
                                                      elevation: 0,
                                                      padding: const EdgeInsets.symmetric(
                                                          horizontal: 8, vertical: 4),
                                                      minimumSize: Size.zero,
                                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                    ),
                                                    icon: const Icon(Icons.copy_rounded, size: 12),
                                                    label: const Text("Copy A/C",
                                                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                                                    onPressed: () {
                                                      final bankStr =
                                                          "Name: ${req.accountHolderName}\nA/C: ${req.accountNumber}\nIFSC: ${req.ifscCode}\nBank: ${req.bankName}";
                                                      Clipboard.setData(ClipboardData(text: bankStr));
                                                      ScaffoldMessenger.of(context).showSnackBar(
                                                        const SnackBar(
                                                          content: Text("Copied Full Bank Details to Clipboard!"),
                                                          behavior: SnackBarBehavior.floating,
                                                        ),
                                                      );
                                                    },
                                                  ),
                                                ],
                                              ),
                                              if (req.accountHolderName.isNotEmpty) ...[
                                                const SizedBox(height: 2),
                                                Text("Holder: ${req.accountHolderName}",
                                                    style: TextStyle(color: AppColors.textPrimary, fontSize: 11.5)),
                                              ],
                                              if (req.accountNumber.isNotEmpty) ...[
                                                const SizedBox(height: 2),
                                                Text("A/C No: ${req.accountNumber}",
                                                    style: TextStyle(color: AppColors.textPrimary, fontSize: 11.5, fontWeight: FontWeight.bold)),
                                              ],
                                              if (req.ifscCode.isNotEmpty) ...[
                                                const SizedBox(height: 2),
                                                Text("IFSC Code: ${req.ifscCode}",
                                                    style: TextStyle(color: AppColors.textPrimary, fontSize: 11.5)),
                                              ],
                                            ],
                                          ),
                                        ),

                                      const SizedBox(height: 10),

                                      // Status Badge & Action Buttons
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: statusColor.withValues(alpha: 0.15),
                                              borderRadius: BorderRadius.circular(8),
                                              border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                                            ),
                                            child: Text(
                                              req.status.toUpperCase(),
                                              style: TextStyle(
                                                color: statusColor,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 10.5,
                                              ),
                                            ),
                                          ),
                                          if (isPending)
                                            Row(
                                              children: [
                                                ElevatedButton.icon(
                                                  onPressed: () => _showRejectWithdrawalDialog(
                                                      context, req, walletProvider),
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor: AppColors.danger,
                                                    foregroundColor: Colors.white,
                                                    padding: const EdgeInsets.symmetric(
                                                        horizontal: 8, vertical: 6),
                                                    minimumSize: Size.zero,
                                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                  ),
                                                  icon: const Icon(Icons.close_rounded, size: 13),
                                                  label: const Text("Reject",
                                                      style: TextStyle(fontSize: 10.5)),
                                                ),
                                                const SizedBox(width: 6),
                                                ElevatedButton.icon(
                                                  onPressed: () async {
                                                    final ok =
                                                        await walletProvider.approveWithdrawal(req);
                                                    if (ok && context.mounted) {
                                                      ScaffoldMessenger.of(context).showSnackBar(
                                                        SnackBar(
                                                          content: Text(
                                                              "Approved payout of ₹${req.netReceived.toStringAsFixed(2)} to ${req.userName}!"),
                                                          backgroundColor: AppColors.successGreen,
                                                          behavior: SnackBarBehavior.floating,
                                                        ),
                                                      );
                                                    }
                                                  },
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor: AppColors.successGreen,
                                                    foregroundColor: Colors.white,
                                                    padding: const EdgeInsets.symmetric(
                                                        horizontal: 8, vertical: 6),
                                                    minimumSize: Size.zero,
                                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                  ),
                                                  icon: const Icon(Icons.check_circle_rounded, size: 13),
                                                  label: const Text("Approve",
                                                      style: TextStyle(fontSize: 10.5)),
                                                ),
                                              ],
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),

              // ── SECTION 2: Live Transactions Feed (Recent 1st at Top) ──
              transactions.isEmpty
                  ? Center(
                      child: Text("No wallet activity recorded yet.",
                          style: TextStyle(color: AppColors.textMuted)),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(14),
                      itemCount: transactions.length,
                      itemBuilder: (context, index) {
                        final tx = transactions[index];
                        final isCredit = tx.amount > 0;
                        final color = isCredit ? AppColors.successGreen : Colors.orangeAccent;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.glassBorder),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.15),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  isCredit ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                                  color: color,
                                  size: 16,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tx.title,
                                      style: TextStyle(
                                          color: AppColors.textPrimary,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13),
                                    ),
                                    if (tx.description.isNotEmpty)
                                      Text(
                                        tx.description,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            color: AppColors.textMuted, fontSize: 11),
                                      ),
                                    Text(
                                      "User: ${tx.userId} • ${tx.formattedDate}",
                                      style: TextStyle(
                                          color: AppColors.textMuted, fontSize: 10),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                "${isCredit ? '+' : ''}₹${tx.amount.abs().toStringAsFixed(2)}",
                                style: TextStyle(
                                  color: color,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),

              // ── SECTION 3: Manual Add Money (Supports User ID or Email!) ──
              SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.add_card_rounded, color: Colors.amber, size: 20),
                          SizedBox(width: 8),
                          Text(
                            "Manual Add Money to User Wallet",
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "Enter User ID (UID) or Email Address to add money to user's wallet.",
                        style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                      ),
                      const SizedBox(height: 16),

                      // User ID or Email Field
                      CustomTextField(
                        controller: _targetUserController,
                        label: "Target User ID or Email",
                        hint: "Enter User UID or user@email.com",
                        prefixIcon: Icons.email_rounded,
                      ),
                      const SizedBox(height: 14),

                      // Amount Input
                      CustomTextField(
                        controller: _creditAmountController,
                        label: "Amount to Credit (₹)",
                        hint: "e.g. 500",
                        prefixIcon: Icons.currency_rupee_rounded,
                        keyboardType: TextInputType.number,
                      ),
                      const SizedBox(height: 8),

                      // Quick Amount Preset Chips
                      Text(
                        "Quick Preset Amount:",
                        style: TextStyle(color: AppColors.textMuted, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        children: [100, 500, 1000, 2000, 5000].map((amt) {
                          return ActionChip(
                            backgroundColor: AppColors.background,
                            side: BorderSide(color: AppColors.glassBorder),
                            label: Text("+₹$amt", style: const TextStyle(color: Colors.amber, fontSize: 11, fontWeight: FontWeight.bold)),
                            onPressed: () {
                              setState(() {
                                _creditAmountController.text = amt.toString();
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),

                      // Reason Input
                      CustomTextField(
                        controller: _creditReasonController,
                        label: "Reason / Note",
                        hint: "e.g. Bonus / Refund / Promo Credit",
                        prefixIcon: Icons.note_rounded,
                      ),
                      const SizedBox(height: 22),

                      // Submit Button
                      PrimaryGradientButton(
                        text: "Add Money to User Wallet",
                        icon: Icons.account_balance_wallet_rounded,
                        isLoading: _isCrediting,
                        onPressed: _creditUserWallet,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── 7. Admin Global Coupons Management Screen ─────────────────────────────
class AdminCouponsScreen extends StatefulWidget {
  const AdminCouponsScreen({super.key});

  @override
  State<AdminCouponsScreen> createState() => _AdminCouponsScreenState();
}

class _AdminCouponsScreenState extends State<AdminCouponsScreen> {
  void _showCreateAdminCouponDialog() {
    final codeController = TextEditingController(text: "AM");
    final valueController = TextEditingController(text: "50");
    String discountType = 'percentage';
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
                top: 20,
                left: 20,
                right: 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.glassBorder,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Icon(Icons.shield_rounded,
                          color: Colors.amber, size: 22),
                      SizedBox(width: 10),
                      Text(
                        "Create Admin Global Coupon",
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "Admin coupons MUST start with 'AM' (e.g. AMVIP50). Valid across ALL albums in the entire app.",
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                  ),
                  const SizedBox(height: 16),

                  CustomTextField(
                    controller: codeController,
                    label: "Admin Coupon Code (Must start with AM)",
                    hint: "e.g. AMVIP50 or AMFESTIVE",
                    prefixIcon: Icons.code_rounded,
                  ),
                  const SizedBox(height: 12),

                  Row(
                    children: [
                      Expanded(
                        child: CustomTextField(
                          controller: valueController,
                          label: "Discount Value",
                          hint: "e.g. 50 for 50% or ₹50",
                          prefixIcon: Icons.discount_rounded,
                          keyboardType: TextInputType.number,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Discount Type",
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(
                                color: AppColors.background,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.glassBorder),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: discountType,
                                  isExpanded: true,
                                  dropdownColor: AppColors.surface,
                                  items: [
                                    DropdownMenuItem(
                                      value: 'percentage',
                                      child: Text("Percentage (% OFF)",
                                          style: TextStyle(
                                              color: AppColors.textPrimary,
                                              fontSize: 13)),
                                    ),
                                    DropdownMenuItem(
                                      value: 'flat',
                                      child: Text("Flat Amount (₹ OFF)",
                                          style: TextStyle(
                                              color: AppColors.textPrimary,
                                              fontSize: 13)),
                                    ),
                                  ],
                                  onChanged: (val) {
                                    if (val != null) {
                                      setModalState(() => discountType = val);
                                    }
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  PrimaryGradientButton(
                    text: "Create Global Coupon",
                    icon: Icons.check_circle_rounded,
                    isLoading: isSaving,
                    onPressed: () async {
                      final code = codeController.text.trim().toUpperCase();
                      final val = double.tryParse(valueController.text.trim());

                      if (!code.startsWith('AM')) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                                "Admin coupon code MUST start with 'AM' (e.g. AMVIP50)"),
                            backgroundColor: AppColors.danger,
                          ),
                        );
                        return;
                      }

                      if (val == null || val <= 0) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text("Enter a valid discount value")),
                        );
                        return;
                      }

                      setModalState(() => isSaving = true);

                      final messenger = ScaffoldMessenger.of(context);
                      final navigator = Navigator.of(ctx);
                      final user = context.read<AuthProvider>().userModel;

                      final coupon = CouponModel(
                        id: code,
                        code: code,
                        createdByUserId: user.uid,
                        createdByUserName: "Admin",
                        isAdminGlobal: true,
                        discountType: discountType,
                        discountValue: val,
                      );

                      final error = await context
                          .read<CouponProvider>()
                          .createCoupon(coupon, true);

                      setModalState(() => isSaving = false);

                      if (error != null) {
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(error),
                            backgroundColor: AppColors.danger,
                          ),
                        );
                      } else {
                        navigator.pop();
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                                "Global Admin Coupon '$code' created successfully!"),
                            backgroundColor: AppColors.primary,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final couponProvider = context.watch<CouponProvider>();
    final coupons = couponProvider.adminCoupons;

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _safePop(context);
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          leading: IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
            onPressed: () => _safePop(context),
          ),
          title: const Row(
            children: [
              Icon(Icons.local_offer_rounded, color: Colors.amber, size: 20),
              SizedBox(width: 8),
              Text("Admin Global Coupons"),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _showCreateAdminCouponDialog,
          backgroundColor: Colors.amber,
          foregroundColor: Colors.black,
          icon: const Icon(Icons.add_rounded),
          label: const Text("Create AM... Coupon",
              style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        body: coupons.isEmpty
            ? Center(
                child: Text("No Admin Global coupons created yet.",
                    style: TextStyle(color: AppColors.textMuted)),
              )
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: coupons.length,
                itemBuilder: (context, index) {
                  final c = coupons[index];
                  return Card(
                    color: AppColors.surface,
                    margin: const EdgeInsets.only(bottom: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: AppColors.glassBorder),
                    ),
                    child: ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.shield_rounded,
                            color: Colors.amber, size: 20),
                      ),
                      title: Text(
                        c.code,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          letterSpacing: 1,
                        ),
                      ),
                      subtitle: Text(
                        "GLOBAL DISCOUNT: ${c.discountType == 'percentage' ? '${c.discountValue.toStringAsFixed(0)}% OFF' : '₹${c.discountValue} OFF'} | Used: ${c.usedCount}",
                        style: TextStyle(
                            color: AppColors.textMuted, fontSize: 12),
                      ),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          "GLOBAL AM",
                          style: TextStyle(
                            color: Colors.amber,
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

// ── 8. Admin User Feedbacks & Reports Screen ──────────────────────────────────
class AdminFeedbacksScreen extends StatefulWidget {
  const AdminFeedbacksScreen({super.key});

  @override
  State<AdminFeedbacksScreen> createState() => _AdminFeedbacksScreenState();
}

class _AdminFeedbacksScreenState extends State<AdminFeedbacksScreen> {
  String _selectedFilter = 'All'; // 'All', 'Pending', 'Resolved'

  void _showImagePreviewDialog(BuildContext context, String url) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            InteractiveViewer(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: _buildFeedbackImage(url, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 10,
              right: 10,
              child: CircleAvatar(
                backgroundColor: Colors.black54,
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeedbackImage(String url, {BoxFit fit = BoxFit.cover, double? width, double? height}) {
    if (url.startsWith('data:image')) {
      try {
        final base64Str = url.split(',').last;
        final bytes = base64Decode(base64Str);
        return Image.memory(bytes, fit: fit, width: width, height: height);
      } catch (_) {}
    }
    return Image.network(
      url,
      fit: fit,
      width: width,
      height: height,
      errorBuilder: (_, _, _) => Container(
        padding: const EdgeInsets.all(12),
        color: AppColors.surface,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.broken_image_rounded, color: AppColors.textMuted, size: 20),
            SizedBox(width: 6),
            Text("Image failed to load", style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Color _getCategoryColor(String category) {
    switch (category) {
      case 'Bug Report':
        return Colors.redAccent;
      case 'Live TV Channel Down':
        return Colors.orangeAccent;
      case 'MP4 Scraper Issue':
        return Colors.amberAccent;
      case 'Feature Request':
        return Colors.purpleAccent;
      case 'UI / Design Suggestion':
        return Colors.blueAccent;
      default:
        return Colors.tealAccent;
    }
  }

  String _formatTimestamp(dynamic timestamp) {
    if (timestamp is DateTime) {
      return "${timestamp.day}/${timestamp.month}/${timestamp.year} ${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}";
    }
    if (timestamp is String) {
      final dt = DateTime.tryParse(timestamp);
      if (dt != null) {
        return "${dt.day}/${dt.month}/${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}";
      }
    }
    return 'Recent';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text("User Feedbacks & Reports"),
        backgroundColor: AppColors.surface,
        elevation: 0,
      ),
      body: Column(
        children: [
          // Filter Chips Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: AppColors.surface.withValues(alpha: 0.5),
            child: Row(
              children: ['All', 'Pending', 'Resolved'].map((filter) {
                final isSelected = _selectedFilter == filter;
                return Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: FilterChip(
                    label: Text(filter),
                    selected: isSelected,
                    selectedColor: AppColors.primary,
                    backgroundColor: AppColors.surface,
                    labelStyle: TextStyle(
                      color: isSelected ? Colors.white : AppColors.textSecondary,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      fontSize: 12,
                    ),
                    side: BorderSide(
                      color: isSelected ? AppColors.primaryLight : AppColors.glassBorder,
                    ),
                    onSelected: (_) {
                      setState(() => _selectedFilter = filter);
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          // Feedback Stream List
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: CloudflareDbService.instance.getFeedbacksStream(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      "Error loading feedbacks: ${snapshot.error}",
                      style: TextStyle(color: AppColors.accentPink),
                    ),
                  );
                }

                var list = snapshot.data ?? [];
                if (_selectedFilter != 'All') {
                  list = list.where((item) => (item['status'] ?? 'Pending') == _selectedFilter).toList();
                }

                if (list.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.inbox_rounded, size: 48, color: AppColors.textMuted),
                        const SizedBox(height: 12),
                        Text(
                          _selectedFilter == 'All'
                              ? "No feedbacks received yet."
                              : "No $_selectedFilter feedbacks found.",
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: list.length,
                  itemBuilder: (context, index) {
                    final item = list[index];
                    final String id = item['id'] ?? '';
                    final String category = item['category'] ?? 'General';
                    final String message = item['message'] ?? '';
                    final String contactEmail = item['contactEmail'] ?? '';
                    final String userEmail = item['userEmail'] ?? '';
                    final String userName = item['userName'] ?? '';
                    final String status = item['status'] ?? 'Pending';
                    final String screenshotUrl = item['screenshotUrl'] ?? '';
                    final catColor = _getCategoryColor(category);
                    final formattedDate = _formatTimestamp(item['createdAt']);

                    return Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: status == 'Pending'
                              ? AppColors.primaryLight.withValues(alpha: 0.4)
                              : AppColors.glassBorder,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.1),
                            blurRadius: 8,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Header: Category Badge + Status Badge + Date
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: catColor.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: catColor.withValues(alpha: 0.4)),
                                ),
                                child: Text(
                                  category,
                                  style: TextStyle(
                                    color: catColor,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: status == 'Resolved'
                                          ? AppColors.success.withValues(alpha: 0.2)
                                          : Colors.amber.withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      status.toUpperCase(),
                                      style: TextStyle(
                                        color: status == 'Resolved' ? AppColors.success : Colors.amber,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    formattedDate,
                                    style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // Message text
                          Text(
                            message,
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 14,
                              height: 1.4,
                            ),
                          ),

                          // Screenshot Thumbnail Preview (if attached)
                          if (screenshotUrl.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            GestureDetector(
                              onTap: () => _showImagePreviewDialog(context, screenshotUrl),
                              child: Container(
                                height: 130,
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: AppColors.glassBorder),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Stack(
                                    children: [
                                      Positioned.fill(
                                        child: _buildFeedbackImage(screenshotUrl, fit: BoxFit.cover),
                                      ),
                                      Positioned(
                                        right: 8,
                                        bottom: 8,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(alpha: 0.75),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.zoom_in_rounded, color: Colors.white, size: 14),
                                              SizedBox(width: 4),
                                              Text(
                                                "Tap to view full",
                                                style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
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
                          ],

                          const SizedBox(height: 12),
                          Divider(color: AppColors.glassBorder, height: 1),
                          const SizedBox(height: 10),

                          // User info & action buttons
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (userName.isNotEmpty || userEmail.isNotEmpty)
                                      Text(
                                        userName.isNotEmpty ? "$userName (${userEmail.isNotEmpty ? userEmail : 'No email'})" : userEmail,
                                        style: TextStyle(
                                          color: AppColors.textSecondary,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    if (contactEmail.isNotEmpty)
                                      Text(
                                        "Contact: $contactEmail",
                                        style: TextStyle(
                                          color: AppColors.primaryAccent,
                                          fontSize: 11,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              // Status Toggle Button
                              IconButton(
                                tooltip: status == 'Pending' ? "Mark as Resolved" : "Mark as Pending",
                                icon: Icon(
                                  status == 'Pending'
                                      ? Icons.check_circle_outline_rounded
                                      : Icons.pending_actions_rounded,
                                  color: status == 'Pending' ? AppColors.success : Colors.amber,
                                  size: 22,
                                ),
                                onPressed: () async {
                                  final nextStatus = status == 'Pending' ? 'Resolved' : 'Pending';
                                  await CloudflareDbService.instance.updateFeedbackStatus(id, nextStatus);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text("Status updated to $nextStatus"),
                                        duration: const Duration(seconds: 1),
                                      ),
                                    );
                                  }
                                },
                              ),
                              // Delete Button
                              IconButton(
                                tooltip: "Delete Feedback",
                                icon: Icon(Icons.delete_outline_rounded, color: AppColors.accentPink, size: 22),
                                onPressed: () async {
                                  final confirm = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      backgroundColor: AppColors.surface,
                                      title: Text("Delete Feedback?", style: TextStyle(color: AppColors.textPrimary)),
                                      content: Text("Are you sure you want to delete this report permanently?", style: TextStyle(color: AppColors.textSecondary)),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(ctx, false),
                                          child: const Text("Cancel"),
                                        ),
                                        TextButton(
                                          onPressed: () => Navigator.pop(ctx, true),
                                          child: const Text("Delete", style: TextStyle(color: AppColors.accentPink)),
                                        ),
                                      ],
                                    ),
                                  );

                                  if (confirm == true) {
                                    await CloudflareDbService.instance.deleteFeedback(id);
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text("Feedback deleted."),
                                          duration: Duration(seconds: 1),
                                        ),
                                      );
                                    }
                                  }
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ── 9. Admin Failed Playback Reports Screen ──────────────────────────────────
class AdminPlaybackFailuresScreen extends StatefulWidget {
  const AdminPlaybackFailuresScreen({super.key});

  @override
  State<AdminPlaybackFailuresScreen> createState() => _AdminPlaybackFailuresScreenState();
}

class _AdminPlaybackFailuresScreenState extends State<AdminPlaybackFailuresScreen> {
  String _selectedFilter = "Unresolved"; // "Unresolved", "All", "Resolved"

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text("Failed Stream Reports"),
        backgroundColor: AppColors.surface,
        elevation: 0,
      ),
      body: Column(
        children: [
          // Filter Chips
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 10.0),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text("Unresolved"),
                  selected: _selectedFilter == "Unresolved",
                  selectedColor: Colors.redAccent.withValues(alpha: 0.3),
                  onSelected: (val) {
                    if (val) setState(() => _selectedFilter = "Unresolved");
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text("All"),
                  selected: _selectedFilter == "All",
                  selectedColor: AppColors.primaryLight.withValues(alpha: 0.3),
                  onSelected: (val) {
                    if (val) setState(() => _selectedFilter = "All");
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text("Resolved"),
                  selected: _selectedFilter == "Resolved",
                  selectedColor: Colors.green.withValues(alpha: 0.3),
                  onSelected: (val) {
                    if (val) setState(() => _selectedFilter = "Resolved");
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: CloudflareDbService.instance.getFailedPlaybackReportsStream(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final rawList = snapshot.data ?? [];
                var filtered = rawList;

                if (_selectedFilter == "Unresolved") {
                  filtered = filtered.where((item) => (item['status'] ?? 'Unresolved') == 'Unresolved').toList();
                } else if (_selectedFilter == "Resolved") {
                  filtered = filtered.where((item) => (item['status'] ?? 'Unresolved') == 'Resolved').toList();
                }

                if (filtered.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.check_circle_outline_rounded, color: Colors.green, size: 54),
                        const SizedBox(height: 12),
                        Text(
                          _selectedFilter == "Unresolved"
                              ? "No unresolved broken link reports!"
                              : "No reports found.",
                          style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          "When users hit playback errors, broken links automatically show up here.",
                          style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    final id = item['id'] ?? '';
                    final url = item['url'] ?? '';
                    final domain = item['domain'] ?? 'Unknown Domain';
                    final title = item['linkTitle'] ?? 'Untitled Stream';
                    final error = item['errorMessage'] ?? 'Playback failure';
                    final userName = item['userName'] ?? 'Anonymous';
                    final userEmail = item['userEmail'] ?? '';
                    final status = item['status'] ?? 'Unresolved';
                    final isResolved = status == 'Resolved';

                    final tsRaw = item['createdAt'];
                    DateTime? tsDate;
                    if (tsRaw is DateTime) {
                      tsDate = tsRaw;
                    } else if (tsRaw is String) {
                      tsDate = DateTime.tryParse(tsRaw);
                    }
                    final timeStr = tsDate != null
                        ? DateFormat('dd MMM, hh:mm a').format(tsDate)
                        : 'Recently';

                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isResolved ? Colors.green.withValues(alpha: 0.4) : Colors.redAccent.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.redAccent.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.language_rounded, size: 12, color: Colors.redAccent),
                                    const SizedBox(width: 4),
                                    Text(
                                      domain,
                                      style: const TextStyle(color: Colors.redAccent, fontSize: 11, fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: isResolved ? Colors.green.withValues(alpha: 0.15) : Colors.amber.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  status,
                                  style: TextStyle(
                                    color: isResolved ? Colors.green : Colors.amber,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            title,
                            style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold, fontSize: 14.5),
                          ),
                          const SizedBox(height: 4),
                          SelectableText(
                            url,
                            maxLines: 2,
                            style: TextStyle(color: AppColors.primaryLight, fontSize: 11.5, fontFamily: 'monospace'),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.black26,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              "⚠️ Error: $error",
                              style: const TextStyle(color: Colors.amber, fontSize: 11),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(Icons.person_outline_rounded, size: 13, color: AppColors.textMuted),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  "$userName ${userEmail.isNotEmpty ? '($userEmail)' : ''}",
                                  style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                timeStr,
                                style: TextStyle(color: AppColors.textMuted, fontSize: 10.5),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Divider(color: AppColors.glassBorder, height: 1),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              TextButton.icon(
                                icon: const Icon(Icons.copy_rounded, size: 14),
                                label: const Text("Copy URL", style: TextStyle(fontSize: 12)),
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: url));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text("URL copied to clipboard!"), duration: Duration(seconds: 1)),
                                  );
                                },
                              ),
                              TextButton.icon(
                                icon: Icon(isResolved ? Icons.undo_rounded : Icons.check_circle_rounded, size: 14, color: isResolved ? Colors.amber : Colors.green),
                                label: Text(isResolved ? "Unresolve" : "Mark Resolved", style: TextStyle(fontSize: 12, color: isResolved ? Colors.amber : Colors.green)),
                                onPressed: () async {
                                  final nextStatus = isResolved ? "Unresolved" : "Resolved";
                                  await CloudflareDbService.instance.updateFailedPlaybackStatus(id, nextStatus);
                                },
                              ),
                              IconButton(
                                icon: Icon(Icons.delete_outline_rounded, color: AppColors.accentPink, size: 18),
                                onPressed: () async {
                                  await CloudflareDbService.instance.deleteFailedPlaybackReport(id);
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
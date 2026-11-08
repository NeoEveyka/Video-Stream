import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../models/link_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/link_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/direct_chat_provider.dart';
import '../auth/login_screen.dart';
import '../../utils/constants.dart';

// Sub-screen Imports
import '../../widgets/edit_profile_dialog.dart';
import 'sub_screens/account_details_screen.dart';
import 'sub_screens/extracted_links_screen.dart';
import 'sub_screens/data_storage_screen.dart';
import 'sub_screens/playback_settings_screen.dart';
import 'sub_screens/appearance_settings_screen.dart';
import 'sub_screens/app_lock_settings_screen.dart';
import 'sub_screens/security_screen.dart';
import 'sub_screens/help_faq_screen.dart';
import 'sub_screens/feedback_screen.dart';
import 'sub_screens/about_app_screen.dart';
import 'sub_screens/legal_document_screen.dart';
import 'sub_screens/app_update_screen.dart';
import 'sub_screens/adult_content_settings_screen.dart';
import '../home/history_screen.dart';
import '../admin/admin_panel_screen.dart';
import '../wallet/wallet_screen.dart';
import '../plugins/plugins_screen.dart';
import '../../providers/plugin_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../services/playback_settings_service.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    // Auto pull the freshest user profile from cloud whenever user views Profile
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<AuthProvider>().refreshUserData();
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _handleLogout(BuildContext context) async {
    HapticFeedback.mediumImpact();
    bool isSigningOut = false;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => PopScope(
          canPop: !isSigningOut,
          child: AlertDialog(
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
                    color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.logout_rounded,
                    color: Color(0xFFEF4444),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  "Sign Out?",
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ],
            ),
            content: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: isSigningOut
                  ? Container(
                      key: const ValueKey('signing_out_loading'),
                      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFEF4444)),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              "Signing out, please wait...",
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : Text(
                      key: const ValueKey('sign_out_confirm'),
                      "Are you sure you want to sign out of your account?",
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13.5,
                      ),
                    ),
            ),
            actions: [
              TextButton(
                onPressed: isSigningOut ? null : () => Navigator.pop(ctx),
                child: Text(
                  "Cancel",
                  style: TextStyle(
                    color: isSigningOut
                        ? AppColors.textMuted.withValues(alpha: 0.4)
                        : AppColors.textMuted,
                  ),
                ),
              ),
              ElevatedButton(
                onPressed: isSigningOut
                    ? null
                    : () async {
                        setDialogState(() => isSigningOut = true);
                        try {
                          try {
                            context.read<DirectChatProvider>().reset();
                          } catch (_) {}
                          final auth = context.read<AuthProvider>();
                          await auth.signOut();
                          if (ctx.mounted) {
                            Navigator.of(ctx, rootNavigator: true).pop();
                          }
                          if (context.mounted) {
                            Navigator.pushAndRemoveUntil(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const LoginScreen(),
                              ),
                              (route) => false,
                            );
                          }
                        } catch (e) {
                          if (ctx.mounted) {
                            setDialogState(() => isSigningOut = false);
                          }
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text("Failed to sign out: $e"),
                                backgroundColor: const Color(0xFFEF4444),
                              ),
                            );
                          }
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEF4444),
                  disabledBackgroundColor: const Color(0xFFEF4444).withValues(alpha: 0.7),
                  foregroundColor: Colors.white,
                  disabledForegroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
                child: isSigningOut
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          ),
                          SizedBox(width: 8),
                          Text(
                            "Signing out...",
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      )
                    : const Text(
                        "Sign Out",
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _handleDeleteAccount(BuildContext context) {
    HapticFeedback.mediumImpact();
    bool isDeleting = false;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => PopScope(
          canPop: !isDeleting,
          child: AlertDialog(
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
                    color: const Color(0xFFEF4444).withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.warning_amber_rounded,
                      color: Color(0xFFEF4444), size: 22),
                ),
                const SizedBox(width: 12),
                Text(
                  "Delete Account?",
                  style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 17),
                ),
              ],
            ),
            content: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: isDeleting
                  ? Container(
                      key: const ValueKey('deleting_loading'),
                      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFEF4444)),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              "Deleting account & data, please wait...",
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : Text(
                      key: const ValueKey('delete_confirm'),
                      "Are you sure you want to permanently delete your account? All your chats, connections, and personal data will be erased. Only your account will be removed.",
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 13.5),
                    ),
            ),
            actions: [
              TextButton(
                onPressed: isDeleting ? null : () => Navigator.pop(ctx),
                child: Text("Cancel",
                    style: TextStyle(
                      color: isDeleting
                          ? AppColors.textMuted.withValues(alpha: 0.4)
                          : AppColors.textMuted,
                    )),
              ),
              ElevatedButton(
                onPressed: isDeleting
                    ? null
                    : () async {
                        setDialogState(() => isDeleting = true);
                        try {
                          final auth = context.read<AuthProvider>();
                          final success = await auth.deleteAccount();
                          if (ctx.mounted) {
                            Navigator.of(ctx, rootNavigator: true).pop();
                          }
                          if (context.mounted) {
                            if (success) {
                              Navigator.pushAndRemoveUntil(
                                context,
                                MaterialPageRoute(
                                    builder: (context) => const LoginScreen()),
                                (route) => false,
                              );
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                      auth.errorMessage ?? "Failed to delete account"),
                                  backgroundColor: const Color(0xFFEF4444),
                                ),
                              );
                            }
                          }
                        } catch (e) {
                          if (ctx.mounted) {
                            setDialogState(() => isDeleting = false);
                          }
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text("Failed to delete account: $e"),
                                backgroundColor: const Color(0xFFEF4444),
                              ),
                            );
                          }
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEF4444),
                  disabledBackgroundColor: const Color(0xFFEF4444).withValues(alpha: 0.7),
                  foregroundColor: Colors.white,
                  disabledForegroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
                child: isDeleting
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          ),
                          SizedBox(width: 8),
                          Text(
                            "Deleting...",
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      )
                    : const Text(
                        "Yes, Delete Account",
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _navigateTo(BuildContext context, Widget screen) {
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => screen,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: animation,
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 140),
        reverseTransitionDuration: const Duration(milliseconds: 120),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final auth = context.watch<AuthProvider>();
    final authUser = auth.userModel;
    final isGuest = auth.isGuest;
    final uploadedLinks = context.watch<LinkProvider>().uploadedLinks;
    final savedLinks = context.watch<LinkProvider>().savedLinks;
    final watchHistoryLinks = context.watch<LinkProvider>().watchHistoryLinks;
    final walletProvider = context.watch<WalletProvider>();
    final balance = walletProvider.balance;

    final extractedCount = uploadedLinks.where((l) => l.userId == authUser.uid && !LinkModel.isTempId(l.id)).length;

    // Dynamic Theme colors
    final theme = context.watch<ThemeProvider>();
    final cardBg = AppColors.cardBg;
    final cardBorder = AppColors.glassBorder;
    final tgCyan = theme.primaryLightColor;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        leading: Navigator.canPop(context)
            ? IconButton(
                icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
                onPressed: () => Navigator.of(context).pop(),
              )
            : null,
        actions: [
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert_rounded, color: AppColors.textPrimary),
            color: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: AppColors.glassBorder),
            ),
            onSelected: (val) {
              if (val == 'edit_profile') {
                showEditProfileDialog(context);
              } else if (val == 'account') {
                _navigateTo(context, const AccountDetailsScreen());
              } else if (val == 'logout') {
                _handleLogout(context);
              }
            },
            itemBuilder: (ctx) => [
              PopupMenuItem(
                value: 'edit_profile',
                child: Row(
                  children: [
                    Icon(Icons.edit_rounded, color: tgCyan, size: 18),
                    const SizedBox(width: 10),
                    Text("Edit Name & Photo", style: TextStyle(color: AppColors.textPrimary, fontSize: 13.5)),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'account',
                child: Row(
                  children: [
                    const Icon(Icons.person_rounded, color: Color(0xFF10B981), size: 18),
                    const SizedBox(width: 10),
                    Text("Account Info", style: TextStyle(color: AppColors.textPrimary, fontSize: 13.5)),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout_rounded, color: Color(0xFFEF4444), size: 18),
                    SizedBox(width: 10),
                    Text("Log Out", style: TextStyle(color: Color(0xFFEF4444), fontSize: 13.5, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: SingleChildScrollView(
              controller: _scrollController,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.only(
                left: 14,
                right: 14,
                top: 4,
                bottom: 110,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. 👤 TELEGRAM CENTERED AVATAR & NAME HEADER
                  Center(
                    child: Column(
                      children: [
                        Stack(
                          alignment: Alignment.bottomRight,
                          children: [
                            GestureDetector(
                              onTap: () => showEditProfileDialog(context),
                              child: Container(
                                width: 88,
                                height: 88,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: const LinearGradient(
                                    colors: [Color(0xFFF59E0B), Color(0xFFFB923C)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.35),
                                      blurRadius: 16,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: authUser.photoUrl.isNotEmpty
                                    ? ClipOval(
                                        child: CachedNetworkImage(
                                          imageUrl: authUser.photoUrl,
                                          fit: BoxFit.cover,
                                          width: 88,
                                          height: 88,
                                          placeholder: (context, url) => const Center(
                                            child: SizedBox(
                                              width: 24,
                                              height: 24,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                          errorWidget: (context, url, error) => _buildInitialAvatar(authUser),
                                        ),
                                      )
                                    : _buildInitialAvatar(authUser),
                              ),
                            ),
                            // Blue Telegram Camera Badge (Clickable to change photo)
                            GestureDetector(
                              onTap: () => showEditProfileDialog(context),
                              child: Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: tgCyan,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: AppColors.background, width: 2.5),
                                  boxShadow: [
                                    BoxShadow(
                                      color: tgCyan.withValues(alpha: 0.45),
                                      blurRadius: 6,
                                    ),
                                  ],
                                ),
                                child: const Center(
                                  child: Icon(Icons.camera_alt_rounded, size: 15, color: Colors.white),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Display Name
                        Text(
                          authUser.displayName.isNotEmpty ? authUser.displayName : "User",
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const SizedBox(height: 3),

                        // Subtitle: Email • Account Status
                        Text(
                          authUser.email.isNotEmpty
                              ? authUser.email
                              : (isGuest ? "Guest Demo Account" : "Google Authenticated"),
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),

                  // 2. 📇 QUICK STATS & CONTENT SECTION
                  Padding(
                    padding: const EdgeInsets.only(left: 8, bottom: 6),
                    child: Text(
                      "My Media & Content",
                      style: TextStyle(
                        color: tgCyan,
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                  _TelegramCardGroup(
                    backgroundColor: cardBg,
                    borderColor: cardBorder,
                    children: [
                      _TelegramTile(
                        iconWidget: _buildTgIcon(Icons.video_library_rounded, const Color(0xFF2AABEE)),
                        title: "Extracted Videos & Links",
                        subtitle: "$extractedCount total video streams saved",
                        trailingBadge: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: tgCyan,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            "$extractedCount",
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        onTap: () => _navigateTo(context, const ExtractedLinksScreen()),
                      ),
                      _TelegramTile(
                        iconWidget: _buildTgIcon(Icons.history_rounded, const Color(0xFF38BDF8)),
                        title: "Watch History",
                        subtitle: "${watchHistoryLinks.length} videos in history",
                        onTap: () => _navigateTo(context, const HistoryScreen()),
                      ),
                      _TelegramTile(
                        iconWidget: _buildTgIcon(Icons.bookmark_rounded, const Color(0xFF10B981)),
                        title: "Saved Bookmarks",
                        subtitle: "${savedLinks.length} pinned links",
                        isLast: false,
                        onTap: () => _navigateTo(context, const ExtractedLinksScreen(mode: 'Saved')),
                      ),
                      _TelegramTile(
                        iconWidget: _buildTgIcon(Icons.extension_rounded, const Color(0xFF6366F1)),
                        title: "Plugins & Extensions",
                        subtitle: "${context.watch<PluginProvider>().activeCount} Active • ${context.watch<PluginProvider>().installedPlugins.length} Installed",
                        trailingBadge: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF6366F1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            "${context.watch<PluginProvider>().activeCount} Active",
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        isLast: true,
                        onTap: () => _navigateTo(context, const PluginsScreen()),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // 3. ⚙️ APP SETTINGS (Genuine App Features)
                  Padding(
                    padding: const EdgeInsets.only(left: 8, bottom: 6),
                    child: Text(
                      "Settings",
                      style: TextStyle(
                        color: tgCyan,
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                  _TelegramCardGroup(
                    backgroundColor: cardBg,
                    borderColor: cardBorder,
                    children: [
                      // Account Details
                      _TelegramTile(
                        iconWidget: _buildTgIcon(Icons.person_rounded, const Color(0xFF2AABEE)),
                        title: "Account Details",
                        subtitle: "Username, UID, Email & Profile",
                        onTap: () => _navigateTo(context, const AccountDetailsScreen()),
                      ),
                      // Playback & Video Scraper Engine
                      _TelegramTile(
                        iconWidget: _buildTgIcon(Icons.play_circle_fill_rounded, const Color(0xFFA855F7)),
                        title: "Playback & Video Engine",
                        subtitle: "Scrapers, MP4 streaming & resolution",
                        onTap: () => _navigateTo(context, const PlaybackSettingsScreen()),
                      ),
                      // Appearance & Chat Wallpaper Themes
                      _TelegramTile(
                        iconWidget: _buildTgIcon(Icons.palette_rounded, const Color(0xFFF59E0B)),
                        title: "Appearance & Chat Themes",
                        subtitle: "Theme colors, wallpaper brightness & dark mode",
                        onTap: () => _navigateTo(context, const AppearanceSettingsScreen()),
                      ),
                      // App Lock & PIN Security
                      _TelegramTile(
                        iconWidget: _buildTgIcon(Icons.lock_rounded, const Color(0xFF10B981)),
                        title: "App Lock & PIN Security",
                        subtitle: "4-digit security lock & biometric passkey",
                        onTap: () => _navigateTo(context, const AppLockSettingsScreen()),
                      ),
                      // Privacy & Sessions
                      _TelegramTile(
                        iconWidget: _buildTgIcon(Icons.security_rounded, const Color(0xFF0284C7)),
                        title: "Privacy & Active Sessions",
                        subtitle: "Encryption, security rules & active session",
                        onTap: () => _navigateTo(context, const SecurityScreen()),
                      ),
                      // Data & Storage Management
                      _TelegramTile(
                        iconWidget: _buildTgIcon(Icons.sd_storage_rounded, const Color(0xFFF97316)),
                        title: "Data & Storage Management",
                        subtitle: "Media cache cleanup & JSON backup",
                        onTap: () => _navigateTo(context, const DataStorageScreen()),
                      ),
                      // 18+ Adult Content Filter
                      _TelegramTile(
                        iconWidget: _buildTgIcon(Icons.shield_rounded, const Color(0xFFEC4899)),
                        title: "18+ Adult Content Settings",
                        subtitle: PlaybackSettingsService.hideAllApp18Plus
                            ? "Hidden Everywhere"
                            : (PlaybackSettingsService.filterPublicFeed18Plus ? "Public Feed Hidden" : "Allowed"),
                        isLast: true,
                        onTap: () => _navigateTo(context, const AdultContentSettingsScreen()),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // 4. 🪙 WALLET & ADMIN SECTION (Real Features)
                  Padding(
                    padding: const EdgeInsets.only(left: 8, bottom: 6),
                    child: Text(
                      "Wallet & Management",
                      style: TextStyle(
                        color: tgCyan,
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                  _TelegramCardGroup(
                    backgroundColor: cardBg,
                    borderColor: cardBorder,
                    children: [
                      _TelegramTile(
                        iconWidget: _buildTgIcon(Icons.account_balance_wallet_rounded, const Color(0xFFF59E0B)),
                        title: "My Wallet & Earnings",
                        subtitle: "Balance, payouts & transaction history",
                        trailingBadge: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF59E0B).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.6)),
                          ),
                          child: Text(
                            "₹${balance.toStringAsFixed(2)}",
                            style: const TextStyle(
                              color: Color(0xFFF59E0B),
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        isLast: !context.watch<AuthProvider>().isAdmin,
                        onTap: () => _navigateTo(context, const WalletScreen()),
                      ),
                      if (context.watch<AuthProvider>().isAdmin)
                        _TelegramTile(
                          iconWidget: _buildTgIcon(Icons.admin_panel_settings_rounded, const Color(0xFFEF4444)),
                          title: "Admin Control Panel",
                          subtitle: "Manage Cloudflare R2, users & withdrawals",
                          trailingBadge: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.redAccent,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              "ADMIN",
                              style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800),
                            ),
                          ),
                          isLast: true,
                          onTap: () => _navigateTo(context, const AdminPanelScreen()),
                        ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // 5. ❓ HELP & FEEDBACK SECTION (Real Features)
                  Padding(
                    padding: const EdgeInsets.only(left: 8, bottom: 6),
                    child: Text(
                      "Help & Support",
                      style: TextStyle(
                        color: tgCyan,
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                  _TelegramCardGroup(
                    backgroundColor: cardBg,
                    borderColor: cardBorder,
                    children: [
                      _TelegramTile(
                        iconWidget: _buildTgIcon(Icons.quiz_outlined, const Color(0xFF2AABEE)),
                        title: "Help & FAQs",
                        subtitle: "Common questions about link saving & video extraction",
                        onTap: () => _navigateTo(context, const HelpFaqScreen()),
                      ),
                      _TelegramTile(
                        iconWidget: _buildTgIcon(Icons.rate_review_outlined, const Color(0xFFF59E0B)),
                        title: "Send Feedback & Bug Report",
                        subtitle: "Report scraper issues or request new features",
                        onTap: () => _navigateTo(context, const FeedbackScreen()),
                      ),
                      _TelegramTile(
                        iconWidget: _buildTgIcon(Icons.system_update_rounded, const Color(0xFF6366F1)),
                        title: "Software Update & APK",
                        subtitle: "Current version: v${AppConstants.appVersion}",
                        onTap: () => _navigateTo(context, const AppUpdateScreen(autoTriggerCheck: true)),
                      ),
                      _TelegramTile(
                        iconWidget: _buildTgIcon(Icons.info_outline_rounded, const Color(0xFF10B981)),
                        title: "About ${AppConstants.appName}",
                        subtitle: "v${AppConstants.appVersion} • Features, architecture & specs",
                        isLast: false,
                        onTap: () => _navigateTo(context, const AboutAppScreen()),
                      ),
                      _TelegramTile(
                        iconWidget: _buildTgIcon(Icons.gavel_rounded, const Color(0xFF2AABEE)),
                        title: "Terms & Privacy Policy",
                        subtitle: "Terms of service, privacy rights & DMCA",
                        isLast: true,
                        onTap: () => _navigateTo(context, const LegalDocumentScreen()),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // 6. 🚪 LOGOUT & DELETE ACCOUNT BUTTONS (Clean Telegram Style)
                  _TelegramCardGroup(
                    backgroundColor: cardBg,
                    borderColor: cardBorder,
                    children: [
                      _TelegramTile(
                        iconWidget: _buildTgIcon(Icons.logout_rounded, const Color(0xFFEF4444)),
                        title: "Sign Out",
                        titleColor: const Color(0xFFEF4444),
                        subtitle: "Sign out of your active session",
                        isLast: false,
                        onTap: () => _handleLogout(context),
                      ),
                      _TelegramTile(
                        iconWidget: _buildTgIcon(Icons.delete_forever_rounded, const Color(0xFFDC2626)),
                        title: "Delete Account",
                        titleColor: const Color(0xFFEF4444),
                        subtitle: "Permanently delete account, chat caches & data",
                        isLast: true,
                        onTap: () => _handleDeleteAccount(context),
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // 7. 🏷️ FOOTER APP VERSION
                  Center(
                    child: Column(
                      children: [
                        Text(
                          "${AppConstants.appName} v${AppConstants.appVersion}",
                          style: const TextStyle(
                            color: Color(0xFF6C7883),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          "Cloudflare R2 & P2P Stream Engine",
                          style: TextStyle(
                            color: Color(0xFF53606C),
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInitialAvatar(dynamic authUser) {
    return Center(
      child: Text(
        authUser.displayName.isNotEmpty
            ? authUser.displayName[0].toUpperCase()
            : "U",
        style: const TextStyle(
          fontSize: 36,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
    );
  }

  static Widget _buildTgIcon(IconData icon, Color color) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Icon(icon, color: Colors.white, size: 18),
      ),
    );
  }
}

// ── TELEGRAM CARD GROUP CONTAINER ───────────────────────────────────────────
class _TelegramCardGroup extends StatelessWidget {
  final List<Widget> children;
  final Color backgroundColor;
  final Color borderColor;

  const _TelegramCardGroup({
    required this.children,
    required this.backgroundColor,
    required this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 0.8),
        boxShadow: AppColors.glassShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: children,
        ),
      ),
    );
  }
}

// ── TELEGRAM LIST TILE ───────────────────────────────────────────────────────
class _TelegramTile extends StatelessWidget {
  final Widget iconWidget;
  final String title;
  final Color? titleColor;
  final String? subtitle;
  final Widget? trailingBadge;
  final bool isLast;
  final VoidCallback onTap;

  const _TelegramTile({
    required this.iconWidget,
    required this.title,
    this.titleColor,
    this.subtitle,
    this.trailingBadge,
    this.isLast = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        splashColor: AppColors.primary.withValues(alpha: 0.1),
        highlightColor: AppColors.primary.withValues(alpha: 0.05),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  iconWidget,
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: titleColor ?? AppColors.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (trailingBadge != null) ...[
                    trailingBadge!,
                    const SizedBox(width: 8),
                  ],
                  Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textMuted,
                    size: 19,
                  ),
                ],
              ),
            ),
            if (!isLast)
              Divider(
                color: AppColors.glassBorder,
                height: 1,
                indent: 60,
                endIndent: 0,
              ),
          ],
        ),
      ),
    );
  }
}
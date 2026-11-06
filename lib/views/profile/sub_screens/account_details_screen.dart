import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../providers/auth_provider.dart';
import '../../../utils/constants.dart';
import '../../../widgets/edit_profile_dialog.dart';
import '../../auth/login_screen.dart';

class AccountDetailsScreen extends StatefulWidget {
  const AccountDetailsScreen({super.key});

  @override
  State<AccountDetailsScreen> createState() => _AccountDetailsScreenState();
}

class _AccountDetailsScreenState extends State<AccountDetailsScreen> {
  static const Color _tgCyan = Color(0xFF2AABEE);
  static const Color _successGreen = Color(0xFF10B981);
  static const Color _warningAmber = Color(0xFFF59E0B);
  static const Color _dangerRed = Color(0xFFEF4444);

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.userModel;
    final isGuest = auth.isGuest;
    final formattedDate =
        DateFormat('MMM dd, yyyy • hh:mm a').format(user.createdAt);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          "Account Details",
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          IconButton(
            tooltip: "Edit Profile",
            icon: const Icon(Icons.edit_outlined, color: _tgCyan, size: 20),
            onPressed: () => showEditProfileDialog(context),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── 👤 HERO PROFILE CARD ────────────────────────────────────
                _buildHeroProfileCard(context, user, isGuest),

                const SizedBox(height: 22),

                // ── 📇 SECTION 1: PERSONAL INFORMATION ──────────────────────
                _buildSectionHeader(
                  title: "PROFILE INFORMATION",
                  icon: Icons.person_outline_rounded,
                  color: _tgCyan,
                ),
                const SizedBox(height: 8),
                _GroupedCard(
                  children: [
                    _DetailTile(
                      icon: Icons.badge_outlined,
                      iconColor: _tgCyan,
                      title: "Display Name",
                      value: user.displayName.isNotEmpty
                          ? user.displayName
                          : (isGuest ? "Guest User" : "Not set"),
                      trailing: IconButton(
                        icon: const Icon(Icons.edit_rounded,
                            size: 18, color: _tgCyan),
                        tooltip: "Edit Name",
                        onPressed: () => showEditProfileDialog(context),
                      ),
                    ),
                    _DetailTile(
                      icon: Icons.alternate_email_rounded,
                      iconColor: _warningAmber,
                      title: "Email Address",
                      value: user.email.isNotEmpty
                          ? user.email
                          : "guest@linkstream.app",
                      trailing: _StatusBadge(
                        text: isGuest ? "UNLINKED" : "VERIFIED",
                        isSuccess: !isGuest,
                      ),
                    ),
                    _DetailTile(
                      icon: Icons.fingerprint_rounded,
                      iconColor: const Color(0xFFA855F7),
                      title: "Account UID",
                      value: user.uid,
                      isMonospace: true,
                      trailing: IconButton(
                        icon: const Icon(Icons.copy_rounded,
                            size: 18, color: Color(0xFF8E9AA8)),
                        tooltip: "Copy UID",
                        onPressed: () => _copyToClipboard(
                          user.uid,
                          "Account UID copied to clipboard",
                        ),
                      ),
                    ),
                    _DetailTile(
                      icon: Icons.calendar_month_rounded,
                      iconColor: _successGreen,
                      title: "Member Since",
                      value: formattedDate,
                      isLast: true,
                    ),
                  ],
                ),

                const SizedBox(height: 22),

                // ── 🛡️ SECTION 2: ACCOUNT STATUS (CLEAN & VERIFIED ONLY) ────
                _buildSectionHeader(
                  title: "ACCOUNT STATUS",
                  icon: Icons.verified_user_outlined,
                  color: _successGreen,
                ),
                const SizedBox(height: 8),
                _GroupedCard(
                  children: [
                    _DetailTile(
                      icon: isGuest
                          ? Icons.pending_outlined
                          : Icons.verified_rounded,
                      iconColor: isGuest ? _warningAmber : _successGreen,
                      title: "Account Status",
                      value: isGuest ? "Guest Account" : "Verified",
                      subtitle: isGuest
                          ? "Temporary guest session on this device"
                          : "Account is active, authenticated and verified",
                      trailing: _StatusBadge(
                        text: isGuest ? "GUEST" : "VERIFIED",
                        isSuccess: !isGuest,
                      ),
                    ),
                    _DetailTile(
                      icon: Icons.shield_rounded,
                      iconColor: const Color(0xFF6366F1),
                      title: "Authentication Type",
                      value: isGuest
                          ? "Guest Device Session"
                          : "Google Authentication",
                      subtitle: isGuest
                          ? "No external account linked"
                          : "Single Sign-On (SSO) verified",
                    ),
                    _DetailTile(
                      icon: Icons.sync_rounded,
                      iconColor: const Color(0xFF06B6D4),
                      title: "Cloud Sync Status",
                      value: isGuest ? "Local Only" : "Active & Synchronized",
                      subtitle: isGuest
                          ? "Sign in to enable cloud backup across devices"
                          : "Your profile and saved links are synced automatically",
                      trailing: _StatusBadge(
                        text: isGuest ? "LOCAL" : "SYNCED",
                        isSuccess: !isGuest,
                      ),
                      isLast: true,
                    ),
                  ],
                ),

                const SizedBox(height: 22),

                // ── 🔒 SECTION 3: SECURITY & DEVICE ─────────────────────────
                _buildSectionHeader(
                  title: "SECURITY & SESSION",
                  icon: Icons.security_rounded,
                  color: const Color(0xFF3B82F6),
                ),
                const SizedBox(height: 8),
                _GroupedCard(
                  children: [
                    _DetailTile(
                      icon: Icons.smartphone_rounded,
                      iconColor: const Color(0xFF3B82F6),
                      title: "Current Device",
                      value: "Active Session",
                      subtitle: "Authorized session on this device",
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: _successGreen.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: _successGreen.withValues(alpha: 0.35),
                          ),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircleAvatar(
                              radius: 3.5,
                              backgroundColor: _successGreen,
                            ),
                            SizedBox(width: 5),
                            Text(
                              "ONLINE",
                              style: TextStyle(
                                color: _successGreen,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const _DetailTile(
                      icon: Icons.lock_outline_rounded,
                      iconColor: _successGreen,
                      title: "Data Protection",
                      value: "Protected",
                      subtitle: "Encrypted connection and private storage",
                      isLast: true,
                    ),
                  ],
                ),

                // ── 🚀 GUEST UPGRADE BANNER (ONLY IF GUEST) ─────────────────
                if (isGuest) ...[
                  const SizedBox(height: 22),
                  _buildGuestUpgradeBanner(context),
                ],

                const SizedBox(height: 22),

                // ── ⚠️ SECTION 4: DANGER ZONE ────────────────────────────────
                _buildSectionHeader(
                  title: "DANGER ZONE",
                  icon: Icons.warning_amber_rounded,
                  color: _dangerRed,
                ),
                const SizedBox(height: 8),
                _GroupedCard(
                  borderColor: _dangerRed.withValues(alpha: 0.35),
                  children: [
                    _DetailTile(
                      icon: Icons.delete_forever_rounded,
                      iconColor: _dangerRed,
                      title: "Delete Account",
                      value: "Permanently erase account data",
                      subtitle:
                          "Erases profile, chats, saved links and active session",
                      trailing: ElevatedButton(
                        onPressed: () => _handleDeleteAccount(context),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _dangerRed,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          elevation: 0,
                        ),
                        child: const Text(
                          "Delete",
                          style: TextStyle(
                              fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ),
                      isLast: true,
                    ),
                  ],
                ),

                const SizedBox(height: 36),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── HERO PROFILE CARD BUILDER ─────────────────────────────────────────────
  Widget _buildHeroProfileCard(
      BuildContext context, dynamic user, bool isGuest) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.glassBorder, width: 0.8),
        boxShadow: AppColors.glassShadow,
      ),
      child: Column(
        children: [
          // Centered Profile Avatar with Edit Badge
          Stack(
            alignment: Alignment.bottomRight,
            children: [
              GestureDetector(
                onTap: () => showEditProfileDialog(context),
                child: Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [Color(0xFF2AABEE), Color(0xFF6366F1)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: _tgCyan.withValues(alpha: 0.3),
                        blurRadius: 18,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(3.0),
                    child: ClipOval(
                      child: user.photoUrl.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: user.photoUrl,
                              fit: BoxFit.cover,
                              width: 86,
                              height: 86,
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
                              errorWidget: (context, url, error) =>
                                  _buildInitialAvatar(user.displayName),
                            )
                          : _buildInitialAvatar(user.displayName),
                    ),
                  ),
                ),
              ),
              GestureDetector(
                onTap: () => showEditProfileDialog(context),
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: _tgCyan,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.surface, width: 2.2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Center(
                    child:
                        Icon(Icons.camera_alt_rounded, size: 14, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // User Display Name & Verified Tick
          Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  user.displayName.isNotEmpty
                      ? user.displayName
                      : (isGuest ? "Guest User" : "EV User"),
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.3,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (!isGuest) ...[
                const SizedBox(width: 6),
                const Icon(
                  Icons.verified_rounded,
                  color: _tgCyan,
                  size: 20,
                ),
              ],
            ],
          ),

          const SizedBox(height: 4),

          // Email
          Text(
            user.email.isNotEmpty ? user.email : "guest@linkstream.app",
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),

          const SizedBox(height: 10),

          // Status Badge Pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: (isGuest ? _warningAmber : _successGreen)
                  .withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: (isGuest ? _warningAmber : _successGreen)
                    .withValues(alpha: 0.35),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isGuest
                      ? Icons.person_outline_rounded
                      : Icons.check_circle_rounded,
                  color: isGuest ? _warningAmber : _successGreen,
                  size: 14,
                ),
                const SizedBox(width: 6),
                Text(
                  isGuest ? "Guest Account" : "Verified Account",
                  style: TextStyle(
                    color: isGuest ? _warningAmber : _successGreen,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Action Buttons: Edit Profile & Copy UID
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: () => showEditProfileDialog(context),
                icon: const Icon(Icons.edit_rounded, size: 15),
                label: const Text("Edit Profile"),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _tgCyan,
                  side: BorderSide(color: _tgCyan.withValues(alpha: 0.5)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: () => _copyToClipboard(
                  user.uid,
                  "UID copied to clipboard",
                ),
                icon: const Icon(Icons.copy_rounded, size: 15),
                label: const Text("Copy UID"),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.textSecondary,
                  side: BorderSide(color: AppColors.glassBorder),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── SECTION HEADER WIDGET ─────────────────────────────────────────────────
  Widget _buildSectionHeader({
    required String title,
    required IconData icon,
    required Color color,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 6, bottom: 2),
      child: Row(
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            title,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }

  // ── GUEST UPGRADE BANNER ──────────────────────────────────────────────────
  Widget _buildGuestUpgradeBanner(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            _tgCyan.withValues(alpha: 0.12),
            const Color(0xFF6366F1).withValues(alpha: 0.12),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _tgCyan.withValues(alpha: 0.35),
          width: 0.9,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: _tgCyan.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Icon(Icons.cloud_sync_rounded,
                      color: _tgCyan, size: 20),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Unlock Cloud Sync & Backup",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "Sign in with Google to protect your links and sync across devices.",
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                );
              },
              icon: const Icon(Icons.login_rounded, size: 18),
              label: const Text(
                "Sign In with Google",
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _tgCyan,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── COPY TO CLIPBOARD HELPER ──────────────────────────────────────────────
  void _copyToClipboard(String text, String successMessage) {
    HapticFeedback.selectionClick();
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded,
                color: _successGreen, size: 18),
            const SizedBox(width: 10),
            Text(
              successMessage,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ],
        ),
        duration: const Duration(seconds: 2),
        backgroundColor: const Color(0xFF1E293B),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
        ),
      ),
    );
  }

  // ── DELETE ACCOUNT CONFIRMATION DIALOG ────────────────────────────────────
  void _handleDeleteAccount(BuildContext context) {
    HapticFeedback.mediumImpact();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _dangerRed.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.warning_amber_rounded,
                  color: _dangerRed, size: 22),
            ),
            const SizedBox(width: 12),
            const Text(
              "Delete Account?",
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 17,
              ),
            ),
          ],
        ),
        content: const Text(
          "Are you sure you want to permanently delete your account? All your chats, connections, saved links, and personal data will be erased. This action cannot be undone.",
          style: TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              "Cancel",
              style: TextStyle(color: Color(0xFF8E9AA8)),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final auth = context.read<AuthProvider>();
              final success = await auth.deleteAccount();
              if (context.mounted) {
                if (success) {
                  Navigator.pushAndRemoveUntil(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const LoginScreen(),
                    ),
                    (route) => false,
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text("Failed to delete account. Try again."),
                      backgroundColor: Colors.redAccent,
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: _dangerRed,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text("Delete Forever"),
          ),
        ],
      ),
    );
  }

  // ── INITIAL AVATAR FALLBACK ───────────────────────────────────────────────
  Widget _buildInitialAvatar(String name) {
    return Center(
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : 'U',
        style: const TextStyle(
          fontSize: 36,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
    );
  }
}

// ── GROUPED CARD CONTAINER ──────────────────────────────────────────────────
class _GroupedCard extends StatelessWidget {
  final List<Widget> children;
  final Color? borderColor;

  const _GroupedCard({
    required this.children,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: borderColor ?? AppColors.glassBorder,
          width: 0.8,
        ),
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

// ── DETAIL TILE ─────────────────────────────────────────────────────────────
class _DetailTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String value;
  final String? subtitle;
  final bool isMonospace;
  final Widget? trailing;
  final bool isLast;

  const _DetailTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.value,
    this.subtitle,
    this.isMonospace = false,
    this.trailing,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Icon(icon, color: iconColor, size: 19),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: isMonospace ? 'monospace' : null,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
        if (!isLast)
          Divider(
            color: AppColors.glassBorder,
            height: 1,
            indent: 64,
            endIndent: 0,
          ),
      ],
    );
  }
}

// ── STATUS BADGE ────────────────────────────────────────────────────────────
class _StatusBadge extends StatelessWidget {
  final String text;
  final bool isSuccess;

  const _StatusBadge({
    required this.text,
    required this.isSuccess,
  });

  @override
  Widget build(BuildContext context) {
    final color = isSuccess ? const Color(0xFF10B981) : const Color(0xFFF59E0B);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.4), width: 0.9),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

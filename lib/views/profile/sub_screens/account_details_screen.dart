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
  static const tgCyan = Color(0xFF2AABEE);

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.userModel;
    final isGuest = auth.isGuest;
    final formattedDate = DateFormat('MMM dd, yyyy - hh:mm a').format(user.createdAt);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          "Account Details",
          style: TextStyle(color: AppColors.textPrimary, fontSize: 18, fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 👤 Centered Avatar & Name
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
                              child: user.photoUrl.isNotEmpty
                                  ? ClipOval(
                                      child: CachedNetworkImage(
                                        imageUrl: user.photoUrl,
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
                                        errorWidget: (context, url, error) => _buildInitialAvatar(user.displayName),
                                      ),
                                    )
                                  : _buildInitialAvatar(user.displayName),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => showEditProfileDialog(context),
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: tgCyan,
                                shape: BoxShape.circle,
                                border: Border.all(color: AppColors.background, width: 2.2),
                              ),
                              child: const Center(
                                child: Icon(Icons.edit_rounded, size: 14, color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        user.displayName.isNotEmpty ? user.displayName : "EV User",
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        user.email.isNotEmpty ? user.email : "guest@linksaver.app",
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // 📇 Section 1: Personal Info Card
                const Padding(
                  padding: EdgeInsets.only(left: 8, bottom: 6),
                  child: Text(
                    "Profile Information",
                    style: TextStyle(
                      color: tgCyan,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                _TgCard(
                  children: [
                    _TgInfoTile(
                      icon: Icons.person_rounded,
                      iconColor: const Color(0xFF2AABEE),
                      title: "Display Name",
                      value: user.displayName.isNotEmpty ? user.displayName : "Not set",
                      trailing: IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 18, color: tgCyan),
                        onPressed: () => showEditProfileDialog(context),
                      ),
                    ),
                    _TgInfoTile(
                      icon: Icons.email_rounded,
                      iconColor: const Color(0xFFF59E0B),
                      title: "Email Address",
                      value: user.email.isNotEmpty ? user.email : "guest@linksaver.app",
                    ),
                    _TgInfoTile(
                      icon: Icons.fingerprint_rounded,
                      iconColor: const Color(0xFFA855F7),
                      title: "Account UID",
                      value: user.uid,
                      isMonospace: true,
                      trailing: IconButton(
                        icon: const Icon(Icons.copy_rounded, size: 18, color: Color(0xFF8E9AA8)),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: user.uid));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text("📋 UID copied to clipboard"),
                              duration: Duration(seconds: 1),
                              backgroundColor: Color(0xFF17212B),
                            ),
                          );
                        },
                      ),
                    ),
                    _TgInfoTile(
                      icon: Icons.calendar_today_rounded,
                      iconColor: const Color(0xFF10B981),
                      title: "Member Since",
                      value: formattedDate,
                      isLast: true,
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // 🛡️ Section 2: Account Status
                const Padding(
                  padding: EdgeInsets.only(left: 8, bottom: 6),
                  child: Text(
                    "Account Status",
                    style: TextStyle(
                      color: tgCyan,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                _TgCard(
                  children: [
                    _TgInfoTile(
                      icon: isGuest ? Icons.no_accounts_rounded : Icons.verified_user_rounded,
                      iconColor: isGuest ? const Color(0xFFF59E0B) : const Color(0xFF10B981),
                      title: isGuest ? "Guest Mode Account" : "Google Authentication Verified",
                      value: isGuest
                          ? "Data stored locally on this device"
                          : "Cloudflare R2 sync & backup enabled",
                      isLast: true,
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // ⚠️ Section 3: Danger Zone / Delete Account
                const Padding(
                  padding: EdgeInsets.only(left: 8, bottom: 6),
                  child: Text(
                    "Danger Zone",
                    style: TextStyle(
                      color: Color(0xFFEF4444),
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                _TgCard(
                  children: [
                    _TgInfoTile(
                      icon: Icons.delete_forever_rounded,
                      iconColor: const Color(0xFFDC2626),
                      title: "Delete Account",
                      value: "Permanently erase account, chats and device caches",
                      trailing: ElevatedButton(
                        onPressed: () => _handleDeleteAccount(context),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFEF4444),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          elevation: 0,
                        ),
                        child: const Text(
                          "Delete",
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ),
                      isLast: true,
                    ),
                  ],
                ),

                if (isGuest) ...[
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const LoginScreen()),
                        );
                      },
                      icon: const Icon(Icons.cloud_sync_rounded, size: 20),
                      label: const Text(
                        "Sign In for Cloud Sync",
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: tgCyan,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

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
                color: const Color(0xFFEF4444).withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.warning_amber_rounded,
                  color: Color(0xFFEF4444), size: 22),
            ),
            const SizedBox(width: 12),
            const Text(
              "Delete Account?",
              style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 17),
            ),
          ],
        ),
        content: const Text(
          "Are you sure you want to permanently delete your account? All your chats, connections, and personal data will be erased. Only your account will be removed.",
          style: TextStyle(color: Colors.white70, fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Cancel",
                style: TextStyle(color: Color(0xFF8E9AA8))),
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
                        builder: (context) => const LoginScreen()),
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
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text("Delete Forever"),
          ),
        ],
      ),
    );
  }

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

class _TgCard extends StatelessWidget {
  final List<Widget> children;
  const _TgCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.glassBorder, width: 0.8),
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

class _TgInfoTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String value;
  final bool isMonospace;
  final Widget? trailing;
  final bool isLast;

  const _TgInfoTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.value,
    this.isMonospace = false,
    this.trailing,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Icon(icon, color: iconColor, size: 17),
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
            indent: 60,
            endIndent: 0,
          ),
      ],
    );
  }
}
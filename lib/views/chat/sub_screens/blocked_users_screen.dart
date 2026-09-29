import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../models/blocked_user_model.dart';
import '../../../providers/direct_chat_provider.dart';
import '../../../services/chat_theme_service.dart';
import '../../../utils/constants.dart';

class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key});

  static void show(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const BlockedUsersScreen(),
      ),
    );
  }

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _confirmUnblock(
      BuildContext context, BlockedUserModel blockedUser) {
    HapticFeedback.mediumImpact();
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.lock_open_rounded,
                    color: Color(0xFF10B981), size: 20),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  "Unblock Contact?",
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16),
                ),
              ),
            ],
          ),
          content: Text(
            "Are you sure you want to unblock ${blockedUser.userName}? They will be able to send you messages and call you again.",
            style: const TextStyle(color: Colors.white70, fontSize: 13.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text("Cancel",
                  style: TextStyle(
                      color: Color(0xFF7E90A2), fontWeight: FontWeight.bold)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () async {
                Navigator.of(ctx).pop();
                final chatProvider = context.read<DirectChatProvider>();
                final success = await chatProvider.unblockUser(
                  connectionId: blockedUser.connectionId,
                  otherUid: blockedUser.userId,
                );

                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: success
                          ? const Color(0xFF10B981)
                          : AppColors.danger,
                      content: Text(success
                          ? "🔓 Unblocked ${blockedUser.userName}"
                          : "Failed to unblock user"),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                }
              },
              child: const Text("Unblock",
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final chatProvider = context.watch<DirectChatProvider>();
    final allBlocked = chatProvider.getBlockedUsers();

    final filtered = _searchQuery.trim().isEmpty
        ? allBlocked
        : allBlocked.where((u) {
            final q = _searchQuery.trim().toLowerCase();
            return u.userName.toLowerCase().contains(q);
          }).toList();

    return AnimatedBuilder(
      animation: ChatThemeService.instance,
      builder: (context, _) {
        final currentTheme = ChatThemeService.instance.currentTheme;

        return Scaffold(
          backgroundColor: AppColors.background,
          body: Stack(
            children: [
              // Background Wallpaper / Tint
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        const Color(0xFF0F172A),
                        AppColors.background,
                        const Color(0xFF0B0F17),
                      ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
              ),

              // Content Area
              Positioned.fill(
                child: Column(
                  children: [
                    // Top Safe Area Gap for Floating App Bar
                    SizedBox(
                        height: MediaQuery.of(context).padding.top + 70),

                    // Search Bar
                    if (allBlocked.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: BackdropFilter(
                            filter:
                                ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                            child: Container(
                              height: 44,
                              decoration: BoxDecoration(
                                color: currentTheme.podBackground,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                    color: currentTheme.podBorder, width: 0.8),
                              ),
                              child: TextField(
                                controller: _searchController,
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 14),
                                cursorColor: currentTheme.accentColor,
                                decoration: InputDecoration(
                                  hintText: "Search blocked contacts...",
                                  hintStyle: const TextStyle(
                                      color: Color(0xFF7E90A2), fontSize: 13.5),
                                  prefixIcon: const Icon(Icons.search_rounded,
                                      color: Color(0xFF7E90A2), size: 20),
                                  suffixIcon: _searchQuery.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(Icons.clear_rounded,
                                              color: Colors.white60, size: 18),
                                          onPressed: () {
                                            setState(() {
                                              _searchQuery = '';
                                              _searchController.clear();
                                            });
                                          },
                                        )
                                      : null,
                                  border: InputBorder.none,
                                  contentPadding: const EdgeInsets.symmetric(
                                      vertical: 11),
                                ),
                                onChanged: (val) {
                                  setState(() => _searchQuery = val);
                                },
                              ),
                            ),
                          ),
                        ),
                      ),

                    // Blocked Users List or Empty State
                    Expanded(
                      child: filtered.isEmpty
                          ? _buildEmptyState(allBlocked.isEmpty)
                          : ListView.builder(
                              physics: const BouncingScrollPhysics(),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 8),
                              itemCount: filtered.length,
                              itemBuilder: (context, idx) {
                                final blockedUser = filtered[idx];
                                return _buildBlockedUserCard(
                                    context, currentTheme, blockedUser);
                              },
                            ),
                    ),
                  ],
                ),
              ),

              // Floating Header Island (App Bar)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                        child: Container(
                          height: 52,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: currentTheme.podBackground,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                                color: currentTheme.podBorder, width: 0.8),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.3),
                                blurRadius: 10,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              IconButton(
                                icon: const Icon(Icons.arrow_back_rounded,
                                    color: Colors.white, size: 22),
                                onPressed: () => Navigator.of(context).pop(),
                              ),
                              const SizedBox(width: 4),
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEF4444)
                                      .withValues(alpha: 0.2),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.block_rounded,
                                    color: Color(0xFFEF4444), size: 18),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      "Blocked Contacts",
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      "${allBlocked.length} contacts blocked",
                                      style: const TextStyle(
                                        color: Color(0xFF7E90A2),
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBlockedUserCard(
    BuildContext context,
    dynamic currentTheme,
    BlockedUserModel blockedUser,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: currentTheme.podBackground,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: currentTheme.podBorder, width: 0.8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                // Avatar with Block Badge
                Stack(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [Color(0xFF64748B), Color(0xFF475569)],
                        ),
                      ),
                      child: blockedUser.userPhoto.isNotEmpty
                          ? ClipOval(
                              child: CachedNetworkImage(
                                imageUrl: blockedUser.userPhoto,
                                fit: BoxFit.cover,
                                placeholder: (context, url) => Center(
                                  child: Text(
                                    blockedUser.userName.isNotEmpty
                                        ? blockedUser.userName[0].toUpperCase()
                                        : 'U',
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold),
                                  ),
                                ),
                                errorWidget: (context, url, error) => Center(
                                  child: Text(
                                    blockedUser.userName.isNotEmpty
                                        ? blockedUser.userName[0].toUpperCase()
                                        : 'U',
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                            )
                          : Center(
                              child: Text(
                                blockedUser.userName.isNotEmpty
                                    ? blockedUser.userName[0].toUpperCase()
                                    : 'U',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 18),
                              ),
                            ),
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          color: Color(0xFFEF4444),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.block_rounded,
                            color: Colors.white, size: 10),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 12),

                // Name and Blocked Status
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        blockedUser.userName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      const Row(
                        children: [
                          Icon(Icons.shield_outlined,
                              color: Color(0xFFEF4444), size: 12),
                          SizedBox(width: 4),
                          Text(
                            "Blocked Contact",
                            style: TextStyle(
                              color: Color(0xFFEF4444),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Unblock Button
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        const Color(0xFF10B981).withValues(alpha: 0.2),
                    foregroundColor: const Color(0xFF10B981),
                    elevation: 0,
                    side: const BorderSide(
                        color: Color(0xFF10B981), width: 0.8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                  ),
                  icon: const Icon(Icons.lock_open_rounded, size: 15),
                  label: const Text(
                    "Unblock",
                    style: TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 12.5),
                  ),
                  onPressed: () => _confirmUnblock(context, blockedUser),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isListEmpty) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: isListEmpty
                      ? [
                          const Color(0xFF10B981).withValues(alpha: 0.3),
                          const Color(0xFF047857).withValues(alpha: 0.1)
                        ]
                      : [
                          const Color(0xFF64748B).withValues(alpha: 0.3),
                          const Color(0xFF334155).withValues(alpha: 0.1)
                        ],
                ),
                border: Border.all(
                  color: isListEmpty
                      ? const Color(0xFF10B981).withValues(alpha: 0.3)
                      : Colors.white12,
                ),
              ),
              child: Icon(
                isListEmpty
                    ? Icons.check_circle_outline_rounded
                    : Icons.search_off_rounded,
                color: isListEmpty
                    ? const Color(0xFF10B981)
                    : const Color(0xFF94A3B8),
                size: 42,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              isListEmpty ? "No Blocked Contacts" : "No Results Found",
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16.5,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isListEmpty
                  ? "Contacts you block will appear here. Blocked users cannot send messages or call you."
                  : "No blocked contacts matched '$_searchQuery'.",
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white54,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

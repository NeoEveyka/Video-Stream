import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../models/direct_connection_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/direct_chat_provider.dart';
import '../../providers/theme_provider.dart';
import '../../utils/constants.dart';
import '../../widgets/cnevoz_brand_header.dart';
import '../chat/direct_chat_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String _selectedFilter = 'All'; // 'All', 'Requests', 'Chats', 'System'

  static final List<List<Color>> _avatarGradients = [
    [const Color(0xFF6366F1), const Color(0xFF8B5CF6)],
    [const Color(0xFF0EA5E9), const Color(0xFF2563EB)],
    [const Color(0xFF10B981), const Color(0xFF059669)],
    [const Color(0xFFF59E0B), const Color(0xFFD97706)],
    [const Color(0xFFEC4899), const Color(0xFFDB2777)],
    [const Color(0xFF8B5CF6), const Color(0xFF6D28D9)],
    [const Color(0xFF14B8A6), const Color(0xFF0D9488)],
    [const Color(0xFFF43F5E), const Color(0xFFE11D48)],
  ];

  List<Color> _getAvatarGradient(String seed) {
    if (seed.isEmpty) return _avatarGradients[0];
    final hash = seed.codeUnits.fold(0, (prev, elem) => prev + elem);
    return _avatarGradients[hash % _avatarGradients.length];
  }

  String _formatRelativeTime(DateTime dt) {
    if (dt.year < 2000) return 'Just now';
    final now = DateTime.now();
    final diff = now.difference(dt);

    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return DateFormat('dd MMM').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final auth = context.watch<AuthProvider>();
    final myUid = auth.userModel.uid;
    final chatProvider = context.watch<DirectChatProvider>();

    final connections = chatProvider.connections;
    final incomingRequests = connections.where((c) => c.isIncomingRequest(myUid)).toList();
    final unreadChats = connections.where((c) => c.isConnected && c.getUnreadCount(myUid) > 0).toList();

    final totalCount = incomingRequests.length + unreadChats.length;

    return Scaffold(
      backgroundColor: theme.isLightTheme ? const Color(0xFFF9FAFB) : AppColors.background,
      appBar: AppBar(
        backgroundColor: theme.isLightTheme ? Colors.white : theme.cardBgColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: theme.textPrimaryColor,
            size: 20,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            Text(
              "Notifications",
              style: TextStyle(
                color: theme.textPrimaryColor,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            if (totalCount > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF0070F3),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  "$totalCount",
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (unreadChats.isNotEmpty)
            TextButton.icon(
              icon: const Icon(Icons.done_all_rounded, size: 16, color: Color(0xFF0070F3)),
              label: const Text(
                "Mark Read",
                style: TextStyle(
                  color: Color(0xFF0070F3),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onPressed: () async {
                HapticFeedback.lightImpact();
                for (final chat in unreadChats) {
                  await chatProvider.markConversationAsRead(chat.connectionId);
                }
              },
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // Filter Tabs Bar
          Container(
            color: theme.isLightTheme ? Colors.white : theme.cardBgColor,
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  _buildFilterTab("All", count: totalCount + 1), // +1 for Welcome system alert
                  const SizedBox(width: 8),
                  _buildFilterTab("Requests", count: incomingRequests.length),
                  const SizedBox(width: 8),
                  _buildFilterTab("Chats", count: unreadChats.length),
                  const SizedBox(width: 8),
                  _buildFilterTab("System", count: 1),
                ],
              ),
            ),
          ),
          const Divider(height: 1, thickness: 0.8, color: Color(0xFFE5E7EB)),

          // Notifications Content
          Expanded(
            child: _buildNotificationsList(
              theme: theme,
              incomingRequests: incomingRequests,
              unreadChats: unreadChats,
              myUid: myUid,
              chatProvider: chatProvider,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterTab(String label, {int count = 0}) {
    final isSelected = _selectedFilter == label;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _selectedFilter = label);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFD6EBFF) : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? const Color(0xFF0070F3).withValues(alpha: 0.3) : Colors.transparent,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: isSelected ? const Color(0xFF0070F3) : const Color(0xFF4B5563),
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                fontSize: 13,
              ),
            ),
            if (count > 0) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFF0070F3) : const Color(0xFF9CA3AF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  count > 99 ? '99+' : '$count',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationsList({
    required ThemeProvider theme,
    required List<DirectConnectionModel> incomingRequests,
    required List<DirectConnectionModel> unreadChats,
    required String myUid,
    required DirectChatProvider chatProvider,
  }) {
    final showRequests = _selectedFilter == 'All' || _selectedFilter == 'Requests';
    final showChats = _selectedFilter == 'All' || _selectedFilter == 'Chats';
    final showSystem = _selectedFilter == 'All' || _selectedFilter == 'System';

    final hasAny = (showRequests && incomingRequests.isNotEmpty) ||
        (showChats && unreadChats.isNotEmpty) ||
        showSystem;

    if (!hasAny) {
      return _buildEmptyState(theme);
    }

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      children: [
        // 1. Pending Friend Requests Section
        if (showRequests && incomingRequests.isNotEmpty) ...[
          _buildSectionHeader("FRIEND REQUESTS (${incomingRequests.length})"),
          ...incomingRequests.map((conn) => _buildFriendRequestCard(
                conn: conn,
                myUid: myUid,
                chatProvider: chatProvider,
                theme: theme,
              )),
          const SizedBox(height: 12),
        ],

        // 2. Unread Messages Section
        if (showChats && unreadChats.isNotEmpty) ...[
          _buildSectionHeader("NEW MESSAGES (${unreadChats.length})"),
          ...unreadChats.map((conn) => _buildUnreadMessageCard(
                conn: conn,
                myUid: myUid,
                chatProvider: chatProvider,
                theme: theme,
              )),
          const SizedBox(height: 12),
        ],

        // 3. System Welcome Notification
        if (showSystem) ...[
          _buildSectionHeader("CNEVOZ UPDATES"),
          _buildSystemNotificationCard(theme),
        ],
      ],
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8, top: 4),
      child: Text(
        title,
        style: const TextStyle(
          color: Color(0xFF6B7280),
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildFriendRequestCard({
    required DirectConnectionModel conn,
    required String myUid,
    required DirectChatProvider chatProvider,
    required ThemeProvider theme,
  }) {
    final senderName = conn.getOtherUserName(myUid);
    final senderPhoto = conn.getOtherUserPhoto(myUid);
    final gradient = _getAvatarGradient(conn.connectionId + senderName);
    final initial = senderName.trim().isNotEmpty ? senderName.trim()[0].toUpperCase() : 'U';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.isLightTheme ? Colors.white : theme.cardBgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Avatar
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: senderPhoto.isEmpty
                      ? LinearGradient(colors: gradient, begin: Alignment.topLeft, end: Alignment.bottomRight)
                      : null,
                ),
                child: ClipOval(
                  child: senderPhoto.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: senderPhoto,
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) => Center(
                            child: Text(
                              initial,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                          ),
                        )
                      : Center(
                          child: Text(
                            initial,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RichText(
                      text: TextSpan(
                        style: TextStyle(
                          color: theme.textPrimaryColor,
                          fontSize: 14.5,
                          height: 1.3,
                        ),
                        children: [
                          TextSpan(
                            text: senderName,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const TextSpan(text: " sent you a connection request."),
                        ],
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _formatRelativeTime(conn.createdAt),
                      style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Action Buttons: Accept & Decline
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0070F3),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: const Text(
                    "Accept",
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                  ),
                  onPressed: () async {
                    HapticFeedback.lightImpact();
                    await chatProvider.acceptConnectionRequest(conn.connectionId);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text("Connected with $senderName! You can chat now."),
                          behavior: SnackBarBehavior.floating,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      );
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFEF4444),
                    side: const BorderSide(color: Color(0xFFFCA5A5)),
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.close_rounded, size: 16),
                  label: const Text(
                    "Decline",
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                  ),
                  onPressed: () async {
                    HapticFeedback.lightImpact();
                    await chatProvider.declineConnectionRequest(conn.connectionId);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUnreadMessageCard({
    required DirectConnectionModel conn,
    required String myUid,
    required DirectChatProvider chatProvider,
    required ThemeProvider theme,
  }) {
    final senderName = conn.getOtherUserName(myUid);
    final senderPhoto = conn.getOtherUserPhoto(myUid);
    final unread = conn.getUnreadCount(myUid);
    final gradient = _getAvatarGradient(conn.connectionId + senderName);
    final initial = senderName.trim().isNotEmpty ? senderName.trim()[0].toUpperCase() : 'U';

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        chatProvider.markConversationAsRead(conn.connectionId);
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => DirectChatScreen(connection: conn),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.isLightTheme ? Colors.white : theme.cardBgColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFD6E9FF)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Avatar
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: senderPhoto.isEmpty
                        ? LinearGradient(colors: gradient, begin: Alignment.topLeft, end: Alignment.bottomRight)
                        : null,
                  ),
                  child: ClipOval(
                    child: senderPhoto.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: senderPhoto,
                            fit: BoxFit.cover,
                            errorWidget: (_, _, _) => Center(
                              child: Text(
                                initial,
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                            ),
                          )
                        : Center(
                            child: Text(
                              initial,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                          ),
                  ),
                ),
                if (conn.isOtherUserOnline(myUid))
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: const Color(0xFF22C55E),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        senderName,
                        style: TextStyle(
                          color: theme.textPrimaryColor,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        _formatRelativeTime(conn.lastMessageTime),
                        style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    conn.lastMessage.isNotEmpty ? conn.lastMessage : "Sent a message",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF4B5563),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFF0070F3),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                unread > 99 ? '99+' : '$unread',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSystemNotificationCard(ThemeProvider theme) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.isLightTheme ? Colors.white : theme.cardBgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.25),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Center(
              child: CnevozLogoIcon(
                size: 26,
                useBadge: false,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Welcome to CNEVOZ Streams",
                  style: TextStyle(
                    color: theme.textPrimaryColor,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                const Text(
                  "Explore live streams, synchronized watch parties with friends, and direct audio/video calling.",
                  style: TextStyle(
                    color: Color(0xFF6B7280),
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  "Today",
                  style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(ThemeProvider theme) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFBFDBFE), width: 1.5),
              ),
              child: const Icon(
                Icons.notifications_active_outlined,
                color: Color(0xFF0070F3),
                size: 38,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              "No Notifications Here",
              style: TextStyle(
                color: theme.textPrimaryColor,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              "You are all caught up! When you receive friend requests, new messages, or party invites, they will appear right here.",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFF6B7280),
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

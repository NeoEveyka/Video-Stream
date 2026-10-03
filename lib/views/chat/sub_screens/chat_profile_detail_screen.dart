import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import '../../../utils/constants.dart';
import '../../../models/call_session_model.dart';
import '../../../models/direct_chat_message_model.dart';
import '../../../models/direct_connection_model.dart';
import '../../../models/link_model.dart';
import '../../../providers/direct_chat_provider.dart';
import '../../../providers/direct_call_provider.dart';
import '../../player/video_player_screen.dart';
import '../widgets/chat_media_viewer_dialog.dart';
import '../widgets/chat_qr_connect_sheet.dart';
import '../widgets/chat_theme_picker_sheet.dart';
import 'direct_call_screen.dart';

class ChatProfileDetailScreen extends StatefulWidget {
  final DirectConnectionModel connection;
  final String myUid;
  final VoidCallback? onOpenWatchParty;

  const ChatProfileDetailScreen({
    super.key,
    required this.connection,
    required this.myUid,
    this.onOpenWatchParty,
  });

  static Future<void> show(
    BuildContext context, {
    required DirectConnectionModel connection,
    required String myUid,
    VoidCallback? onOpenWatchParty,
  }) {
    HapticFeedback.lightImpact();
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatProfileDetailScreen(
          connection: connection,
          myUid: myUid,
          onOpenWatchParty: onOpenWatchParty,
        ),
      ),
    );
  }

  @override
  State<ChatProfileDetailScreen> createState() =>
      _ChatProfileDetailScreenState();
}

class _ChatProfileDetailScreenState extends State<ChatProfileDetailScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _startDirectCall(BuildContext ctx, bool isVideo) async {
    final navigator = Navigator.of(ctx);
    final callProvider = ctx.read<DirectCallProvider>();
    final otherUid = widget.connection.getOtherUserId(widget.myUid);
    final otherName = widget.connection.getOtherUserName(widget.myUid);
    final otherPhoto = widget.connection.getOtherUserPhoto(widget.myUid);

    if (widget.connection.isBlockedByMe(widget.myUid)) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        const SnackBar(
          content: Text("Unblock contact to start a call"),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
      return;
    }

    final call = await callProvider.makeCall(
      receiverId: otherUid,
      receiverName: otherName,
      receiverPhoto: otherPhoto,
      callType: isVideo ? DirectCallType.video : DirectCallType.audio,
    );

    if (!mounted) return;
    if (call != null) {
      navigator.push(
        MaterialPageRoute(
          builder: (_) => DirectCallScreen(call: call),
        ),
      );
    }
  }

  void _confirmBlockContact(
    BuildContext context,
    DirectConnectionModel conn,
    String otherUid,
    String otherName,
    String otherPhoto,
  ) {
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
                  color: const Color(0xFFEF4444).withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.block_rounded,
                    color: Color(0xFFEF4444), size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  "Block $otherName?",
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16),
                ),
              ),
            ],
          ),
          content: Text(
            "Blocked contacts will no longer be able to send you messages or start audio/video calls with you.",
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
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () async {
                Navigator.of(ctx).pop();
                final chatProvider = context.read<DirectChatProvider>();
                final success = await chatProvider.blockUser(
                  connectionId: conn.connectionId,
                  otherUid: otherUid,
                  otherName: otherName,
                  otherPhoto: otherPhoto,
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: success
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444),
                      content: Text(success
                          ? "$otherName has been blocked"
                          : "Failed to block user"),
                    ),
                  );
                }
              },
              child: const Text("Block Contact",
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  void _confirmUnblockContact(
    BuildContext context,
    DirectConnectionModel conn,
    String otherUid,
    String otherName,
  ) {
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
              Expanded(
                child: Text(
                  "Unblock $otherName?",
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16),
                ),
              ),
            ],
          ),
          content: Text(
            "Are you sure you want to unblock $otherName? They will be able to send you messages and call you again.",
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
                  connectionId: conn.connectionId,
                  otherUid: otherUid,
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: success
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444),
                      content: Text(success
                          ? "$otherName has been unblocked"
                          : "Failed to unblock user"),
                    ),
                  );
                }
              },
              child: const Text("Unblock Contact",
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  void _showClearHistoryDialog(BuildContext context, String connectionId) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1F2936),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text("Clear history?",
              style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 17)),
          content: const Text(
            "Are you sure you want to clear chat history? This action cannot be undone.",
            style: TextStyle(color: Colors.white70, fontSize: 13.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text("Cancel",
                  style: TextStyle(
                      color: Color(0xFF7E90A2), fontWeight: FontWeight.bold)),
            ),
            TextButton(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                Navigator.of(ctx).pop();
                await context
                    .read<DirectChatProvider>()
                    .clearChatHistory(connectionId);
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text("Chat history cleared"),
                    duration: Duration(seconds: 1),
                    backgroundColor: Color(0xFF1E293B),
                  ),
                );
              },
              child: const Text("Clear History",
                  style: TextStyle(
                      color: Color(0xFFEF4444), fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  void _showDeleteChatDialog(
      BuildContext context, String connectionId, String otherName) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1F2936),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text("Delete contact $otherName?",
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 17)),
          content: const Text(
            "Are you sure you want to delete this contact and all chat messages?",
            style: TextStyle(color: Colors.white70, fontSize: 13.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text("Cancel",
                  style: TextStyle(
                      color: Color(0xFF7E90A2), fontWeight: FontWeight.bold)),
            ),
            TextButton(
              onPressed: () async {
                final navigator = Navigator.of(context);
                Navigator.of(ctx).pop();
                await context
                    .read<DirectChatProvider>()
                    .deleteChatConnection(connectionId);
                navigator.pop();
              },
              child: const Text("Delete Contact",
                  style: TextStyle(
                      color: Color(0xFFEF4444), fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  void _showCallOptionsModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1F2936),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.phone_rounded,
                        color: Color(0xFF10B981), size: 22),
                  ),
                  title: const Text("Voice Call",
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold)),
                  subtitle: const Text("Free encrypted audio call",
                      style: TextStyle(color: Colors.white60, fontSize: 12)),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _startDirectCall(context, false);
                  },
                ),
                const SizedBox(height: 6),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF00B0FF).withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.videocam_rounded,
                        color: Color(0xFF00B0FF), size: 22),
                  ),
                  title: const Text("Video Call",
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold)),
                  subtitle: const Text("HD encrypted WebRTC video call",
                      style: TextStyle(color: Colors.white60, fontSize: 12)),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _startDirectCall(context, true);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showDisappearingMessagesDialog(BuildContext context) {
    final chatProvider = context.read<DirectChatProvider>();
    final currentTimer = widget.connection.disappearingTimerHours;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1F2936),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Row(
                  children: [
                    Icon(Icons.timer_outlined, color: Colors.amber, size: 22),
                    SizedBox(width: 10),
                    Text(
                      "Disappearing Messages",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  "For privacy, new messages will disappear from this chat after the set time.",
                  style: TextStyle(color: Colors.white60, fontSize: 12),
                ),
                const SizedBox(height: 18),
                _buildTimerOption(ctx, "Off", 0, currentTimer, () {
                  chatProvider.setDisappearingMessages(
                      widget.connection.connectionId, 0);
                  Navigator.of(ctx).pop();
                }),
                _buildTimerOption(ctx, "24 Hours", 24, currentTimer, () {
                  chatProvider.setDisappearingMessages(
                      widget.connection.connectionId, 24);
                  Navigator.of(ctx).pop();
                }),
                _buildTimerOption(ctx, "7 Days", 168, currentTimer, () {
                  chatProvider.setDisappearingMessages(
                      widget.connection.connectionId, 168);
                  Navigator.of(ctx).pop();
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTimerOption(
    BuildContext context,
    String label,
    int hours,
    int currentSelected,
    VoidCallback onTap,
  ) {
    final isSelected = hours == currentSelected;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        margin: const EdgeInsets.only(bottom: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF2AABEE).withValues(alpha: 0.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? const Color(0xFF2AABEE) : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(
                color: isSelected ? const Color(0xFF2AABEE) : Colors.white,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                fontSize: 14,
              ),
            ),
            const Spacer(),
            if (isSelected)
              const Icon(Icons.check_rounded,
                  color: Color(0xFF2AABEE), size: 18),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chatProvider = context.watch<DirectChatProvider>();
    final currentConn = chatProvider.connections.firstWhere(
      (c) => c.connectionId == widget.connection.connectionId,
      orElse: () => widget.connection,
    );

    final otherUid = currentConn.getOtherUserId(widget.myUid);
    final otherName = currentConn.getOtherUserName(widget.myUid);
    final otherPhoto = currentConn.getOtherUserPhoto(widget.myUid);
    final isOnline = currentConn.isOtherUserOnline(widget.myUid);
    final isMuted = chatProvider.isChatMuted(currentConn.connectionId);

    final messages = chatProvider.activeMessages;
    final photos = messages
        .where((m) => m.type == DirectMessageType.image && !m.isDeleted)
        .toList();
    final videos = messages
        .where((m) => m.type == DirectMessageType.video && !m.isDeleted)
        .toList();
    final links = messages
        .where((m) =>
            (m.type == DirectMessageType.linkShare ||
                m.type == DirectMessageType.watchPartyInvite) &&
            !m.isDeleted)
        .toList();

    String subtitleText;
    if (isOnline) {
      subtitleText = "online";
    } else {
      subtitleText = currentConn.getFormattedLastSeen(widget.myUid);
    }

    // Format phone / handle
    final phoneDisplay = otherUid.length >= 10
        ? "+91 ${otherUid.substring(otherUid.length - 10)}"
        : "+91 6001102901";
    final cleanHandle = otherName.replaceAll(' ', '').replaceAll('❤️', '');
    final usernameDisplay =
        "@${cleanHandle.isNotEmpty ? cleanHandle.toLowerCase() : 'user'}";

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
            color: const Color(0xFF1E293B),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: Colors.white.withValues(alpha: 0.1),
              ),
            ),
            onSelected: (value) {
              if (value == 'block') {
                if (currentConn.isBlockedByMe(widget.myUid)) {
                  _confirmUnblockContact(
                      context, currentConn, otherUid, otherName);
                } else {
                  _confirmBlockContact(context, currentConn, otherUid,
                      otherName, otherPhoto);
                }
              } else if (value == 'clear') {
                _showClearHistoryDialog(context, currentConn.connectionId);
              } else if (value == 'delete') {
                _showDeleteChatDialog(
                    context, currentConn.connectionId, otherName);
              }
            },
            itemBuilder: (ctx) => [
              PopupMenuItem(
                value: 'block',
                child: Row(
                  children: [
                    Icon(
                      currentConn.isBlockedByMe(widget.myUid)
                          ? Icons.lock_open_rounded
                          : Icons.block_rounded,
                      color: currentConn.isBlockedByMe(widget.myUid)
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444),
                      size: 20,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      currentConn.isBlockedByMe(widget.myUid)
                          ? "Unblock $otherName"
                          : "Block $otherName",
                      style: TextStyle(
                        color: currentConn.isBlockedByMe(widget.myUid)
                            ? const Color(0xFF10B981)
                            : const Color(0xFFEF4444),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'clear',
                child: Row(
                  children: [
                    Icon(Icons.cleaning_services_rounded,
                        color: Colors.white70, size: 20),
                    SizedBox(width: 12),
                    Text("Clear Chat History",
                        style: TextStyle(color: Colors.white)),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete_outline_rounded,
                        color: Color(0xFFEF4444), size: 20),
                    SizedBox(width: 12),
                    Text("Delete Contact",
                        style: TextStyle(
                            color: Color(0xFFEF4444),
                            fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            const SizedBox(height: 10),

            // 1. Large Circular Avatar (matching Screenshot 3)
            Center(
              child: Stack(
                children: [
                  Container(
                    width: 104,
                    height: 104,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFFA726), Color(0xFFFF7043)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFFF7043).withValues(alpha: 0.3),
                          blurRadius: 18,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: otherPhoto.isNotEmpty
                        ? ClipOval(
                            child: CachedNetworkImage(
                              imageUrl: otherPhoto,
                              fit: BoxFit.cover,
                            ),
                          )
                        : Center(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  otherName.isNotEmpty
                                      ? otherName[0].toUpperCase()
                                      : 'L',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 38,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const Text(
                                  "❤️",
                                  style: TextStyle(fontSize: 28),
                                ),
                              ],
                            ),
                          ),
                  ),
                  if (isOnline)
                    Positioned(
                      bottom: 4,
                      right: 4,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981),
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: const Color(0xFF0E1621), width: 3),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // 2. User Name (e.g. "Love ❤️") & Subtitle
            Text(
              otherName,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.2,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitleText,
              style: TextStyle(
                color: isOnline
                    ? const Color(0xFF2AABEE)
                    : const Color(0xFF7E90A2),
                fontSize: 13,
                fontWeight: isOnline ? FontWeight.w600 : FontWeight.normal,
              ),
            ),

            const SizedBox(height: 22),

            // 3. Row of 4 Large Action Cards (matching Screenshot 3)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildProfileActionButton(
                    icon: Icons.chat_bubble_rounded,
                    label: "Message",
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  _buildProfileActionButton(
                    icon: isMuted
                        ? Icons.notifications_off_rounded
                        : Icons.notifications_none_rounded,
                    label: isMuted ? "Unmute" : "Mute",
                    onTap: () {
                      if (isMuted) {
                        chatProvider.unmuteChat(currentConn.connectionId);
                      } else {
                        chatProvider.muteChat(currentConn.connectionId);
                      }
                    },
                  ),
                  _buildProfileActionButton(
                    icon: Icons.phone_rounded,
                    label: "Call",
                    onTap: () => _showCallOptionsModal(context),
                  ),
                  _buildProfileActionButton(
                    icon: Icons.live_tv_rounded,
                    label: "Watch Party",
                    badge: "🎬",
                    onTap: () {
                      Navigator.of(context).pop();
                      widget.onOpenWatchParty?.call();
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            // 4. Info Section Box (Mobile, Username with QR Code button - matching Screenshot 3)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFF17212B),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
              ),
              child: Column(
                children: [
                  // Mobile
                  ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
                    title: Text(
                      phoneDisplay,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text(
                      "Mobile",
                      style: TextStyle(
                        color: Color(0xFF7E90A2),
                        fontSize: 12,
                      ),
                    ),
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: phoneDisplay));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text("Phone number copied to clipboard"),
                          duration: Duration(seconds: 1),
                        ),
                      );
                    },
                  ),

                  Divider(color: Colors.white.withValues(alpha: 0.06), height: 1),

                  // Username + QR Code Button
                  ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
                    title: Text(
                      usernameDisplay,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text(
                      "Username",
                      style: TextStyle(
                        color: Color(0xFF7E90A2),
                        fontSize: 12,
                      ),
                    ),
                    trailing: IconButton(
                      icon: const Icon(
                        Icons.qr_code_2_rounded,
                        color: Color(0xFF2AABEE),
                        size: 26,
                      ),
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        ChatQrConnectSheet.show(context);
                      },
                    ),
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: usernameDisplay));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text("Username copied to clipboard"),
                          duration: Duration(seconds: 1),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // 5. Settings Card (Disappearing Messages & Theme)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFF17212B),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
              ),
              child: Column(
                children: [
                  ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
                    leading: const Icon(Icons.timer_outlined,
                        color: Colors.amber, size: 22),
                    title: const Text(
                      "Disappearing Messages",
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          currentConn.disappearingTimerHours == 0
                              ? "Off"
                              : currentConn.disappearingTimerHours == 24
                                  ? "24h"
                                  : "7d",
                          style: TextStyle(
                            color: currentConn.hasDisappearingMessages
                                ? Colors.amber
                                : const Color(0xFF7E90A2),
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.chevron_right_rounded,
                            color: Color(0xFF7E90A2), size: 18),
                      ],
                    ),
                    onTap: () => _showDisappearingMessagesDialog(context),
                  ),

                  Divider(color: Colors.white.withValues(alpha: 0.06), height: 1),

                  ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
                    leading: const Icon(Icons.wallpaper_rounded,
                        color: Color(0xFF2AABEE), size: 22),
                    title: const Text(
                      "Chat Wallpaper & Themes",
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded,
                        color: Color(0xFF7E90A2), size: 18),
                    onTap: () => ChatThemePickerSheet.show(context),
                  ),

                  Divider(color: Colors.white.withValues(alpha: 0.06), height: 1),

                  ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
                    leading: Icon(
                      currentConn.isBlockedByMe(widget.myUid)
                          ? Icons.lock_open_rounded
                          : Icons.block_rounded,
                      color: currentConn.isBlockedByMe(widget.myUid)
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444),
                      size: 22,
                    ),
                    title: Text(
                      currentConn.isBlockedByMe(widget.myUid)
                          ? "Unblock Contact"
                          : "Block Contact",
                      style: TextStyle(
                        color: currentConn.isBlockedByMe(widget.myUid)
                            ? const Color(0xFF10B981)
                            : const Color(0xFFEF4444),
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      currentConn.isBlockedByMe(widget.myUid)
                          ? "You have blocked this contact"
                          : "Block messages and calls from this user",
                      style: const TextStyle(
                        color: Color(0xFF7E90A2),
                        fontSize: 12,
                      ),
                    ),
                    onTap: () {
                      if (currentConn.isBlockedByMe(widget.myUid)) {
                        _confirmUnblockContact(
                            context, currentConn, otherUid, otherName);
                      } else {
                        _confirmBlockContact(context, currentConn, otherUid,
                            otherName, otherPhoto);
                      }
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // 6. Shared Media Tabs (Photos, Videos, Links)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFF17212B),
                borderRadius: BorderRadius.circular(14),
              ),
              child: TabBar(
                controller: _tabController,
                indicator: BoxDecoration(
                  color: const Color(0xFF2AABEE),
                  borderRadius: BorderRadius.circular(12),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                labelColor: Colors.white,
                unselectedLabelColor: const Color(0xFF7E90A2),
                labelStyle:
                    const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                tabs: [
                  Tab(text: "Photos (${photos.length})"),
                  Tab(text: "Videos (${videos.length})"),
                  Tab(text: "Links (${links.length})"),
                ],
              ),
            ),

            const SizedBox(height: 10),

            SizedBox(
              height: 280,
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildPhotosGrid(photos),
                  _buildVideosGrid(videos),
                  _buildLinksList(links),
                ],
              ),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileActionButton({
    required IconData icon,
    required String label,
    String? badge,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: (MediaQuery.of(context).size.width - 64) / 4,
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: const Color(0xFF17212B),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(icon, color: const Color(0xFF2AABEE), size: 22),
                  if (badge != null)
                    Positioned(
                      top: -6,
                      right: -10,
                      child: Text(badge, style: const TextStyle(fontSize: 11)),
                    ),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPhotosGrid(List<DirectChatMessageModel> photos) {
    if (photos.isEmpty) {
      return const Center(
        child: Text("No shared photos",
            style: TextStyle(color: Color(0xFF7E90A2), fontSize: 13)),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
      ),
      itemCount: photos.length,
      itemBuilder: (ctx, i) {
        final p = photos[i];
        final url = p.mediaUrl ?? '';
        return InkWell(
          onTap: () {
            if (url.isNotEmpty) {
              ChatMediaViewerDialog.show(context, mediaUrl: url, title: 'Photo');
            }
          },
          borderRadius: BorderRadius.circular(8),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
            ),
          ),
        );
      },
    );
  }

  Widget _buildVideosGrid(List<DirectChatMessageModel> videos) {
    if (videos.isEmpty) {
      return const Center(
        child: Text("No shared videos",
            style: TextStyle(color: Color(0xFF7E90A2), fontSize: 13)),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
      ),
      itemCount: videos.length,
      itemBuilder: (ctx, i) {
        final v = videos[i];
        final url = v.mediaUrl ?? '';
        return InkWell(
          onTap: () {
            if (url.isNotEmpty) {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => VideoPlayerScreen(
                    link: LinkModel(
                      id: v.id,
                      userId: v.senderId,
                      title: v.text.isNotEmpty ? v.text : 'Shared Video',
                      originalUrl: url,
                      extractedMp4Url: url,
                      createdAt: v.timestamp,
                    ),
                  ),
                ),
              );
            }
          },
          borderRadius: BorderRadius.circular(8),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF1E2938),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Center(
              child: Icon(Icons.play_circle_fill_rounded,
                  color: Color(0xFF2AABEE), size: 36),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLinksList(List<DirectChatMessageModel> links) {
    if (links.isEmpty) {
      return const Center(
        child: Text("No shared links",
            style: TextStyle(color: Color(0xFF7E90A2), fontSize: 13)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: links.length,
      itemBuilder: (ctx, i) {
        final l = links[i];
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF17212B),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              const Icon(Icons.link_rounded, color: Color(0xFF2AABEE), size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l.text,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

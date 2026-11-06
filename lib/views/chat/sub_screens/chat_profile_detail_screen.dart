import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import '../../../utils/constants.dart';
import '../../../models/call_session_model.dart';
import '../../../models/direct_chat_message_model.dart';
import '../../../models/direct_connection_model.dart';
import '../../../models/link_model.dart';
import '../../../models/user_model.dart';
import '../../../providers/direct_chat_provider.dart';
import '../../../providers/direct_call_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../widgets/cnevoz_brand_header.dart';
import '../../player/video_player_screen.dart';
import '../widgets/chat_media_viewer_dialog.dart';
import '../widgets/chat_qr_connect_sheet.dart';
import '../widgets/chat_theme_picker_sheet.dart';
import '../widgets/chat_privacy_settings_sheet.dart';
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
          backgroundColor: AppColors.cardBg,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.block_rounded,
                    color: Color(0xFFEF4444), size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  "Block $otherName?",
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            "Blocked contacts will no longer be able to send you messages or start audio/video calls with you.",
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                "Cancel",
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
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
          backgroundColor: AppColors.cardBg,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.lock_open_rounded,
                    color: Color(0xFF10B981), size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  "Unblock $otherName?",
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            "Are you sure you want to unblock $otherName? They will be able to send you messages and call you again.",
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                "Cancel",
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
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
          backgroundColor: AppColors.cardBg,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(
            "Clear history?",
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.bold,
              fontSize: 17,
            ),
          ),
          content: Text(
            "Are you sure you want to clear chat history? This action cannot be undone.",
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                "Cancel",
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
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
              child: const Text(
                "Clear History",
                style: TextStyle(
                  color: Color(0xFFEF4444),
                  fontWeight: FontWeight.bold,
                ),
              ),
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
          backgroundColor: AppColors.cardBg,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(
            "Delete contact $otherName?",
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.bold,
              fontSize: 17,
            ),
          ),
          content: Text(
            "Are you sure you want to delete this contact and all chat messages?",
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                "Cancel",
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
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
              child: const Text(
                "Delete Contact",
                style: TextStyle(
                  color: Color(0xFFEF4444),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _showCallOptionsModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.cardBg,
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
                    color: AppColors.textSecondary.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.phone_rounded,
                        color: Color(0xFF10B981), size: 22),
                  ),
                  title: Text(
                    "Voice Call",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    "Free encrypted audio call",
                    style: TextStyle(
                        color: AppColors.textSecondary, fontSize: 12),
                  ),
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
                      color: const Color(0xFF0284C7).withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.videocam_rounded,
                        color: Color(0xFF0284C7), size: 22),
                  ),
                  title: Text(
                    "Video Call",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    "HD encrypted WebRTC video call",
                    style: TextStyle(
                        color: AppColors.textSecondary, fontSize: 12),
                  ),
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
      backgroundColor: AppColors.cardBg,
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
                      color: AppColors.textSecondary.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.timer_outlined,
                          color: Colors.amber, size: 22),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      "Disappearing Messages",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  "For privacy, new messages will disappear from this chat after the set time.",
                  style:
                      TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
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
                _buildTimerOption(ctx, "90 Days", 2160, currentTimer, () {
                  chatProvider.setDisappearingMessages(
                      widget.connection.connectionId, 2160);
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
    final primaryAccent = const Color(0xFF0284C7);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? primaryAccent.withValues(alpha: 0.12)
              : AppColors.surface.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? primaryAccent
                : AppColors.cardBorder.withValues(alpha: 0.5),
          ),
        ),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(
                color: isSelected ? primaryAccent : AppColors.textPrimary,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                fontSize: 14,
              ),
            ),
            const Spacer(),
            if (isSelected)
              Icon(Icons.check_circle_rounded, color: primaryAccent, size: 20)
            else
              Icon(Icons.circle_outlined,
                  color: AppColors.textSecondary.withValues(alpha: 0.5),
                  size: 20),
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
        .where((m) => m.type == DirectMessageType.image && !m.isDeleted && !m.isViewOnce)
        .toList();
    final videos = messages
        .where((m) => m.type == DirectMessageType.video && !m.isDeleted && !m.isViewOnce)
        .toList();
    final links = messages
        .where((m) =>
            (m.type == DirectMessageType.linkShare ||
                m.type == DirectMessageType.watchPartyInvite) &&
            !m.isDeleted)
        .toList();

    String subtitleText;
    if (isOnline) {
      subtitleText = "Online";
    } else {
      subtitleText = currentConn.getFormattedLastSeen(widget.myUid);
    }

    // Clean username handle (@user)
    final cleanHandle = otherName
        .replaceAll(' ', '')
        .replaceAll('❤️', '')
        .replaceAll(RegExp(r'[^\w]'), '');
    final usernameDisplay =
        "@${cleanHandle.isNotEmpty ? cleanHandle.toLowerCase() : 'user'}";

    final isLight = ThemeProvider.isCurrentLight;
    final primaryBlue = const Color(0xFF0284C7);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const CnevozBrandHeader(iconSize: 26, fontSize: 16),
        actions: [
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert_rounded, color: AppColors.textPrimary),
            color: AppColors.cardBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: AppColors.cardBorder.withValues(alpha: 0.6),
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
              PopupMenuDivider(
                color: AppColors.divider.withValues(alpha: 0.5),
              ),
              PopupMenuItem(
                value: 'clear',
                child: Row(
                  children: [
                    Icon(Icons.cleaning_services_rounded,
                        color: AppColors.textSecondary, size: 20),
                    const SizedBox(width: 12),
                    Text(
                      "Clear Chat History",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: const [
                    Icon(Icons.delete_outline_rounded,
                        color: Color(0xFFEF4444), size: 20),
                    SizedBox(width: 12),
                    Text(
                      "Delete Contact",
                      style: TextStyle(
                        color: Color(0xFFEF4444),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          children: [
            const SizedBox(height: 8),

            // 1. Sleek Compact Circular Avatar with status badge
            Center(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 78,
                    height: 78,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0284C7), Color(0xFF38BDF8)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      border: Border.all(
                        color: isLight ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
                        width: 2.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isLight ? 0.08 : 0.28),
                          blurRadius: 12,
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
                            child: Text(
                              otherName.isNotEmpty
                                  ? otherName[0].toUpperCase()
                                  : 'U',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 30,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                  ),
                  if (isOnline)
                    Positioned(
                      bottom: 1,
                      right: 1,
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isLight ? Colors.white : const Color(0xFF101820),
                            width: 2.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF10B981).withValues(alpha: 0.45),
                              blurRadius: 4,
                              spreadRadius: 0.5,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 8),

            // 2. User Name & Status
            Text(
              otherName,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 17.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitleText,
              style: TextStyle(
                color: isOnline
                    ? const Color(0xFF10B981)
                    : AppColors.textSecondary,
                fontSize: 11.5,
                fontWeight: isOnline ? FontWeight.w600 : FontWeight.w400,
              ),
            ),

            const SizedBox(height: 14),

            // 3. Compact Row of 4 Structured Action Cards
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
                      HapticFeedback.lightImpact();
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

            const SizedBox(height: 12),

            // 4. Compact Info Section Box (Username)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: AppColors.cardBorder.withValues(alpha: 0.5),
                  width: 0.9,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isLight ? 0.02 : 0.15),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(13),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    Clipboard.setData(ClipboardData(text: usernameDisplay));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        backgroundColor: AppColors.cardBg,
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(
                            color: AppColors.cardBorder.withValues(alpha: 0.5),
                          ),
                        ),
                        content: Row(
                          children: [
                            const Icon(Icons.check_circle_rounded,
                                color: Color(0xFF10B981), size: 16),
                            const SizedBox(width: 8),
                            Text(
                              "Username copied to clipboard",
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w500,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                        duration: const Duration(seconds: 1),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: primaryBlue.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.alternate_email_rounded,
                            color: primaryBlue,
                            size: 17,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                usernameDisplay,
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                "Username • Tap to copy",
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              HapticFeedback.lightImpact();
                              ChatQrConnectSheet.show(
                                context,
                                targetUser: UserModel(
                                  uid: otherUid,
                                  email: '',
                                  displayName: otherName,
                                  photoUrl: otherPhoto,
                                  createdAt: DateTime.now(),
                                ),
                                targetUsername: usernameDisplay,
                              );
                            },
                            child: Container(
                              width: 32,
                              height: 32,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: primaryBlue.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                Icons.qr_code_2_rounded,
                                color: primaryBlue,
                                size: 20,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 12),

            // 5. Compact Settings Card (Disappearing Messages, Chat Privacy & Status, Wallpaper, Block)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: AppColors.cardBorder.withValues(alpha: 0.5),
                  width: 0.9,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isLight ? 0.02 : 0.15),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(13),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    // Disappearing Messages
                    _buildCompactSettingsRow(
                      icon: Icons.timer_outlined,
                      iconColor: Colors.amber,
                      iconBg: Colors.amber.withValues(alpha: 0.12),
                      title: "Disappearing Messages",
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            currentConn.disappearingTimerHours == 0
                                ? "Off"
                                : currentConn.disappearingTimerHours == 24
                                    ? "24h"
                                    : currentConn.disappearingTimerHours == 168
                                        ? "7d"
                                        : "${currentConn.disappearingTimerHours}h",
                            style: TextStyle(
                              color: currentConn.hasDisappearingMessages
                                  ? Colors.amber
                                  : AppColors.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 3),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: AppColors.textSecondary.withValues(alpha: 0.6),
                            size: 16,
                          ),
                        ],
                      ),
                      onTap: () => _showDisappearingMessagesDialog(context),
                    ),

                    Divider(
                      color: AppColors.divider.withValues(alpha: 0.4),
                      height: 1,
                      indent: 52,
                    ),

                    // Chat Privacy & Status
                    _buildCompactSettingsRow(
                      icon: Icons.security_rounded,
                      iconColor: const Color(0xFF38BDF8),
                      iconBg: const Color(0xFF38BDF8).withValues(alpha: 0.12),
                      title: "Chat Privacy & Status",
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textSecondary.withValues(alpha: 0.6),
                        size: 16,
                      ),
                      onTap: () => ChatPrivacySettingsSheet.show(context),
                    ),

                    Divider(
                      color: AppColors.divider.withValues(alpha: 0.4),
                      height: 1,
                      indent: 52,
                    ),

                    // Chat Wallpaper & Themes
                    _buildCompactSettingsRow(
                      icon: Icons.image_outlined,
                      iconColor: primaryBlue,
                      iconBg: primaryBlue.withValues(alpha: 0.12),
                      title: "Chat Wallpaper & Themes",
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textSecondary.withValues(alpha: 0.6),
                        size: 16,
                      ),
                      onTap: () => ChatThemePickerSheet.show(context, chatId: currentConn.connectionId, chatName: otherName),
                    ),

                    Divider(
                      color: AppColors.divider.withValues(alpha: 0.4),
                      height: 1,
                      indent: 52,
                    ),

                    // Block Contact
                    _buildCompactSettingsRow(
                      icon: currentConn.isBlockedByMe(widget.myUid)
                          ? Icons.lock_open_rounded
                          : Icons.block_rounded,
                      iconColor: currentConn.isBlockedByMe(widget.myUid)
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444),
                      iconBg: (currentConn.isBlockedByMe(widget.myUid)
                              ? const Color(0xFF10B981)
                              : const Color(0xFFEF4444))
                          .withValues(alpha: 0.12),
                      title: currentConn.isBlockedByMe(widget.myUid)
                          ? "Unblock Contact"
                          : "Block Contact",
                      subtitle: currentConn.isBlockedByMe(widget.myUid)
                          ? "You have blocked this contact"
                          : "Block messages and calls from this user",
                      titleColor: currentConn.isBlockedByMe(widget.myUid)
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textSecondary.withValues(alpha: 0.6),
                        size: 16,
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
            ),

            const SizedBox(height: 12),

            // 6. Compact Shared Media Pill Tabs (Photos, Videos, Links)
            Container(
              height: 34,
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppColors.cardBorder.withValues(alpha: 0.5),
                  width: 0.9,
                ),
              ),
              child: TabBar(
                controller: _tabController,
                indicator: BoxDecoration(
                  color: primaryBlue,
                  borderRadius: BorderRadius.circular(8),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                labelColor: Colors.white,
                unselectedLabelColor: AppColors.textSecondary,
                labelStyle: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
                dividerColor: Colors.transparent,
                tabs: [
                  Tab(text: "Photos (${photos.length})"),
                  Tab(text: "Videos (${videos.length})"),
                  Tab(text: "Links (${links.length})"),
                ],
              ),
            ),

            const SizedBox(height: 10),

            // Media Content Container with Systematic Empty States
            SizedBox(
              height: 180,
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildPhotosSection(photos),
                  _buildVideosSection(videos),
                  _buildLinksSection(links),
                ],
              ),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildCompactSettingsRow({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    String? subtitle,
    Color? titleColor,
    required Widget trailing,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8.5),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: iconColor, size: 16),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: titleColor ?? AppColors.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            trailing,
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
    final isLight = ThemeProvider.isCurrentLight;
    final primaryBlue = const Color(0xFF0284C7);
    final cardWidth = (MediaQuery.of(context).size.width - 54) / 4;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: cardWidth,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppColors.cardBorder.withValues(alpha: 0.5),
              width: 0.9,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isLight ? 0.02 : 0.15),
                blurRadius: 5,
                offset: const Offset(0, 1.5),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: primaryBlue.withValues(alpha: 0.10),
                  shape: BoxShape.circle,
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    Icon(icon, color: primaryBlue, size: 16.5),
                    if (badge != null)
                      Positioned(
                        top: -4,
                        right: -6,
                        child: Text(badge, style: const TextStyle(fontSize: 9.5)),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 5),
              Text(
                label,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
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

  Widget _buildPhotosSection(List<DirectChatMessageModel> photos) {
    if (photos.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.image_outlined,
              size: 34,
              color: AppColors.textSecondary.withValues(alpha: 0.35),
            ),
            const SizedBox(height: 6),
            Text(
              "No Photos Yet",
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              "Shared photos will appear here.",
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11,
              ),
            ),
          ],
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      physics: const BouncingScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: photos.length,
      itemBuilder: (ctx, i) {
        final p = photos[i];
        final url = p.mediaUrl ?? '';
        return InkWell(
          onTap: () {
            if (url.isNotEmpty) {
              ChatMediaViewerDialog.show(context,
                  mediaUrl: url, title: 'Photo');
            }
          },
          borderRadius: BorderRadius.circular(10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
            ),
          ),
        );
      },
    );
  }

  Widget _buildVideosSection(List<DirectChatMessageModel> videos) {
    if (videos.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.smart_display_outlined,
              size: 34,
              color: AppColors.textSecondary.withValues(alpha: 0.35),
            ),
            const SizedBox(height: 6),
            Text(
              "No Videos Yet",
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              "Shared videos will appear here.",
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11,
              ),
            ),
          ],
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      physics: const BouncingScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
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
                    isTempPlayback: true,
                    link: LinkModel(
                      id: 'temp_chat_${v.id}',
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
          borderRadius: BorderRadius.circular(10),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.cardBorder.withValues(alpha: 0.5),
              ),
            ),
            child: const Center(
              child: Icon(Icons.play_circle_fill_rounded,
                  color: Color(0xFF0284C7), size: 36),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLinksSection(List<DirectChatMessageModel> links) {
    if (links.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.link_rounded,
              size: 34,
              color: AppColors.textSecondary.withValues(alpha: 0.35),
            ),
            const SizedBox(height: 6),
            Text(
              "No Links Yet",
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              "Shared links will appear here.",
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11,
              ),
            ),
          ],
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      physics: const BouncingScrollPhysics(),
      itemCount: links.length,
      itemBuilder: (ctx, i) {
        final l = links[i];
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppColors.cardBorder.withValues(alpha: 0.5),
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.link_rounded,
                    color: Color(0xFF0284C7), size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l.text,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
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

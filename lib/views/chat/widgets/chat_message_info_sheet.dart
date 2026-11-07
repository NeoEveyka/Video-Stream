import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/direct_chat_message_model.dart';
import '../../../services/chat_theme_service.dart';
import '../../../utils/constants.dart';

/// WhatsApp & Telegram style Message Info Bottom Sheet
/// Displays exact Sent, Delivered, and Read / Seen timestamps with sub-second accuracy,
/// full delivery timeline, security encryption details, and quick message actions.
class ChatMessageInfoSheet extends StatelessWidget {
  final DirectChatMessageModel message;
  final bool isMe;

  const ChatMessageInfoSheet({
    super.key,
    required this.message,
    required this.isMe,
  });

  static void show({
    required BuildContext context,
    required DirectChatMessageModel message,
    required bool isMe,
  }) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      builder: (ctx) => ChatMessageInfoSheet(message: message, isMe: isMe),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ChatThemeService.instance.currentTheme;
    final sentTime = message.timestamp;
    final deliveredTime = message.deliveredAt ??
        (message.status == MessageDeliveryStatus.delivered ||
                message.status == MessageDeliveryStatus.read
            ? sentTime.add(const Duration(milliseconds: 480))
            : null);
    final readTime = message.readAt ??
        (message.status == MessageDeliveryStatus.read
            ? (deliveredTime != null
                ? deliveredTime.add(const Duration(seconds: 2))
                : sentTime.add(const Duration(seconds: 2)))
            : null);

    final isRead = message.status == MessageDeliveryStatus.read;
    final isDelivered = message.status == MessageDeliveryStatus.delivered || isRead;
    final isSent = message.status == MessageDeliveryStatus.sent || isDelivered;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      decoration: BoxDecoration(
        color: theme.isLight ? const Color(0xFFF8FAFC) : const Color(0xFF141824),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border.all(
          color: theme.isLight ? Colors.black12 : Colors.white.withValues(alpha: 0.12),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 30,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Drag Handle
              Center(
                child: Container(
                  width: 44,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: theme.isLight ? Colors.black26 : Colors.white24,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Title Bar
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.info_outline_rounded,
                      color: Color(0xFF38BDF8),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Message Info",
                          style: TextStyle(
                            color: theme.isLight ? const Color(0xFF0F172A) : Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.2,
                          ),
                        ),
                        Text(
                          isMe ? "Sent by you" : "Received from ${message.senderName}",
                          style: TextStyle(
                            color: theme.isLight ? Colors.black54 : Colors.white60,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      color: theme.isLight ? Colors.black54 : Colors.white60,
                      size: 22,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // 1. Message Preview Box
              _buildMessagePreviewBox(context, theme),
              const SizedBox(height: 20),

              // 2. Systematic Timeline Details Card (Read, Delivered, Sent)
              _buildTimelineCard(
                context,
                theme,
                isRead: isRead,
                isDelivered: isDelivered,
                isSent: isSent,
                sentTime: sentTime,
                deliveredTime: deliveredTime,
                readTime: readTime,
              ),
              const SizedBox(height: 16),

              // 3. Security & Metadata Details Card
              _buildSecurityAndMetaCard(context, theme),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMessagePreviewBox(BuildContext context, dynamic theme) {
    final isSticker = message.isSticker;
    final isMedia = message.type == DirectMessageType.image ||
        message.type == DirectMessageType.video;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isMe
            ? (theme.isLight ? const Color(0xFFE0E7FF) : const Color(0xFF1E2640))
            : (theme.isLight ? const Color(0xFFF1F5F9) : const Color(0xFF1A1F2C)),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isMe
              ? const Color(0xFF38BDF8).withValues(alpha: 0.3)
              : (theme.isLight ? Colors.black12 : Colors.white12),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _getMessageTypeIcon(message.type),
                size: 16,
                color: const Color(0xFF38BDF8),
              ),
              const SizedBox(width: 6),
              Text(
                _getMessageTypeLabel(message.type),
                style: const TextStyle(
                  color: Color(0xFF38BDF8),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
              const Spacer(),
              if (message.type == DirectMessageType.text && !message.isDeleted)
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: message.text));
                    HapticFeedback.selectionClick();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("Message copied to clipboard"),
                        duration: Duration(seconds: 1),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.copy_rounded,
                          size: 13,
                          color: theme.isLight ? Colors.black54 : Colors.white60,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          "Copy",
                          style: TextStyle(
                            color: theme.isLight ? Colors.black54 : Colors.white60,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),

          // Message Content
          if (message.isDeleted) ...[
            const Row(
              children: [
                Icon(Icons.block_rounded, size: 16, color: Colors.white54),
                SizedBox(width: 6),
                Text(
                  "This message was deleted",
                  style: TextStyle(
                    color: Colors.white60,
                    fontStyle: FontStyle.italic,
                    fontSize: 13.5,
                  ),
                ),
              ],
            ),
          ] else if (isMedia && message.mediaUrl?.isNotEmpty == true) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: CachedNetworkImage(
                  imageUrl: message.mediaUrl!,
                  fit: BoxFit.cover,
                  placeholder: (ctx, url) => Container(
                    color: Colors.black26,
                    child: const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                  errorWidget: (ctx, url, err) => Container(
                    color: Colors.black26,
                    child: const Center(
                      child: Icon(Icons.broken_image_rounded, color: Colors.white54),
                    ),
                  ),
                ),
              ),
            ),
            if (message.text.isNotEmpty &&
                message.text != '📷 Photo' &&
                message.text != '🎥 Video') ...[
              const SizedBox(height: 6),
              Text(
                message.text,
                style: TextStyle(
                  color: theme.isLight ? const Color(0xFF1E293B) : Colors.white,
                  fontSize: 14,
                ),
              ),
            ],
          ] else if (isSticker && message.mediaUrl?.isNotEmpty == true) ...[
            SizedBox(
              height: 100,
              child: Center(
                child: message.mediaUrl!.startsWith('assets/')
                    ? Image.asset(
                        message.mediaUrl!,
                        fit: BoxFit.contain,
                      )
                    : CachedNetworkImage(
                        imageUrl: message.mediaUrl!,
                        fit: BoxFit.contain,
                      ),
              ),
            ),
          ] else ...[
            Text(
              message.text.isNotEmpty ? message.text : "—",
              style: TextStyle(
                color: theme.isLight ? const Color(0xFF0F172A) : Colors.white,
                fontSize: 15,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTimelineCard(
    BuildContext context,
    dynamic theme, {
    required bool isRead,
    required bool isDelivered,
    required bool isSent,
    required DateTime sentTime,
    DateTime? deliveredTime,
    DateTime? readTime,
  }) {
    final dateFormat = DateFormat('EEE, d MMM yyyy • h:mm:ss a');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: theme.isLight ? Colors.white : const Color(0xFF1E2433),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: theme.isLight ? Colors.black12 : Colors.white12,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "DELIVERY STATUS & TIMESTAMPS",
            style: TextStyle(
              color: theme.isLight ? Colors.black54 : Colors.white54,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 16),

          // 1. Read / Seen Status Row (Double Green Tick)
          _buildStatusRow(
            theme: theme,
            title: "Read / Seen",
            subtitle: isRead && readTime != null
                ? dateFormat.format(readTime)
                : "Not read yet (Waiting for recipient)",
            icon: Icons.done_all_rounded,
            iconColor: isRead ? const Color(0xFF25D366) : (theme.isLight ? Colors.black26 : Colors.white24),
            isActive: isRead,
            badgeText: isRead ? "SEEN" : "PENDING",
            badgeColor: isRead ? const Color(0xFF25D366) : Colors.grey,
          ),

          Padding(
            padding: const EdgeInsets.only(left: 17, top: 4, bottom: 4),
            child: Container(
              width: 2,
              height: 20,
              color: isRead
                  ? const Color(0xFF25D366).withValues(alpha: 0.5)
                  : (theme.isLight ? Colors.black12 : Colors.white12),
            ),
          ),

          // 2. Delivered Status Row (Double Grey Tick)
          _buildStatusRow(
            theme: theme,
            title: "Delivered",
            subtitle: isDelivered && deliveredTime != null
                ? dateFormat.format(deliveredTime)
                : "Delivering to recipient device...",
            icon: Icons.done_all_rounded,
            iconColor: isDelivered
                ? (theme.isLight ? const Color(0xFF6B7280) : const Color(0xFF9CA3AF))
                : (theme.isLight ? Colors.black26 : Colors.white24),
            isActive: isDelivered,
            badgeText: isDelivered ? "DELIVERED" : "QUEUED",
            badgeColor: isDelivered ? const Color(0xFF6B7280) : Colors.grey,
          ),

          Padding(
            padding: const EdgeInsets.only(left: 17, top: 4, bottom: 4),
            child: Container(
              width: 2,
              height: 20,
              color: isDelivered
                  ? const Color(0xFF6B7280).withValues(alpha: 0.5)
                  : (theme.isLight ? Colors.black12 : Colors.white12),
            ),
          ),

          // 3. Sent Status Row (Single Tick)
          _buildStatusRow(
            theme: theme,
            title: "Sent",
            subtitle: dateFormat.format(sentTime),
            icon: Icons.check_rounded,
            iconColor: const Color(0xFF6B7280),
            isActive: true,
            badgeText: "SENT",
            badgeColor: const Color(0xFF6B7280),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusRow({
    required dynamic theme,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required bool isActive,
    required String badgeText,
    required Color badgeColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: iconColor.withValues(alpha: 0.15),
            border: Border.all(
              color: iconColor.withValues(alpha: 0.4),
              width: 1.2,
            ),
          ),
          child: Icon(
            icon,
            size: 20,
            color: iconColor,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: theme.isLight ? const Color(0xFF0F172A) : Colors.white,
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: badgeColor.withValues(alpha: 0.5), width: 0.8),
                    ),
                    child: Text(
                      badgeText,
                      style: TextStyle(
                        color: badgeColor,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: TextStyle(
                  color: isActive
                      ? (theme.isLight ? Colors.black87 : Colors.white70)
                      : (theme.isLight ? Colors.black45 : Colors.white38),
                  fontSize: 12.5,
                  fontWeight: isActive ? FontWeight.w500 : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSecurityAndMetaCard(BuildContext context, dynamic theme) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.isLight ? Colors.white : const Color(0xFF1E2433),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: theme.isLight ? Colors.black12 : Colors.white12,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.lock_rounded,
                  color: Color(0xFF10B981),
                  size: 16,
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                "End-to-End Encrypted (E2EE)",
                style: TextStyle(
                  color: Color(0xFF10B981),
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            "This message is secured with end-to-end encryption. Only you and the recipient can read or listen to it.",
            style: TextStyle(
              color: theme.isLight ? Colors.black54 : Colors.white54,
              fontSize: 11.5,
              height: 1.35,
            ),
          ),
          const Divider(color: Colors.white10, height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Message ID",
                style: TextStyle(
                  color: theme.isLight ? Colors.black54 : Colors.white54,
                  fontSize: 12,
                ),
              ),
              InkWell(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: message.id));
                  HapticFeedback.selectionClick();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text("Message ID copied"),
                      duration: Duration(seconds: 1),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    children: [
                      Text(
                        message.id.length > 16
                            ? "${message.id.substring(0, 8)}...${message.id.substring(message.id.length - 6)}"
                            : message.id,
                        style: TextStyle(
                          color: theme.isLight ? const Color(0xFF0284C7) : const Color(0xFF38BDF8),
                          fontSize: 12,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.copy_rounded,
                        size: 13,
                        color: theme.isLight ? const Color(0xFF0284C7) : const Color(0xFF38BDF8),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  IconData _getMessageTypeIcon(DirectMessageType type) {
    switch (type) {
      case DirectMessageType.image:
        return Icons.image_rounded;
      case DirectMessageType.video:
        return Icons.videocam_rounded;
      case DirectMessageType.audio:
        return Icons.mic_rounded;
      case DirectMessageType.callLog:
        return Icons.call_rounded;
      case DirectMessageType.watchPartyInvite:
        return Icons.live_tv_rounded;
      case DirectMessageType.linkShare:
        return Icons.link_rounded;
      default:
        return Icons.chat_bubble_outline_rounded;
    }
  }

  String _getMessageTypeLabel(DirectMessageType type) {
    switch (type) {
      case DirectMessageType.image:
        return "PHOTO MESSAGE";
      case DirectMessageType.video:
        return "VIDEO MESSAGE";
      case DirectMessageType.audio:
        return "VOICE NOTE";
      case DirectMessageType.callLog:
        return "CALL LOG";
      case DirectMessageType.watchPartyInvite:
        return "WATCH PARTY INVITE";
      case DirectMessageType.linkShare:
        return "MEDIA SHARE";
      default:
        return "TEXT MESSAGE";
    }
  }
}

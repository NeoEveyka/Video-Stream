import 'package:flutter/material.dart';
import '../../../models/direct_chat_message_model.dart';
import '../../../utils/constants.dart';

class ChatReplyPreviewBar extends StatelessWidget {
  final DirectChatMessageModel replyMessage;
  final VoidCallback onCancel;
  final VoidCallback? onTap;

  const ChatReplyPreviewBar({
    super.key,
    required this.replyMessage,
    required this.onCancel,
    this.onTap,
  });

  String _getPreviewText() {
    if (replyMessage.type == DirectMessageType.image) return "📷 Photo";
    if (replyMessage.type == DirectMessageType.video) return "🎥 Video";
    if (replyMessage.type == DirectMessageType.audio) return "🎙️ Voice Message";
    if (replyMessage.type == DirectMessageType.watchPartyInvite) return "🎬 Watch Party";
    if (replyMessage.type == DirectMessageType.linkShare) return "🔗 Shared Video";
    return replyMessage.text;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF16202A).withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Left Accent Strip
          Container(
            width: 3.5,
            height: 36,
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),

          // Quoted info (Clickable to scroll to target)
          Expanded(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.reply_rounded,
                            size: 14, color: AppColors.primaryLight),
                        const SizedBox(width: 4),
                        Text(
                          "Replying to ${replyMessage.senderName.isNotEmpty ? replyMessage.senderName : 'Friend'}",
                          style: TextStyle(
                            color: AppColors.primaryLight,
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _getPreviewText(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Cancel Button (X)
          InkWell(
            onTap: onCancel,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.08),
              ),
              child: const Icon(Icons.close_rounded,
                  color: Colors.white70, size: 16),
            ),
          ),
        ],
      ),
    );
  }
}

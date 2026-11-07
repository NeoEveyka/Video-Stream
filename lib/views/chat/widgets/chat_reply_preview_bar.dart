import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../../models/direct_chat_message_model.dart';
import '../../../services/chat_theme_service.dart';

class ChatReplyPreviewBar extends StatelessWidget {
  final DirectChatMessageModel replyMessage;
  final VoidCallback onCancel;
  final VoidCallback? onTap;
  final bool isEmbedded;
  final ChatThemeModel? currentTheme;
  final String? chatId;

  const ChatReplyPreviewBar({
    super.key,
    required this.replyMessage,
    required this.onCancel,
    this.onTap,
    this.isEmbedded = false,
    this.currentTheme,
    this.chatId,
  });

  String _getPreviewText() {
    // 🔒 View Once: show lock label — no content preview
    if (replyMessage.isViewOnce) return "🔒 View once photo";
    if (replyMessage.isSticker) return "🎨 Sticker";
    if (replyMessage.type == DirectMessageType.image) return "📷 Photo";
    if (replyMessage.type == DirectMessageType.video) return "🎥 Video";
    if (replyMessage.type == DirectMessageType.audio) return "🎙️ Voice Message";
    if (replyMessage.type == DirectMessageType.watchPartyInvite) return "🎬 Watch Party";
    if (replyMessage.type == DirectMessageType.linkShare) return "🔗 Shared Video";
    return replyMessage.text.isNotEmpty ? replyMessage.text : "Message";
  }

  Widget? _buildQuotedThumbnail() {
    // 🔒 View Once: NEVER show thumbnail — show lock icon instead
    if (replyMessage.isViewOnce) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: 36,
          height: 36,
          color: Colors.black26,
          child: const Icon(Icons.lock_outline_rounded, size: 18, color: Colors.white60),
        ),
      );
    }
    if (replyMessage.type == DirectMessageType.image) {
      if (replyMessage.localFilePath != null &&
          File(replyMessage.localFilePath!).existsSync()) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Image.file(
            File(replyMessage.localFilePath!),
            width: 36,
            height: 36,
            fit: BoxFit.cover,
            cacheWidth: 80,
          ),
        );
      } else if (replyMessage.mediaUrl != null &&
          replyMessage.mediaUrl!.isNotEmpty) {
        if (replyMessage.mediaUrl!.startsWith('assets/')) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.asset(
              replyMessage.mediaUrl!,
              width: 36,
              height: 36,
              fit: BoxFit.contain,
            ),
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: CachedNetworkImage(
            imageUrl: replyMessage.mediaUrl!,
            width: 36,
            height: 36,
            fit: BoxFit.cover,
            memCacheWidth: 80,
            placeholder: (ctx, url) => Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.black12,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(Icons.image, size: 16, color: Colors.grey),
            ),
            errorWidget: (ctx, url, error) => const SizedBox(),
          ),
        );
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ChatThemeService.instance,
      builder: (context, _) {
        final currentTheme = this.currentTheme ??
            ChatThemeService.instance.getEffectiveTheme(chatId ?? replyMessage.chatId);
        final isLight = currentTheme.isLight;
        final thumbnailWidget = _buildQuotedThumbnail();

        final decoration = isEmbedded
            ? BoxDecoration(
                color: isLight
                    ? const Color(0xFFF1F5F9)
                    : const Color(0xFF18222D),
                border: Border(
                  bottom: BorderSide(
                    color: isLight
                        ? const Color(0xFFE2E8F0)
                        : currentTheme.podBorder.withValues(alpha: 0.8),
                    width: 0.8,
                  ),
                ),
              )
            : BoxDecoration(
                color: isLight
                    ? const Color(0xFFFFFFFF)
                    : currentTheme.podBackground,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isLight
                      ? const Color(0xFFE2E8F0)
                      : currentTheme.podBorder,
                  width: 0.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isLight ? 0.05 : 0.30),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              );

        return Container(
          margin: isEmbedded
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          padding: const EdgeInsets.fromLTRB(10, 7, 8, 7),
          decoration: decoration,
          child: Row(
            children: [
              // Left Accent Strip (Curved Pill)
              Container(
                width: 3.5,
                height: 36,
                decoration: BoxDecoration(
                  color: currentTheme.accentColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),

              // Quoted Info (Clickable to scroll & highlight target)
              Expanded(
                child: InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.reply_rounded,
                                size: 14, color: currentTheme.accentColor),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                "Replying to ${replyMessage.senderName.isNotEmpty ? replyMessage.senderName : 'Friend'}",
                                style: TextStyle(
                                  color: currentTheme.accentColor,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _getPreviewText(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isLight
                                ? const Color(0xFF475569)
                                : currentTheme.textSecondary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Optional Thumbnail Preview (if replying to photo/media)
              if (thumbnailWidget != null) ...[
                const SizedBox(width: 8),
                thumbnailWidget,
              ],

              const SizedBox(width: 6),

              // Cancel Button (X)
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onCancel,
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isLight
                          ? Colors.black.withValues(alpha: 0.05)
                          : Colors.white.withValues(alpha: 0.08),
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      color: isLight
                          ? const Color(0xFF64748B)
                          : currentTheme.textSecondary,
                      size: 16,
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
}

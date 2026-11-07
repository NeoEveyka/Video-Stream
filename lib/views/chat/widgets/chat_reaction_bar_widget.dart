import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../../../services/chat_local_storage_service.dart';
import '../../../models/direct_chat_message_model.dart';
import '../../../utils/constants.dart';
import 'direct_media_share_sheet.dart';

class ChatReactionBarWidget {
  static const List<String> defaultEmojis = ['❤️', '👍', '😂', '😮', '😢', '🔥', '🎉'];

  static void show({
    required BuildContext context,
    required DirectChatMessageModel message,
    required bool isMe,
    required Function(String emoji) onReact,
    required VoidCallback onReply,
    required VoidCallback onDelete,
    VoidCallback? onInfo,
  }) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          decoration: BoxDecoration(
            color: const Color(0xFF1E222B),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.5),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Top Emoji Reaction Row
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: defaultEmojis.map((emoji) {
                    return InkWell(
                      onTap: () {
                        Navigator.of(ctx).pop();
                        onReact(emoji);
                      },
                      borderRadius: BorderRadius.circular(20),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: Text(
                          emoji,
                          style: const TextStyle(fontSize: 28),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),

              const Divider(color: Colors.white10, height: 24),

              // Action Buttons List
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  // 1. Reply
                  _buildActionButton(
                    icon: Icons.reply_rounded,
                    label: "Reply",
                    color: AppColors.primaryLight,
                    onTap: () {
                      Navigator.of(ctx).pop();
                      onReply();
                    },
                  ),

                  // 2. Info / Seen Timestamps
                  if (onInfo != null && !message.isDeleted)
                    _buildActionButton(
                      icon: Icons.info_outline_rounded,
                      label: "Info",
                      color: const Color(0xFF38BDF8),
                      onTap: () {
                        Navigator.of(ctx).pop();
                        onInfo();
                      },
                    ),

                  // 3. Copy Text
                  if (message.type == DirectMessageType.text && !message.isDeleted)
                    _buildActionButton(
                      icon: Icons.copy_rounded,
                      label: "Copy",
                      color: Colors.tealAccent,
                      onTap: () {
                        Navigator.of(ctx).pop();
                        Clipboard.setData(ClipboardData(text: message.text));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text("Message copied to clipboard"),
                            duration: Duration(seconds: 1),
                          ),
                        );
                      },
                    ),

                  // 3.2 Forward (WhatsApp-style: 0ms instant, no re-upload)
                  if (!message.isDeleted && !message.isViewOnce)
                    _buildActionButton(
                      icon: Icons.forward_rounded,
                      label: "Forward",
                      color: const Color(0xFF60A5FA),
                      onTap: () {
                        Navigator.of(ctx).pop();
                        DirectMediaShareSheet.showForForward(context, message);
                      },
                    ),

                  // 3.5 Save to Gallery (For Images & Videos)
                  if ((message.type == DirectMessageType.image ||
                          message.type == DirectMessageType.video) &&
                      !message.isDeleted &&
                      !message.isViewOnce)
                    _buildActionButton(
                      icon: Icons.download_rounded,
                      label: "Save",
                      color: const Color(0xFF10B981),
                      onTap: () {
                        Navigator.of(ctx).pop();
                        _saveMessageToGallery(context, message);
                      },
                    ),

                  // 4. Delete (Available for all messages if not already deleted)
                  if (!message.isDeleted)
                    _buildActionButton(
                      icon: Icons.delete_outline_rounded,
                      label: "Delete",
                      color: AppColors.danger,
                      onTap: () {
                        Navigator.of(ctx).pop();
                        onDelete();
                      },
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  /// WhatsApp-style time duration limit for "Delete for everyone" (48 hours)
  static const Duration deleteForEveryoneLimit = Duration(hours: 48);

  /// WhatsApp-style Delete Dialog: Delete for Everyone (strictly within 48h) / Delete for Me / Cancel
  static void showDeleteDialog({
    required BuildContext context,
    required bool isMe,
    DateTime? messageTimestamp,
    bool isAlreadyDeleted = false,
    required VoidCallback onDeleteForEveryone,
    required VoidCallback onDeleteForMe,
  }) {
    HapticFeedback.selectionClick();

    final bool isExpired = messageTimestamp != null &&
        DateTime.now().difference(messageTimestamp) > deleteForEveryoneLimit;
    final canDeleteForEveryone = isMe && !isAlreadyDeleted && !isExpired;

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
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
                child: const Icon(Icons.delete_forever_rounded,
                    color: Color(0xFFEF4444), size: 20),
              ),
              const SizedBox(width: 12),
              const Text(
                "Delete message?",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isMe
                    ? (canDeleteForEveryone
                        ? "You can delete this message for everyone or only for yourself."
                        : "This message was sent more than 48 hours ago. 'Delete for everyone' is no longer available.")
                    : "Delete this message from your device history?",
                style: const TextStyle(color: Colors.white70, fontSize: 13.5),
              ),
              if (isMe && !canDeleteForEveryone) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline_rounded, color: Colors.amber, size: 16),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          "WhatsApp limit: 48 hours",
                          style: TextStyle(color: Colors.amber, fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          actionsAlignment: MainAxisAlignment.end,
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text("Cancel",
                  style: TextStyle(
                      color: Color(0xFF7E90A2), fontWeight: FontWeight.bold)),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                onDeleteForMe();
              },
              child: const Text("Delete for me",
                  style: TextStyle(
                      color: Color(0xFF818CF8), fontWeight: FontWeight.bold)),
            ),
            if (canDeleteForEveryone)
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEF4444),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                onPressed: () {
                  Navigator.of(ctx).pop();
                  onDeleteForEveryone();
                },
                child: const Text("Delete for everyone",
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
          ],
        );
      },
    );
  }

  static Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
  /// Helper to save a chat media message directly to device gallery
  static Future<void> _saveMessageToGallery(
      BuildContext context, DirectChatMessageModel message) async {
    HapticFeedback.mediumImpact();
    try {
      Uint8List? bytes;
      final type = message.type;
      final ext = type == DirectMessageType.video ? '.mp4' : '.jpg';

      if (message.localFilePath != null &&
          File(message.localFilePath!).existsSync()) {
        bytes = await File(message.localFilePath!).readAsBytes();
      } else if (message.mediaUrl != null && message.mediaUrl!.isNotEmpty) {
        final resp = await http
            .get(Uri.parse(message.mediaUrl!))
            .timeout(const Duration(seconds: 25));
        if (resp.statusCode == 200) {
          bytes = resp.bodyBytes;
        }
      }

      if (bytes != null && bytes.isNotEmpty) {
        final fileName =
            "${type.name}_${DateTime.now().millisecondsSinceEpoch}$ext";
        await ChatLocalStorageService.saveFileToPublicGallery(
          bytes: bytes,
          fileName: fileName,
          type: type,
        );

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Saved to Gallery"),
              backgroundColor: Color(0xFF10B981),
              duration: Duration(seconds: 2),
            ),
          );
        }
      } else {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(type == DirectMessageType.video
                  ? "Video is not available"
                  : "Photo is not available"),
              backgroundColor: const Color(0xFFEF4444),
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message.type == DirectMessageType.video
                ? "Video is not available"
                : "Photo is not available"),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    }
  }
}
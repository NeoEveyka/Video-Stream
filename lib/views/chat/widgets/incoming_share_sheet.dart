import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../models/direct_connection_model.dart';
import '../../../models/link_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/direct_chat_provider.dart';
import '../../../providers/link_provider.dart';
import '../../../services/url_extractor_service.dart';
import '../../../utils/constants.dart';
import '../../../utils/responsive_util.dart';
import '../../../widgets/fast_network_image.dart';
import '../../../widgets/in_app_notification.dart';
import '../../player/video_player_screen.dart';
import 'direct_media_share_sheet.dart';

class IncomingSharePayload {
  final String rawText;
  final String? url;
  final String? filePath;
  final String title;
  final String? thumbnail;
  final int? durationMs;
  final String mediaType; // 'video', 'link', 'image', 'file', 'text'

  const IncomingSharePayload({
    required this.rawText,
    this.url,
    this.filePath,
    required this.title,
    this.thumbnail,
    this.durationMs,
    required this.mediaType,
  });

  bool get isVideo => mediaType == 'video';
  bool get isImage => mediaType == 'image';
  bool get isUrl => url != null && url!.isNotEmpty;
  String get effectivePlaybackUrl => (filePath != null && filePath!.isNotEmpty) ? filePath! : (url ?? rawText);
}

class IncomingShareSheet extends StatefulWidget {
  final IncomingSharePayload payload;

  const IncomingShareSheet({
    super.key,
    required this.payload,
  });

  static Future<void> show(BuildContext context, IncomingSharePayload payload) {
    final isDesktop = ResponsiveUtil.isDesktop(context);
    if (isDesktop) {
      return showDialog(
        context: context,
        barrierColor: Colors.black.withValues(alpha: 0.65),
        builder: (_) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 30),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480, maxHeight: 720),
              child: IncomingShareSheet(payload: payload),
            ),
          ),
        ),
      );
    } else {
      return showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black.withValues(alpha: 0.70),
        builder: (_) => IncomingShareSheet(payload: payload),
      );
    }
  }

  @override
  State<IncomingShareSheet> createState() => _IncomingShareSheetState();
}

class _IncomingShareSheetState extends State<IncomingShareSheet> {
  bool _isSaving = false;
  final Set<String> _sentFriendIds = {};
  final Map<String, bool> _sendingState = {};

  void _playDirectly() {
    Navigator.of(context).pop();

    final authUser = context.read<AuthProvider>().userModel;
    final playbackTarget = widget.payload.effectivePlaybackUrl;

    final tempLink = LinkModel(
      id: 'shared_${DateTime.now().millisecondsSinceEpoch}',
      userId: authUser.uid.isNotEmpty ? authUser.uid : 'guest',
      title: widget.payload.title.isNotEmpty ? widget.payload.title : "Shared Video",
      originalUrl: playbackTarget,
      thumbnailUrl: widget.payload.thumbnail ?? '',
      isPublic: false,
      createdAt: DateTime.now(),
    );

    HapticFeedback.mediumImpact();

    Navigator.of(context).push(
      VideoPlayerScreen.route(link: tempLink, isTempPlayback: true),
    );
  }

  void _openChatShareSheet() {
    Navigator.of(context).pop();

    final playbackTarget = widget.payload.effectivePlaybackUrl;
    final shareType = widget.payload.isVideo
        ? 'video'
        : (widget.payload.isImage ? 'image' : 'link');

    DirectMediaShareSheet.showGeneric(
      context,
      shareType: shareType,
      title: widget.payload.title,
      url: playbackTarget,
      thumbnailUrl: widget.payload.thumbnail,
      duration: widget.payload.durationMs != null
          ? "${(widget.payload.durationMs! / 1000).round()}s"
          : null,
    );
  }

  Future<void> _sendDirectlyToFriend(DirectConnectionModel conn) async {
    final chatProvider = context.read<DirectChatProvider>();
    final authUser = context.read<AuthProvider>().userModel;
    final currentUserId = authUser.uid;
    if (currentUserId.isEmpty) return;

    final otherUserId = conn.getOtherUserId(currentUserId);
    if (_sentFriendIds.contains(otherUserId) || (_sendingState[otherUserId] ?? false)) {
      return;
    }

    setState(() {
      _sendingState[otherUserId] = true;
    });

    try {
      final playbackTarget = widget.payload.effectivePlaybackUrl;
      final isLocal = !playbackTarget.startsWith('http://') &&
          !playbackTarget.startsWith('https://') &&
          File(playbackTarget).existsSync();

      if (isLocal && widget.payload.isVideo) {
        await chatProvider.sendVideo(
          connectionId: conn.connectionId,
          receiverId: otherUserId,
          customFilePath: playbackTarget,
          caption: widget.payload.title,
        );
      } else if (isLocal && widget.payload.isImage) {
        await chatProvider.sendImage(
          connectionId: conn.connectionId,
          receiverId: otherUserId,
          customFilePath: playbackTarget,
          caption: widget.payload.title,
        );
      } else {
        await chatProvider.sendRichMediaShare(
          connectionId: conn.connectionId,
          receiverId: otherUserId,
          shareType: widget.payload.isVideo ? 'video' : 'link',
          title: widget.payload.title,
          url: playbackTarget,
          thumbnailUrl: widget.payload.thumbnail,
          caption: "Shared via CNEVOZ",
        );
      }

      if (mounted) {
        setState(() {
          _sendingState[otherUserId] = false;
          _sentFriendIds.add(otherUserId);
        });
        HapticFeedback.lightImpact();
        InAppNotification.show(
          context,
          title: "Sent to ${conn.getOtherUserName(currentUserId)} ✅",
          message: widget.payload.title,
          type: NotificationType.success,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _sendingState[otherUserId] = false;
        });
        InAppNotification.show(
          context,
          title: "Send Failed",
          message: e.toString(),
          type: NotificationType.error,
        );
      }
    }
  }

  Future<void> _saveToLibrary() async {
    final targetUrl = widget.payload.url ?? widget.payload.effectivePlaybackUrl;
    if (targetUrl.isEmpty) return;

    final auth = context.read<AuthProvider>();
    final user = auth.userModel;
    if (user.uid.isEmpty) {
      InAppNotification.show(
        context,
        title: "Sign In Required",
        message: "Please sign in to save videos to your library.",
        type: NotificationType.warning,
      );
      return;
    }

    final linkProvider = context.read<LinkProvider>();
    if (linkProvider.isUrlAlreadySaved(targetUrl)) {
      InAppNotification.show(
        context,
        title: "Already Saved",
        message: "This link is already in your library.",
        type: NotificationType.info,
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final extractResult = await UrlExtractorService.extractMediaUrl(targetUrl);
      final finalTitle = (extractResult.title != null && extractResult.title!.isNotEmpty)
          ? extractResult.title!
          : (widget.payload.title.isNotEmpty ? widget.payload.title : "Shared Video Link");

      final finalThumb = (extractResult.thumbnailUrl != null && extractResult.thumbnailUrl!.isNotEmpty)
          ? extractResult.thumbnailUrl!
          : (widget.payload.thumbnail ?? "");

      final extractedUrl = (extractResult.extractedMp4Url != null &&
              UrlExtractorService.shouldSaveExtractedUrl(extractResult.extractedMp4Url!))
          ? extractResult.extractedMp4Url
          : null;

      final finalLink = LinkModel(
        id: 'share_${DateTime.now().millisecondsSinceEpoch}',
        userId: user.uid,
        userName: user.displayName,
        userAvatar: user.photoUrl,
        title: finalTitle,
        originalUrl: targetUrl,
        extractedMp4Url: extractedUrl,
        thumbnailUrl: finalThumb,
        isPublic: false,
        createdAt: DateTime.now(),
      );

      await linkProvider.addLink(finalLink);

      if (mounted) {
        setState(() => _isSaving = false);
        Navigator.of(context).pop();
        InAppNotification.show(
          context,
          title: "Saved to Library 📥",
          message: finalTitle,
          type: NotificationType.success,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        InAppNotification.show(
          context,
          title: "Could not save link",
          message: e.toString(),
          type: NotificationType.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final primaryColor = AppColors.primary;

    final sheetBg = isLight ? const Color(0xFFFFFFFF) : const Color(0xFF14171C);
    final cardBg = isLight ? const Color(0xFFF3F4F6) : const Color(0xFF1E232B);
    final textPrimary = isLight ? const Color(0xFF111827) : Colors.white;
    final textSecondary = isLight ? const Color(0xFF6B7280) : const Color(0xFF9CA3AF);
    final borderColor = isLight ? const Color(0xFFE5E7EB) : Colors.white.withValues(alpha: 0.10);

    final authUser = context.watch<AuthProvider>().userModel;
    final chatProvider = context.watch<DirectChatProvider>();
    final seenUserIds = <String>{};
    final List<DirectConnectionModel> connections = [];
    if (authUser.uid.isNotEmpty) {
      for (final c in chatProvider.connections) {
        if (!c.isConnected) continue;
        final otherId = c.getOtherUserId(authUser.uid);
        if (otherId.isNotEmpty && !seenUserIds.contains(otherId)) {
          seenUserIds.add(otherId);
          connections.add(c);
        }
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 30,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag Handle
              Center(
                child: Container(
                  width: 42,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: isLight ? Colors.grey.shade300 : Colors.white24,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Title Bar
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.share_rounded,
                      size: 20,
                      color: primaryColor,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Shared Content",
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                        Text(
                          "Choose how you want to use this item",
                          style: TextStyle(
                            fontSize: 12,
                            color: textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: textSecondary, size: 22),
                    onPressed: () => Navigator.of(context).pop(),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Media Preview Card
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  children: [
                    // Thumbnail or Icon
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: 72,
                        height: 52,
                        child: _buildMediaThumbnail(primaryColor),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Details
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.payload.title,
                            maxLines: 2,
                            overflow: widget.payload.title.length > 60
                                ? TextOverflow.ellipsis
                                : TextOverflow.fade,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: textPrimary,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: primaryColor.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  _getTypeLabel(),
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: primaryColor,
                                  ),
                                ),
                              ),
                              if (widget.payload.url != null) ...[
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    Uri.tryParse(widget.payload.url!)?.host ?? widget.payload.url!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // ── ACTION 1: DIRECT VIDEO PLAY ──
              InkWell(
                onTap: _playDirectly,
                borderRadius: BorderRadius.circular(18),
                child: Ink(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        primaryColor,
                        primaryColor.withValues(alpha: 0.85),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: primaryColor.withValues(alpha: 0.35),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.20),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            Text(
                              "Direct Video Play",
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                letterSpacing: -0.2,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              "तुरन्त चलाएं • Watch directly in full player",
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.arrow_forward_ios_rounded,
                        color: Colors.white70,
                        size: 16,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // ── ACTION 2: SHARE TO CHAT ──
              Container(
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InkWell(
                      onTap: _openChatShareSheet,
                      borderRadius: BorderRadius.circular(18),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981).withValues(alpha: 0.15),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.chat_bubble_rounded,
                                color: Color(0xFF10B981),
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "Share to Chat",
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w700,
                                      color: textPrimary,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    "चैट में भेजें • Choose friend to share with",
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: primaryColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    "Choose",
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: primaryColor,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(Icons.arrow_forward_ios_rounded, size: 10, color: primaryColor),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Quick Friend Bar if connected friends exist
                    if (connections.isNotEmpty) ...[
                      Divider(height: 1, thickness: 1, color: borderColor),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Quick Send to Friend:",
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: textSecondary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              height: 64,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: connections.length > 8 ? 8 : connections.length,
                                separatorBuilder: (context, index) => const SizedBox(width: 12),
                                itemBuilder: (context, idx) {
                                  final conn = connections[idx];
                                  final otherId = conn.getOtherUserId(authUser.uid);
                                  final name = conn.getOtherUserName(authUser.uid);
                                  final photo = conn.getOtherUserPhoto(authUser.uid);
                                  final isSending = _sendingState[otherId] ?? false;
                                  final isSent = _sentFriendIds.contains(otherId);

                                  return InkWell(
                                    onTap: () => _sendDirectlyToFriend(conn),
                                    borderRadius: BorderRadius.circular(12),
                                    child: SizedBox(
                                      width: 58,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Stack(
                                            children: [
                                              CircleAvatar(
                                                radius: 20,
                                                backgroundColor: primaryColor.withValues(alpha: 0.15),
                                                child: photo.isNotEmpty
                                                    ? ClipOval(
                                                        child: FastNetworkImage(
                                                          imageUrl: photo,
                                                          width: 40,
                                                          height: 40,
                                                          fit: BoxFit.cover,
                                                        ),
                                                      )
                                                    : Text(
                                                        name.isNotEmpty ? name[0].toUpperCase() : '?',
                                                        style: TextStyle(
                                                          fontWeight: FontWeight.w700,
                                                          color: primaryColor,
                                                        ),
                                                      ),
                                              ),
                                              if (isSent)
                                                Positioned(
                                                  right: 0,
                                                  bottom: 0,
                                                  child: Container(
                                                    padding: const EdgeInsets.all(2),
                                                    decoration: const BoxDecoration(
                                                      color: Color(0xFF10B981),
                                                      shape: BoxShape.circle,
                                                    ),
                                                    child: const Icon(
                                                      Icons.check_rounded,
                                                      size: 10,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                ),
                                              if (isSending)
                                                Positioned.fill(
                                                  child: Container(
                                                    decoration: BoxDecoration(
                                                      color: Colors.black45,
                                                      shape: BoxShape.circle,
                                                    ),
                                                    padding: const EdgeInsets.all(8),
                                                    child: const CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            isSent ? "Sent!" : name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: 10,
                                              color: isSent ? const Color(0xFF10B981) : textPrimary,
                                              fontWeight: isSent ? FontWeight.w700 : FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // ── ACTION 3: SAVE TO LIBRARY (Optional tertiary) ──
              if (widget.payload.isUrl)
                OutlinedButton.icon(
                  onPressed: _isSaving ? null : _saveToLibrary,
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: borderColor),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: _isSaving
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: primaryColor),
                        )
                      : Icon(Icons.bookmark_add_outlined, size: 18, color: textSecondary),
                  label: Text(
                    _isSaving ? "Saving..." : "Save to My Library",
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: textSecondary,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMediaThumbnail(Color primaryColor) {
    if (widget.payload.thumbnail != null && widget.payload.thumbnail!.isNotEmpty) {
      final thumb = widget.payload.thumbnail!;
      if (thumb.startsWith('http')) {
        return FastNetworkImage(
          imageUrl: thumb,
          fit: BoxFit.cover,
        );
      } else if (File(thumb).existsSync()) {
        return Image.file(
          File(thumb),
          fit: BoxFit.cover,
        );
      }
    }

    final IconData iconData;
    if (widget.payload.isVideo) {
      iconData = Icons.videocam_rounded;
    } else if (widget.payload.isImage) {
      iconData = Icons.image_rounded;
    } else {
      iconData = Icons.link_rounded;
    }

    return Container(
      color: primaryColor.withValues(alpha: 0.12),
      child: Center(
        child: Icon(iconData, color: primaryColor, size: 28),
      ),
    );
  }

  String _getTypeLabel() {
    if (widget.payload.url != null) {
      final u = widget.payload.url!.toLowerCase();
      if (u.contains('youtube.com') || u.contains('youtu.be')) return "YouTube";
      if (u.contains('.m3u8')) return "HLS Stream";
      if (u.contains('.mp4')) return "MP4 Video";
      return "Web Stream";
    }
    if (widget.payload.isVideo) return "Video File";
    if (widget.payload.isImage) return "Image";
    return "Content";
  }
}

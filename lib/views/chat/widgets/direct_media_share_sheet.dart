import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../models/album_model.dart';
import '../../../models/channel_model.dart';
import '../../../models/direct_connection_model.dart';
import '../../../models/link_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/direct_chat_provider.dart';
import '../../../utils/responsive_util.dart';
import '../../../utils/string_utils.dart';
import '../../../widgets/fast_network_image.dart';
import '../../../widgets/in_app_notification.dart';
import '../../../services/deep_link_service.dart';
import '../../../services/plugin_playback_helper.dart';

class DirectMediaShareSheet extends StatefulWidget {
  final String shareType; // 'video', 'movie', 'album', 'liveTv', 'extractedLink', 'image', 'link'
  final String title;
  final String url;
  final String? thumbnailUrl;
  final String? subtitle;
  final String? duration;
  final String? quality;
  final String? albumId;
  final String? channelName;
  final String? channelLogo;
  final String? streamUrl;
  final String? category;
  final double? price;
  final int? itemCount;
  final Map<String, dynamic>? extraMeta;

  const DirectMediaShareSheet({
    super.key,
    required this.shareType,
    required this.title,
    required this.url,
    this.thumbnailUrl,
    this.subtitle,
    this.duration,
    this.quality,
    this.albumId,
    this.channelName,
    this.channelLogo,
    this.streamUrl,
    this.category,
    this.price,
    this.itemCount,
    this.extraMeta,
  });

  /// Helper: Show for Link / Video / Movie
  static Future<void> showForLink(
    BuildContext context,
    LinkModel link, {
    Map<String, dynamic>? extraData,
  }) {
    String type = link.isImage ? 'image' : 'video';
    // Always preserve the permanent originalUrl so receiver can re-resolve fresh stream tokens
    String permanentUrl = (link.originalUrl.isNotEmpty && !link.originalUrl.contains('.r2.cloudflarestorage.com'))
        ? link.originalUrl
        : ((link.extractedMp4Url != null && link.extractedMp4Url!.isNotEmpty)
            ? link.extractedMp4Url!
            : link.originalUrl);

    final detectedPlugin = PluginPlaybackHelper.detectPlugin(
      url: permanentUrl,
      linkId: link.id,
      category: link.category,
      title: link.title,
      extra: extraData,
    );

    String effectiveId = link.id;
    if (detectedPlugin != null) {
      if (detectedPlugin.isHdhub && !effectiveId.startsWith('hd_')) {
        effectiveId = 'hd_$effectiveId';
      } else if (detectedPlugin.isFrameXTV && !effectiveId.startsWith('framextv_')) {
        effectiveId = 'framextv_$effectiveId';
      } else if (detectedPlugin.isWowMovie && !effectiveId.startsWith('wowmovie_')) {
        effectiveId = 'wowmovie_$effectiveId';
      } else if (detectedPlugin.isVegaMovies && !effectiveId.startsWith('vm_')) {
        effectiveId = 'vm_$effectiveId';
      } else if (detectedPlugin.isDesi49 && !effectiveId.startsWith('desi49_')) {
        effectiveId = 'desi49_$effectiveId';
      } else if (detectedPlugin.isKamaBaba && !effectiveId.startsWith('kb_')) {
        effectiveId = 'kb_$effectiveId';
      } else if (detectedPlugin.isPimpbunny && !effectiveId.startsWith('pimpbunny_')) {
        effectiveId = 'pimpbunny_$effectiveId';
      } else if (detectedPlugin.isPornhub && !effectiveId.startsWith('pornhub_')) {
        effectiveId = 'pornhub_$effectiveId';
      } else if (detectedPlugin.isXHamster && !effectiveId.startsWith('xhamster_')) {
        effectiveId = 'xhamster_$effectiveId';
      }
    }

    return _showModal(
      context,
      DirectMediaShareSheet(
        shareType: type,
        title: link.title,
        url: permanentUrl,
        thumbnailUrl: link.thumbnailUrl,
        subtitle: link.userName.isNotEmpty ? link.userName : (link.isImage ? 'Image' : 'Video'),
        duration: link.duration,
        category: link.category,
        streamUrl: link.extractedMp4Url,
        extraMeta: {
          'linkId': effectiveId,
          'isExtracted': link.isExtracted,
          'originalUrl': link.originalUrl,
          'extractedMp4Url': link.extractedMp4Url ?? '',
          'isImage': link.isImage,
          'pluginId': detectedPlugin?.id ?? (extraData?['pluginId']?.toString() ?? ''),
          'userName': link.userName,
          ...?extraData,
        },
      ),
    );
  }

  /// Helper: Show for Album
  static Future<void> showForAlbum(BuildContext context, AlbumModel album) {
    return _showModal(
      context,
      DirectMediaShareSheet(
        shareType: 'album',
        title: album.title,
        url: album.coverUrl,
        thumbnailUrl: album.coverUrl,
        subtitle: "${album.videoCount} Videos • ${album.userName}",
        albumId: album.id,
        price: album.isPaid ? album.price : null,
        itemCount: album.videoCount,
        extraMeta: {
          'albumId': album.id,
          'isPaid': album.isPaid,
          'price': album.price,
          'videoCount': album.videoCount,
          'photoCount': album.photoCount,
          'subAlbumCount': album.subAlbumCount,
          'coverUrl': album.coverUrl,
          'description': album.description,
        },
      ),
    );
  }

  /// Helper: Show for Live TV Channel
  static Future<void> showForChannel(BuildContext context, ChannelModel channel) {
    return _showModal(
      context,
      DirectMediaShareSheet(
        shareType: 'liveTv',
        title: channel.name,
        url: channel.streamUrl,
        thumbnailUrl: channel.logoUrl,
        subtitle: "${channel.groupTitle} • ${channel.quality.toUpperCase()}",
        channelName: channel.name,
        channelLogo: channel.logoUrl,
        streamUrl: channel.streamUrl,
        quality: channel.quality,
        category: channel.groupTitle,
        extraMeta: {
          'channelName': channel.name,
          'logoUrl': channel.logoUrl,
          'streamUrl': channel.streamUrl,
          'quality': channel.quality,
          'groupTitle': channel.groupTitle,
          'isYouTube': channel.isYouTube,
          'isTwitch': channel.isTwitch,
        },
      ),
    );
  }

  /// Helper: Generic custom share
  static Future<void> showGeneric(
    BuildContext context, {
    required String shareType,
    required String title,
    required String url,
    String? thumbnailUrl,
    String? subtitle,
    String? duration,
    String? quality,
    Map<String, dynamic>? extraData,
  }) {
    return _showModal(
      context,
      DirectMediaShareSheet(
        shareType: shareType,
        title: title,
        url: url,
        thumbnailUrl: thumbnailUrl,
        subtitle: subtitle,
        duration: duration,
        quality: quality,
        extraMeta: extraData,
      ),
    );
  }

  static Future<void> _showModal(BuildContext context, Widget child) {
    final isDesktop = ResponsiveUtil.isDesktop(context);

    if (isDesktop) {
      return showDialog(
        context: context,
        barrierColor: Colors.black.withValues(alpha: 0.65),
        builder: (dialogCtx) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 30),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480, maxHeight: 680),
              child: child,
            ),
          ),
        ),
      );
    } else {
      return showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetCtx) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetCtx).viewInsets.bottom,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetCtx).size.height * 0.85,
            ),
            child: child,
          ),
        ),
      );
    }
  }

  @override
  State<DirectMediaShareSheet> createState() => _DirectMediaShareSheetState();
}

class _DirectMediaShareSheetState extends State<DirectMediaShareSheet> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _captionController = TextEditingController();

  final Map<String, bool> _sendingState = {};
  final Set<String> _sentSet = {};
  String _searchQuery = '';
  String? _shortShareUrl;
  bool _isGeneratingShortLink = false;

  @override
  void initState() {
    super.initState();
    _pregenerateShortLink();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim().toLowerCase();
      });
    });
  }

  void _pregenerateShortLink() async {
    setState(() => _isGeneratingShortLink = true);
    final link = await DeepLinkService.createShortShareUrl(
      url: widget.url,
      title: widget.title,
      thumbnailUrl: widget.thumbnailUrl,
      category: widget.category,
      shareType: widget.shareType,
      linkId: widget.extraMeta?['linkId']?.toString(),
    );
    if (mounted) {
      setState(() {
        _shortShareUrl = link;
        _isGeneratingShortLink = false;
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _captionController.dispose();
    super.dispose();
  }

  Future<void> _sendToFriend(DirectConnectionModel conn) async {
    final chatProvider = context.read<DirectChatProvider>();
    final authUser = context.read<AuthProvider>().userModel;
    final currentUserId = authUser.uid;
    if (currentUserId.isEmpty) return;

    final otherUserId = conn.getOtherUserId(currentUserId);
    if (_sentSet.contains(otherUserId) || (_sendingState[otherUserId] ?? false)) {
      return;
    }

    setState(() {
      _sendingState[otherUserId] = true;
    });

    try {
      await chatProvider.sendRichMediaShare(
        connectionId: conn.connectionId,
        receiverId: otherUserId,
        shareType: widget.shareType,
        title: widget.title,
        url: widget.url,
        thumbnailUrl: widget.thumbnailUrl,
        caption: _captionController.text.trim(),
        duration: widget.duration,
        quality: widget.quality,
        albumId: widget.albumId,
        channelName: widget.channelName,
        channelLogo: widget.channelLogo,
        streamUrl: widget.streamUrl,
        category: widget.category,
        price: widget.price,
        itemCount: widget.itemCount,
        extra: widget.extraMeta,
      );

      if (mounted) {
        setState(() {
          _sendingState[otherUserId] = false;
          _sentSet.add(otherUserId);
        });

        HapticFeedback.mediumImpact();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _sendingState[otherUserId] = false;
        });
        InAppNotification.show(
          context,
          title: "Failed to Send",
          message: e.toString(),
          type: NotificationType.error,
        );
      }
    }
  }

  void _copyLink() async {
    final linkToCopy = _shortShareUrl ??
        await DeepLinkService.createShortShareUrl(
          url: widget.url,
          title: widget.title,
          thumbnailUrl: widget.thumbnailUrl,
          category: widget.category,
          shareType: widget.shareType,
          linkId: widget.extraMeta?['linkId']?.toString(),
        );

    await Clipboard.setData(ClipboardData(text: linkToCopy));
    if (mounted) {
      InAppNotification.show(
        context,
        title: "Short Link Copied 📋",
        message: linkToCopy,
        type: NotificationType.success,
      );
    }
  }

  void _shareToWhatsApp() {
    DeepLinkService.shareToWhatsApp(
      title: widget.title,
      url: widget.url,
      thumbnailUrl: widget.thumbnailUrl,
      category: widget.category,
      shareType: widget.shareType,
      linkId: widget.extraMeta?['linkId']?.toString(),
    );
  }

  void _shareViaOtherApps() {
    DeepLinkService.shareMediaWithThumbnail(
      title: widget.title,
      url: widget.url,
      thumbnailUrl: widget.thumbnailUrl,
      category: widget.category,
      shareType: widget.shareType,
      linkId: widget.extraMeta?['linkId']?.toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = ResponsiveUtil.isDesktop(context);
    final chatProvider = context.watch<DirectChatProvider>();
    final authUser = context.watch<AuthProvider>().userModel;
    final currentUserId = authUser.uid;

    // Filter connected friends
    final allConnections = chatProvider.connections.where((c) => c.isConnected).toList();
    final filteredConnections = allConnections.where((c) {
      if (_searchQuery.isEmpty) return true;
      final name = c.getOtherUserName(currentUserId).toLowerCase();
      final id = c.getOtherUserId(currentUserId).toLowerCase();
      return name.contains(_searchQuery) || id.contains(_searchQuery);
    }).toList();

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF13151B).withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(isDesktop ? 20 : 24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.6),
            blurRadius: 30,
            spreadRadius: 5,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(isDesktop ? 20 : 24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Column(
            mainAxisSize: isDesktop ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Header Drag Handle / Title Bar
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2AABEE).withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.send_rounded,
                        color: Color(0xFF2AABEE),
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        "Share to Direct Chat",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white60, size: 20),
                      splashRadius: 20,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),

              // 2. Media Preview Card
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _buildMediaPreviewBanner(),
              ),

              const SizedBox(height: 12),

              // 3. Search Bar
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: TextField(
                    controller: _searchController,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    cursorColor: const Color(0xFF2AABEE),
                    decoration: InputDecoration(
                      hintText: "Search friends...",
                      hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.4), fontSize: 13),
                      prefixIcon: Icon(Icons.search_rounded, color: Colors.white.withValues(alpha: 0.5), size: 18),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, color: Colors.white60, size: 16),
                              onPressed: () => _searchController.clear(),
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // 4. Friends List / Grid
              Flexible(
                fit: isDesktop ? FlexFit.tight : FlexFit.loose,
                child: filteredConnections.isEmpty
                    ? _buildEmptyConnections(allConnections.isEmpty)
                    : ListView.separated(
                        shrinkWrap: !isDesktop,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        itemCount: filteredConnections.length,
                        separatorBuilder: (context, index) => const Divider(color: Colors.white10, height: 1),
                        itemBuilder: (context, index) {
                          final conn = filteredConnections[index];
                          return _buildFriendTile(conn, currentUserId, chatProvider);
                        },
                      ),
              ),

              const SizedBox(height: 8),

              // 5. Caption Input Field
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 12),
                      const Icon(Icons.edit_note_rounded, color: Colors.white38, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _captionController,
                          style: const TextStyle(color: Colors.white, fontSize: 13),
                          cursorColor: const Color(0xFF2AABEE),
                          decoration: const InputDecoration(
                            hintText: "Write a message / caption...",
                            hintStyle: TextStyle(color: Colors.white38, fontSize: 13),
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(vertical: 10),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 6. Short Link Preview Pill
              Container(
                margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.link_rounded, color: Color(0xFFA855F7), size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _isGeneratingShortLink
                            ? "Generating Short App Link..."
                            : (_shortShareUrl ?? DeepLinkService.createVideoShareUrl(url: widget.url, title: widget.title)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: _isGeneratingShortLink ? Colors.white38 : Colors.white70,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                    if (_isGeneratingShortLink)
                      const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(strokeWidth: 1.5, color: Color(0xFFA855F7)),
                      )
                    else
                      InkWell(
                        onTap: _copyLink,
                        borderRadius: BorderRadius.circular(6),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(Icons.copy_rounded, color: Colors.white54, size: 14),
                        ),
                      ),
                  ],
                ),
              ),

              // 7. Bottom Action Quick-Buttons (WhatsApp, Copy Link, Share via...)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Row(
                  children: [
                    // Dedicated WhatsApp Share Button
                    Expanded(
                      flex: 4,
                      child: _buildActionButton(
                        icon: Icons.chat_bubble_rounded,
                        label: "WhatsApp",
                        onTap: _shareToWhatsApp,
                        backgroundColor: const Color(0xFF25D366).withValues(alpha: 0.16),
                        textColor: const Color(0xFF25D366),
                        borderColor: const Color(0xFF25D366).withValues(alpha: 0.4),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Copy Link Button
                    Expanded(
                      flex: 3,
                      child: _buildActionButton(
                        icon: Icons.copy_rounded,
                        label: "Copy",
                        onTap: _copyLink,
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Native Share Sheet Button
                    Expanded(
                      flex: 4,
                      child: _buildActionButton(
                        icon: Icons.ios_share_rounded,
                        label: "Share via...",
                        onTap: _shareViaOtherApps,
                        backgroundColor: const Color(0xFF7C3AED).withValues(alpha: 0.14),
                        textColor: const Color(0xFFA78BFA),
                        borderColor: const Color(0xFF7C3AED).withValues(alpha: 0.35),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Mini Top Media Preview Banner
  Widget _buildMediaPreviewBanner() {
    final isVideo = widget.shareType == 'video' || widget.shareType == 'movie';
    final isAlbum = widget.shareType == 'album';
    final isLiveTv = widget.shareType == 'liveTv';
    final isImage = widget.shareType == 'image';

    final Color badgeColor;
    final String badgeLabel;
    final IconData badgeIcon;

    if (isAlbum) {
      badgeColor = const Color(0xFFA855F7);
      badgeLabel = "ALBUM";
      badgeIcon = Icons.folder_special_rounded;
    } else if (isLiveTv) {
      badgeColor = const Color(0xFFFF334B);
      badgeLabel = "LIVE TV";
      badgeIcon = Icons.live_tv_rounded;
    } else if (isImage) {
      badgeColor = Colors.cyan;
      badgeLabel = "IMAGE";
      badgeIcon = Icons.image_rounded;
    } else {
      badgeColor = const Color(0xFF2AABEE);
      badgeLabel = "VIDEO";
      badgeIcon = Icons.play_circle_fill_rounded;
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: badgeColor.withValues(alpha: 0.3), width: 1),
      ),
      child: Row(
        children: [
          // Thumbnail / Cover preview
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: 58,
              height: 58,
              color: Colors.black38,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (widget.thumbnailUrl != null && widget.thumbnailUrl!.isNotEmpty)
                    FastNetworkImage(
                      imageUrl: widget.thumbnailUrl!,
                      fit: BoxFit.cover,
                      memCacheWidth: 120,
                    )
                  else
                    Center(
                      child: Icon(badgeIcon, color: badgeColor, size: 28),
                    ),
                  if (isVideo)
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 16),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          // Title and Subtitle
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: badgeColor.withValues(alpha: 0.4), width: 0.8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(badgeIcon, color: badgeColor, size: 10),
                          const SizedBox(width: 3),
                          Text(
                            badgeLabel,
                            style: TextStyle(
                              color: badgeColor,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.duration != null && widget.duration!.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Text(
                        widget.duration!,
                        style: const TextStyle(color: Colors.white54, fontSize: 10, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  StringUtils.cleanMediaTitle(widget.title),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    height: 1.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (widget.subtitle != null && widget.subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    widget.subtitle!,
                    style: const TextStyle(color: Colors.white60, fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Individual Friend Row with Send Action
  Widget _buildFriendTile(
    DirectConnectionModel conn,
    String currentUserId,
    DirectChatProvider chatProvider,
  ) {
    final otherUserId = conn.getOtherUserId(currentUserId);
    final otherUserName = conn.getOtherUserName(currentUserId);
    final otherUserPhoto = conn.getOtherUserPhoto(currentUserId);
    final isOnline = conn.isOtherUserOnline(currentUserId);
    final isSending = _sendingState[otherUserId] ?? false;
    final isSent = _sentSet.contains(otherUserId);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          // Avatar + Online Green Indicator
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white24, width: 1.2),
                ),
                child: ClipOval(
                  child: otherUserPhoto.isNotEmpty
                      ? FastNetworkImage(
                          imageUrl: otherUserPhoto,
                          fit: BoxFit.cover,
                          memCacheWidth: 100,
                        )
                      : Container(
                          color: const Color(0xFF2AABEE).withValues(alpha: 0.25),
                          child: Center(
                            child: Text(
                              (otherUserName.isNotEmpty ? otherUserName[0] : 'U').toUpperCase(),
                              style: const TextStyle(
                                color: Color(0xFF2AABEE),
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ),
                ),
              ),
              if (isOnline)
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: const Color(0xFF22C55E),
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFF13151B), width: 2),
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(width: 12),

          // Friend Name
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  otherUserName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  isOnline ? "Active now" : "Offline",
                  style: TextStyle(
                    color: isOnline ? const Color(0xFF22C55E) : Colors.white38,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),

          // Action Button (Send / Sent Checkmark)
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
            child: isSent
                ? Container(
                    key: const ValueKey('sent'),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xFF22C55E).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFF22C55E), width: 1),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_rounded, color: Color(0xFF22C55E), size: 14),
                        SizedBox(width: 4),
                        Text(
                          "Sent",
                          style: TextStyle(
                            color: Color(0xFF22C55E),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  )
                : isSending
                    ? Container(
                        key: const ValueKey('sending'),
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.white12,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white70,
                          ),
                        ),
                      )
                    : ElevatedButton(
                        key: const ValueKey('send'),
                        onPressed: () => _sendToFriend(conn),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2AABEE),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                          elevation: 0,
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              "Send",
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                            SizedBox(width: 4),
                            Icon(Icons.send_rounded, size: 12),
                          ],
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  /// Empty Connections State
  Widget _buildEmptyConnections(bool noFriendsAtAll) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              noFriendsAtAll ? Icons.people_outline_rounded : Icons.search_off_rounded,
              color: Colors.white30,
              size: 40,
            ),
            const SizedBox(height: 10),
            Text(
              noFriendsAtAll
                  ? "No connected friends found."
                  : "No contacts match \"$_searchQuery\"",
              style: const TextStyle(color: Colors.white60, fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  /// Quick Action Button (Copy link, Native Share, WhatsApp)
  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? backgroundColor,
    Color? textColor,
    Color? borderColor,
  }) {
    final effectiveBg = backgroundColor ?? Colors.white.withValues(alpha: 0.08);
    final effectiveText = textColor ?? Colors.white;
    final effectiveBorder = borderColor ?? Colors.white12;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: effectiveBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: effectiveBorder),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: effectiveText, size: 16),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: effectiveText,
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

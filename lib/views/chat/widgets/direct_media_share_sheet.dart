import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../models/album_model.dart';
import '../../../models/channel_model.dart';
import '../../../models/direct_connection_model.dart';
import '../../../models/direct_chat_message_model.dart';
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
  final DirectChatMessageModel? forwardMessageModel;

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
    this.forwardMessageModel,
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

  /// Helper: Forward Message (zero re-upload deduplication)
  static Future<void> showForForward(
    BuildContext context,
    DirectChatMessageModel message,
  ) {
    if (message.isViewOnce) return Future.value();
    final isMedia = message.type == DirectMessageType.image ||
        message.type == DirectMessageType.video;
    final title = isMedia
        ? (message.text.isNotEmpty && message.text != '📷 Photo' && message.text != '🎥 Video'
            ? message.text
            : (message.type == DirectMessageType.image ? '📷 Photo' : '🎥 Video'))
        : message.text;

    return _showModal(
      context,
      DirectMediaShareSheet(
        shareType: 'forward',
        title: title,
        url: message.mediaUrl ?? '',
        thumbnailUrl: message.extraData?['thumb'] as String?,
        forwardMessageModel: message,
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
              constraints: const BoxConstraints(maxWidth: 480, maxHeight: 720),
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
        barrierColor: Colors.black.withValues(alpha: 0.65),
        builder: (sheetCtx) => child,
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
      if (widget.forwardMessageModel != null) {
        await chatProvider.forwardMessage(
          originalMessage: widget.forwardMessageModel!,
          targetConnectionId: conn.connectionId,
          targetReceiverId: otherUserId,
        );
      } else {
        final isLocalFile = !widget.url.startsWith('http://') &&
            !widget.url.startsWith('https://') &&
            File(widget.url).existsSync();

        if (isLocalFile && widget.shareType == 'video') {
          await chatProvider.sendVideo(
            connectionId: conn.connectionId,
            receiverId: otherUserId,
            customFilePath: widget.url,
            caption: _captionController.text.trim(),
          );
        } else if (isLocalFile && widget.shareType == 'image') {
          await chatProvider.sendImage(
            connectionId: conn.connectionId,
            receiverId: otherUserId,
            customFilePath: widget.url,
            caption: _captionController.text.trim(),
          );
        } else {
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
        }
      }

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
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;

    // ── Theme-Aware Color Palette ──────────────────────────────────────────
    final Color sheetBg = isLight ? const Color(0xFFFFFFFF) : const Color(0xFF121212);
    final Color cardBg = isLight ? const Color(0xFFF2F2F7) : const Color(0xFF1E1E1E);
    final Color textPrimary = isLight ? const Color(0xFF111827) : Colors.white;
    final Color textSecondary = isLight ? const Color(0xFF6B7280) : const Color(0xFF9CA3AF);
    final Color dividerColor = isLight ? const Color(0xFFE5E5EA) : const Color(0xFF2C2C2E);
    final Color searchBg = isLight ? const Color(0xFFF0F0F0) : const Color(0xFF2C2C2E);
    final Color searchHint = isLight ? const Color(0xFF8A8A8E) : Colors.white54;
    final Color searchTxt = isLight ? const Color(0xFF000000) : Colors.white;
    final Color linkBg = isLight ? const Color(0xFFF8F9FA) : const Color(0xFF1A1A1A);
    final Color captionBg = isLight ? const Color(0xFFF0F0F0) : const Color(0xFF1E1E1E);
    final Color dragHandleColor = isLight ? const Color(0xFFD1D5DB) : const Color(0xFF4B5563);
    final Color sheetBorder = isLight ? const Color(0xFFE5E5EA) : Colors.white.withValues(alpha: 0.12);

    final chatProvider = context.watch<DirectChatProvider>();
    final authUser = context.watch<AuthProvider>().userModel;
    final currentUserId = authUser.uid;

    // Deduplicate and filter connected friends
    final seenUserIds = <String>{};
    final uniqueConnections = <DirectConnectionModel>[];
    for (final c in chatProvider.connections) {
      if (!c.isConnected) continue;
      final otherId = c.getOtherUserId(currentUserId);
      if (otherId.isNotEmpty && !seenUserIds.contains(otherId)) {
        seenUserIds.add(otherId);
        uniqueConnections.add(c);
      }
    }
    final filteredConnections = uniqueConnections.where((c) {
      if (_searchQuery.isEmpty) return true;
      final name = c.getOtherUserName(currentUserId).toLowerCase();
      final id = c.getOtherUserId(currentUserId).toLowerCase();
      return name.contains(_searchQuery) || id.contains(_searchQuery);
    }).toList();

    final mediaQuery = MediaQuery.of(context);
    final viewInsetsBottom = mediaQuery.viewInsets.bottom;
    final maxHeight = mediaQuery.size.height * 0.85;

    final sheetContent = Container(
      constraints: BoxConstraints(
        maxHeight: isDesktop ? 680 : maxHeight,
      ),
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: isDesktop
            ? BorderRadius.circular(20)
            : const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: sheetBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isLight ? 0.12 : 0.6),
            blurRadius: 30,
            spreadRadius: 5,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: isDesktop
            ? BorderRadius.circular(20)
            : const BorderRadius.vertical(top: Radius.circular(24)),
        child: SafeArea(
          top: false,
          bottom: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Drag Handle on Top Center (40x4, grey)
              if (!isDesktop)
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 10, bottom: 4),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: dragHandleColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),

              // 2. Header Row: [Send Icon] "Share to Direct Chat" + Close (X) button
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0EA5E9).withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.send_rounded,
                        color: Color(0xFF0EA5E9),
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        "Share to Direct Chat",
                        style: TextStyle(
                          color: textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.1,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        color: textSecondary,
                        size: 20,
                      ),
                      splashRadius: 20,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),

              // 3. Video Preview Card
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _buildMediaPreviewBanner(
                  isLight,
                  textPrimary,
                  textSecondary,
                  cardBg,
                  dividerColor,
                ),
              ),

              const SizedBox(height: 12),

              // 4. Search Field: Height 48, Radius 12
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: searchBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isLight ? const Color(0xFFE5E5EA) : Colors.transparent,
                    ),
                  ),
                  child: TextField(
                    controller: _searchController,
                    style: TextStyle(
                      color: searchTxt,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                    cursorColor: const Color(0xFF0EA5E9),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      fillColor: Colors.transparent,
                      hoverColor: Colors.transparent,
                      hintText: "Search friends...",
                      hintStyle: TextStyle(
                        color: searchHint,
                        fontSize: 14,
                        fontWeight: FontWeight.normal,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: searchHint,
                        size: 20,
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: Icon(
                                Icons.clear_rounded,
                                color: searchHint,
                                size: 18,
                              ),
                              onPressed: () => _searchController.clear(),
                            )
                          : null,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 10),

              // 5. Friends List (Expanded so it scrolls and never pushes bottom controls out)
              Expanded(
                child: filteredConnections.isEmpty
                    ? _buildEmptyConnections(uniqueConnections.isEmpty, textSecondary)
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        physics: const BouncingScrollPhysics(),
                        itemCount: filteredConnections.length,
                        separatorBuilder: (context, index) => Divider(
                          color: dividerColor,
                          height: 1,
                        ),
                        itemBuilder: (context, index) {
                          final conn = filteredConnections[index];
                          return _buildFriendTile(
                            conn,
                            currentUserId,
                            chatProvider,
                            isLight,
                            textPrimary,
                            textSecondary,
                            sheetBg,
                          );
                        },
                      ),
              ),

              const SizedBox(height: 8),

              // 6. Message / Caption Input: Height 48, Radius 12, ABOVE link box
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: captionBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isLight ? const Color(0xFFE5E5EA) : const Color(0xFF2C2C2E),
                    ),
                  ),
                  child: TextField(
                    controller: _captionController,
                    style: TextStyle(
                      color: searchTxt,
                      fontSize: 13.5,
                      fontWeight: FontWeight.normal,
                    ),
                    cursorColor: const Color(0xFF0EA5E9),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      fillColor: Colors.transparent,
                      hoverColor: Colors.transparent,
                      hintText: "Write a message (optional)...",
                      hintStyle: TextStyle(
                        color: searchHint,
                        fontSize: 13.5,
                      ),
                      prefixIcon: Icon(
                        Icons.edit_note_rounded,
                        color: searchHint,
                        size: 20,
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 8),

              // 7. Link Box: [Link icon + URL text + Copy icon] in one row, Radius 12
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: linkBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isLight ? const Color(0xFFE5E5EA) : const Color(0xFF2C2C2E),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.link_rounded,
                        color: Color(0xFF0EA5E9),
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _isGeneratingShortLink
                              ? "Generating Short App Link..."
                              : (_shortShareUrl ?? DeepLinkService.createVideoShareUrl(url: widget.url, title: widget.title)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: _isGeneratingShortLink
                                ? searchHint
                                : const Color(0xFF0EA5E9),
                            fontWeight: FontWeight.w500,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_isGeneratingShortLink)
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.5,
                            color: Color(0xFF0EA5E9),
                          ),
                        )
                      else
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: _copyLink,
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Icon(
                                Icons.copy_rounded,
                                color: searchHint,
                                size: 16,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 10),

              // 8. Bottom Action Row: 3 equal buttons in Row with 8px gap
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Row(
                  children: [
                    // 1. WhatsApp - Green
                    Expanded(
                      child: _buildActionButton(
                        icon: Icons.chat_bubble_rounded,
                        label: "WhatsApp",
                        onTap: _shareToWhatsApp,
                        backgroundColor: isLight
                            ? const Color(0xFFE8F8EE)
                            : const Color(0xFF25D366).withValues(alpha: 0.16),
                        textColor: const Color(0xFF25D366),
                        borderColor: isLight
                            ? const Color(0xFFBCE8CB)
                            : const Color(0xFF25D366).withValues(alpha: 0.4),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // 2. Copy - Grey
                    Expanded(
                      child: _buildActionButton(
                        icon: Icons.copy_rounded,
                        label: "Copy",
                        onTap: _copyLink,
                        backgroundColor: isLight
                            ? const Color(0xFFF2F2F7)
                            : const Color(0xFF2C2C2E),
                        textColor: isLight
                            ? const Color(0xFF1F2937)
                            : Colors.white,
                        borderColor: isLight
                            ? const Color(0xFFE5E5EA)
                            : const Color(0xFF3A3A3C),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // 3. Share via... - Purple
                    Expanded(
                      child: _buildActionButton(
                        icon: Icons.ios_share_rounded,
                        label: "Share via...",
                        onTap: _shareViaOtherApps,
                        backgroundColor: isLight
                            ? const Color(0xFFF3E8FF)
                            : const Color(0xFF7C3AED).withValues(alpha: 0.14),
                        textColor: isLight
                            ? const Color(0xFF7C3AED)
                            : const Color(0xFFA78BFA),
                        borderColor: isLight
                            ? const Color(0xFFE9D5FF)
                            : const Color(0xFF7C3AED).withValues(alpha: 0.35),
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

    return Padding(
      padding: EdgeInsets.only(
        bottom: viewInsetsBottom,
      ),
      child: sheetContent,
    );
  }

  /// Mini Top Media Preview Banner
  Widget _buildMediaPreviewBanner(
    bool isLight,
    Color textPrimary,
    Color textSecondary,
    Color cardBg,
    Color dividerColor,
  ) {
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
      badgeColor = const Color(0xFF0EA5E9);
      badgeLabel = "VIDEO";
      badgeIcon = Icons.play_circle_fill_rounded;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dividerColor, width: 1),
      ),
      child: Row(
        children: [
          // Thumbnail 64x64 rounded 12
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 64,
              height: 64,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    color: isLight ? const Color(0xFFE5E5EA) : Colors.black38,
                  ),
                  if (widget.thumbnailUrl != null && widget.thumbnailUrl!.isNotEmpty)
                    FastNetworkImage(
                      imageUrl: widget.thumbnailUrl!,
                      fit: BoxFit.cover,
                      memCacheWidth: 140,
                    )
                  else
                    Center(
                      child: Icon(badgeIcon, color: badgeColor, size: 28),
                    ),
                  if (isVideo)
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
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
          // Metadata
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: isLight ? 0.12 : 0.2),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: badgeColor.withValues(alpha: 0.35), width: 0.8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(badgeIcon, color: badgeColor, size: 10),
                          const SizedBox(width: 3.5),
                          Text(
                            badgeLabel,
                            style: TextStyle(
                              color: badgeColor,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.duration != null && widget.duration!.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text(
                        widget.duration!,
                        style: TextStyle(
                          color: textSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  StringUtils.cleanMediaTitle(widget.title),
                  style: TextStyle(
                    color: textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    height: 1.25,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (widget.subtitle != null && widget.subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    widget.subtitle!,
                    style: TextStyle(
                      color: textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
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

  /// Individual Friend Row with Send Action: Avatar 48, Name 16 bold, Status 13, Send 88x36 pill
  Widget _buildFriendTile(
    DirectConnectionModel conn,
    String currentUserId,
    DirectChatProvider chatProvider,
    bool isLight,
    Color textPrimary,
    Color textSecondary,
    Color sheetBg,
  ) {
    final otherUserId = conn.getOtherUserId(currentUserId);
    final otherUserName = conn.getOtherUserName(currentUserId);
    final otherUserPhoto = conn.getOtherUserPhoto(currentUserId);
    final isOnline = conn.isOtherUserOnline(currentUserId);
    final isSending = _sendingState[otherUserId] ?? false;
    final isSent = _sentSet.contains(otherUserId);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          // Avatar 48 + Online Green Indicator
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isLight ? const Color(0xFFE5E5EA) : Colors.white24,
                    width: 1.2,
                  ),
                ),
                child: ClipOval(
                  child: otherUserPhoto.isNotEmpty
                      ? FastNetworkImage(
                          imageUrl: otherUserPhoto,
                          fit: BoxFit.cover,
                          memCacheWidth: 100,
                        )
                      : Container(
                          color: const Color(0xFF0EA5E9).withValues(alpha: 0.15),
                          child: Center(
                            child: Text(
                              (otherUserName.isNotEmpty ? otherUserName[0] : 'U').toUpperCase(),
                              style: const TextStyle(
                                color: Color(0xFF0EA5E9),
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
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
                    width: 13,
                    height: 13,
                    decoration: BoxDecoration(
                      color: const Color(0xFF22C55E),
                      shape: BoxShape.circle,
                      border: Border.all(color: sheetBg, width: 2),
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(width: 12),

          // Friend Name (16 bold) + Status (13 grey)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  otherUserName,
                  style: TextStyle(
                    color: textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  isOnline ? "Active now" : "Offline",
                  style: TextStyle(
                    color: isOnline ? const Color(0xFF22C55E) : textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 8),

          // Send button 88x36 pill
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
            child: isSent
                ? Container(
                    key: const ValueKey('sent'),
                    width: 88,
                    height: 36,
                    decoration: BoxDecoration(
                      color: const Color(0xFF22C55E).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFF22C55E), width: 1),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.check_rounded, color: Color(0xFF22C55E), size: 15),
                        SizedBox(width: 4),
                        Text(
                          "Sent",
                          style: TextStyle(
                            color: Color(0xFF22C55E),
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  )
                : isSending
                    ? Container(
                        key: const ValueKey('sending'),
                        width: 88,
                        height: 36,
                        decoration: BoxDecoration(
                          color: isLight ? const Color(0xFFE5E5EA) : Colors.white12,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Center(
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: isLight ? const Color(0xFF0EA5E9) : Colors.white70,
                            ),
                          ),
                        ),
                      )
                    : SizedBox(
                        key: const ValueKey('send'),
                        width: 88,
                        height: 36,
                        child: ElevatedButton(
                          onPressed: () => _sendToFriend(conn),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0EA5E9),
                            foregroundColor: Colors.white,
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                            elevation: 0,
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                "Send",
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(width: 4),
                              Icon(Icons.send_rounded, size: 13, color: Colors.white),
                            ],
                          ),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  /// Empty Connections State
  Widget _buildEmptyConnections(bool noFriendsAtAll, Color textSecondary) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              noFriendsAtAll ? Icons.people_outline_rounded : Icons.search_off_rounded,
              color: textSecondary.withValues(alpha: 0.5),
              size: 40,
            ),
            const SizedBox(height: 10),
            Text(
              noFriendsAtAll
                  ? "No connected friends found."
                  : "No contacts match \"$_searchQuery\"",
              style: TextStyle(color: textSecondary, fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  /// Quick Action Button (Copy link, Native Share, WhatsApp): height 48, radius 14
  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    required Color backgroundColor,
    required Color textColor,
    required Color borderColor,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 48,
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: textColor, size: 18),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

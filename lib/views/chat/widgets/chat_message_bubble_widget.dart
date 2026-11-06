import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import '../../../models/direct_chat_message_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/watch_party_provider.dart';
import '../../../utils/constants.dart';
import '../../../services/chat_theme_service.dart';
import '../../../services/chat_local_storage_service.dart';
import '../../watch_party/watch_party_room_screen.dart';
import 'chat_inline_video_player.dart';
import 'chat_media_viewer_dialog.dart';
import 'chat_reaction_bar_widget.dart';
import 'chat_voice_player_widget.dart';
import '../../../models/call_session_model.dart';
import '../../../models/link_model.dart';
import '../../../models/album_model.dart';
import '../../../models/channel_model.dart';
import '../../../widgets/fast_network_image.dart';
import '../../../services/plugin_playback_helper.dart';
import '../../../services/plugin_service.dart';
import '../../player/image_viewer_screen.dart';
import '../../albums/album_detail_screen.dart';
import '../../live_tv/live_tv_player_screen.dart';
import '../../../providers/album_provider.dart';
import '../../../providers/direct_call_provider.dart';
import '../sub_screens/direct_call_screen.dart';
import 'chat_message_info_sheet.dart';
import 'direct_media_share_sheet.dart';
import '../../../providers/direct_chat_provider.dart';

class ChatMessageBubbleWidget extends StatefulWidget {
  final DirectChatMessageModel message;
  final List<DirectChatMessageModel>? albumMessages;
  final bool isMe;
  final String myUid;
  final bool isGroupChat;
  final ChatThemeModel? currentTheme;
  final bool animateEntrance;
  final bool isHighlighted;
  final Function(String emoji) onReact;
  final VoidCallback onReply;
  final VoidCallback onDelete;
  final Function(String messageId)? onQuotedReplyTap;

  final String fallbackSenderPhoto;

  const ChatMessageBubbleWidget({
    super.key,
    required this.message,
    this.albumMessages,
    required this.isMe,
    required this.myUid,
    this.isGroupChat = false,
    this.currentTheme,
    this.fallbackSenderPhoto = '',
    this.animateEntrance = false,
    this.isHighlighted = false,
    required this.onReact,
    required this.onReply,
    required this.onDelete,
    this.onQuotedReplyTap,
  });

  @override
  State<ChatMessageBubbleWidget> createState() =>
      _ChatMessageBubbleWidgetState();
}

class _ChatMessageBubbleWidgetState extends State<ChatMessageBubbleWidget>
    with SingleTickerProviderStateMixin {
  static final Map<int, String> _timeFormatCache = {};
  static final DateFormat _timeFormatter = DateFormat('h:mm a');

  static String formatTime(DateTime dt) {
    final key = dt.millisecondsSinceEpoch ~/ 60000;
    return _timeFormatCache.putIfAbsent(key, () => _timeFormatter.format(dt));
  }

  ChatThemeModel get _effectiveTheme =>
      widget.currentTheme ??
      ChatThemeService.instance.getEffectiveTheme(widget.message.chatId);
  AnimationController? _animController;
  Animation<double>? _fadeAnim;
  Animation<double>? _scaleAnim;
  Animation<Offset>? _slideAnim;
  Animation<double>? _sizeAnim;

  bool _isLoadingViewOnce = false;
  bool _locallyConsumed = false;

  @override
  void initState() {
    super.initState();
    if (widget.message.extraData?['isConsumed'] == true) {
      _locallyConsumed = true;
    }
    if (widget.animateEntrance) {
      _animController = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 360),
      );

      _sizeAnim = CurvedAnimation(
        parent: _animController!,
        curve: Curves.easeOutCubic,
      );

      _fadeAnim = CurvedAnimation(
        parent: _animController!,
        curve: const Interval(0.0, 0.75, curve: Curves.easeOut),
      );

      _scaleAnim = Tween<double>(begin: 0.82, end: 1.0).animate(
        CurvedAnimation(
          parent: _animController!,
          curve: Curves.easeOutBack,
        ),
      );

      _slideAnim = Tween<Offset>(
        begin: Offset(widget.isMe ? 0.05 : -0.05, 0.14),
        end: Offset.zero,
      ).animate(
        CurvedAnimation(
          parent: _animController!,
          curve: Curves.easeOutCubic,
        ),
      );

      _animController!.forward();
    }
  }

  @override
  void didUpdateWidget(covariant ChatMessageBubbleWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.message.extraData?['isConsumed'] == true && !_locallyConsumed) {
      _locallyConsumed = true;
    }
  }

  @override
  void dispose() {
    _animController?.dispose();
    super.dispose();
  }

  bool get _isAlbum =>
      !widget.message.isDeleted &&
      widget.albumMessages != null &&
      widget.albumMessages!.where((m) => !m.isDeleted).length > 1;

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final isMe = widget.isMe;
    final isSticker = message.isSticker;
    final isMediaMessage = (message.type == DirectMessageType.image && !isSticker) ||
        message.type == DirectMessageType.video ||
        message.type == DirectMessageType.linkShare ||
        _isAlbum;
    final timeStr = formatTime(message.timestamp);

    final currentTheme = _effectiveTheme;

    // 0. Telegram Centered System Event Pill for Connection Requests / Acceptances / System Notices
    if (message.type == DirectMessageType.connectionAccepted ||
        message.type == DirectMessageType.connectionRequest ||
        message.type == DirectMessageType.systemNotice) {
      final isAccepted = message.type == DirectMessageType.connectionAccepted;
      final isSystemNotice = message.type == DirectMessageType.systemNotice;
      final displayText = message.text.isNotEmpty
          ? message.text
          : (isAccepted
              ? (isMe
                  ? "You accepted the chat request! Start chatting."
                  : "${message.senderName} accepted your chat request! Start chatting.")
              : (isMe
                  ? "Chat request sent"
                  : "${message.senderName} sent you a chat request"));

      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: currentTheme.isLight
                ? Colors.white.withValues(alpha: 0.95)
                : const Color(0xFF1E293B).withValues(alpha: 0.8),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: currentTheme.podBorder),
            boxShadow: [
              BoxShadow(
                color: currentTheme.isLight
                    ? const Color(0x100A1128)
                    : Colors.black.withValues(alpha: 0.25),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isSystemNotice
                    ? Icons.timer_outlined
                    : (isAccepted
                        ? Icons.celebration_rounded
                        : Icons.person_add_rounded),
                color: isSystemNotice
                    ? const Color(0xFFF59E0B)
                    : (isAccepted
                        ? const Color(0xFF10B981)
                        : const Color(0xFF38BDF8)),
                size: 16,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  displayText,
                  style: TextStyle(
                    color: currentTheme.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final screenWidth = MediaQuery.sizeOf(context).width;
    final maxBubbleWidth = screenWidth < 500
        ? screenWidth * (_isAlbum ? 0.82 : 0.78)
        : (_isAlbum ? 440.0 : 380.0);

    final bubbleContainer = Container(
                  constraints: BoxConstraints(
                    maxWidth: maxBubbleWidth,
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      widget.isHighlighted
                          ? AnimatedContainer(
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeInOut,
                              decoration: BoxDecoration(
                                color: isSticker
                                    ? Colors.transparent
                                    : (isMe
                                        ? currentTheme.bubbleColorMe.withValues(alpha: 0.95)
                                        : currentTheme.bubbleColorOther.withValues(alpha: 0.95)),
                                borderRadius: isSticker
                                    ? BorderRadius.circular(12)
                                    : BorderRadius.only(
                                        topLeft: const Radius.circular(18),
                                        topRight: const Radius.circular(18),
                                        bottomLeft: Radius.circular(isMe ? 18 : 4),
                                        bottomRight: Radius.circular(isMe ? 4 : 18),
                                      ),
                                border: isSticker
                                    ? Border.all(color: AppColors.primaryLight, width: 2.0)
                                    : Border.all(color: AppColors.primaryLight, width: 2.4),
                                boxShadow: isSticker
                                    ? null
                                    : [
                                        BoxShadow(
                                          color: AppColors.primaryLight.withValues(alpha: 0.65),
                                          blurRadius: 18,
                                          spreadRadius: 2.5,
                                        ),
                                      ],
                              ),
                              clipBehavior: (isMediaMessage && !isSticker) ? Clip.antiAlias : Clip.none,
                              padding: isSticker
                                  ? EdgeInsets.zero
                                  : (isMediaMessage
                                      ? EdgeInsets.zero
                                      : const EdgeInsets.symmetric(
                                          horizontal: 13, vertical: 8)),
                              child: _buildBubbleBody(isMe, timeStr, isSticker, isMediaMessage, currentTheme),
                            )
                          : Container(
                              decoration: BoxDecoration(
                                color: isSticker
                                    ? Colors.transparent
                                    : (isMe
                                        ? currentTheme.bubbleColorMe
                                        : currentTheme.bubbleColorOther),
                                borderRadius: isSticker
                                    ? BorderRadius.circular(12)
                                    : BorderRadius.only(
                                        topLeft: const Radius.circular(18),
                                        topRight: const Radius.circular(18),
                                        bottomLeft: Radius.circular(isMe ? 18 : 4),
                                        bottomRight: Radius.circular(isMe ? 4 : 18),
                                      ),
                                border: isSticker
                                    ? null
                                    : Border.all(
                                        color: isMe
                                            ? (currentTheme.isLight
                                                ? const Color(0xFFCBE3F8)
                                                : currentTheme.accentColor.withValues(alpha: 0.28))
                                            : (currentTheme.isLight
                                                ? const Color(0xFFE8DED2)
                                                : const Color(0xFF334155)),
                                        width: 0.9,
                                      ),
                                boxShadow: isSticker
                                    ? null
                                    : [
                                        BoxShadow(
                                          color: currentTheme.isLight
                                              ? const Color(0x100A1128)
                                              : Colors.black.withValues(alpha: 0.25),
                                          blurRadius: 6,
                                          offset: const Offset(0, 1.5),
                                        ),
                                      ],
                              ),
                              clipBehavior: (isMediaMessage && !isSticker) ? Clip.antiAlias : Clip.none,
                              padding: isSticker
                                  ? EdgeInsets.zero
                                  : (isMediaMessage
                                      ? EdgeInsets.zero
                                      : const EdgeInsets.symmetric(
                                          horizontal: 13, vertical: 8)),
                              child: _buildBubbleBody(isMe, timeStr, isSticker, isMediaMessage, currentTheme),
                            ),

                      // 9. Floating Emoji Reaction Badges at Bottom Corner
                      if (message.reactions.isNotEmpty)
                        Positioned(
                          bottom: -10,
                          right: isMe ? null : 6,
                          left: isMe ? 6 : null,
                          child: _buildReactionPill(),
                        ),
                    ],
                  ),
                );

    final bubble = SwipeToReplyWrapper(
      key: Key("swipe_${message.id}"),
      enabled: !message.isDeleted,
      onReply: widget.onReply,
      onInfo: () {
        ChatMessageInfoSheet.show(
          context: context,
          message: message,
          isMe: isMe,
        );
      },
      child: GestureDetector(
        onLongPress: () {
          // 🔒 View Once bubbles: disable long-press reaction bar entirely
          if (message.isViewOnce) return;
          ChatReactionBarWidget.show(
            context: context,
            message: message,
            isMe: isMe,
            onReact: widget.onReact,
            onReply: widget.onReply,
            onDelete: widget.onDelete,
            onInfo: () {
              ChatMessageInfoSheet.show(
                context: context,
                message: message,
                isMe: isMe,
              );
            },
          );
        },
        child: Padding(
          padding: EdgeInsets.only(
            left: isMe ? 48.0 : (widget.isGroupChat ? 4.0 : 0.0),
            right: isMe ? 0.0 : 48.0,
            bottom: 6.0,
          ),
          child: (widget.isGroupChat && !isMe)
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.start,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _buildSenderMiniAvatar(),
                    const SizedBox(width: 6),
                    Flexible(child: bubbleContainer),
                  ],
                )
              : Align(
                  alignment:
                      isMe ? Alignment.centerRight : Alignment.centerLeft,
                  child: bubbleContainer,
                ),
        ),
      ),
    );

    Widget result = bubble;
    if (widget.animateEntrance && _fadeAnim != null && _slideAnim != null && _scaleAnim != null && _sizeAnim != null) {
      result = SizeTransition(
        sizeFactor: _sizeAnim!,
        child: FadeTransition(
          opacity: _fadeAnim!,
          child: SlideTransition(
            position: _slideAnim!,
            child: ScaleTransition(
              scale: _scaleAnim!,
              child: bubble,
            ),
          ),
        ),
      );
    }
    return RepaintBoundary(child: result);
  }

  Widget _buildSenderMiniAvatar() {
    final photo = widget.message.senderPhoto.isNotEmpty
        ? widget.message.senderPhoto
        : widget.fallbackSenderPhoto;
    final name = widget.message.senderName;
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'U';

    if (photo.isNotEmpty) {
      return CircleAvatar(
        radius: 14,
        backgroundColor: const Color(0xFF334155),
        backgroundImage: CachedNetworkImageProvider(
          photo,
          maxHeight: 64,
          maxWidth: 64,
        ),
        onBackgroundImageError: (_, _) {},
      );
    }

    return CircleAvatar(
      radius: 14,
      backgroundColor: const Color(0xFF0284C7),
      child: Text(
        initial,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildBubbleBody(
    bool isMe,
    String timeStr,
    bool isSticker,
    bool isMediaMessage,
    ChatThemeModel currentTheme,
  ) {
    final message = widget.message;
    return Column(
      crossAxisAlignment: isSticker
          ? (isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start)
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. Quoted Reply Preview
        if (message.isReplying && !message.isDeleted)
          Padding(
            padding: isMediaMessage
                ? const EdgeInsets.fromLTRB(8, 8, 8, 6)
                : const EdgeInsets.only(bottom: 6),
            child: _buildQuotedReplyBox(),
          ),

        // 🚫 WhatsApp Style Deleted Message Bubble
        if (message.isDeleted)
          _buildDeletedMessageContent(isMe, timeStr)
        // 🔒 WhatsApp Style View Once Bubble (Images & Videos)
        else if (message.isViewOnce)
          _buildViewOnceBubble()
        // 🎨 WhatsApp Style GBoard Sticker & Animated WebP/GIF Content
        else if (isSticker)
          _buildStickerContent(context)
        // 2. Telegram Album Collage Layout (Image 4 reference)
        else if (_isAlbum)
          _buildAlbumCollageContent(context, widget.albumMessages!)
        // 3. Single Image with Caption (Image 3 reference)
        else if (message.type == DirectMessageType.image)
          _buildSingleImageContent(context)
        // 4. Video Content
        else if (message.type == DirectMessageType.video)
          _buildVideoContent(context)
        // 5. Audio Content
        else if (message.type == DirectMessageType.audio)
          _buildAudioContent()
        // 6. Watch Party Invite
        else if (message.type == DirectMessageType.watchPartyInvite)
          _buildWatchPartyInviteContent(context)
        // 7. Link Share
        else if (message.type == DirectMessageType.linkShare)
          _buildLinkShareContent(context, timeStr)
        // 8. Call Log
        else if (message.type == DirectMessageType.callLog)
          _buildCallLogContent(context)
        // 9. Plain Text Message with structured inline/multiline layout (and universal fallback)
        else
          Container(
            constraints: const BoxConstraints(minWidth: 60),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final text = message.text.trim().isNotEmpty
                    ? message.text
                    : (message.mediaUrl?.isNotEmpty == true
                        ? "📎 Media"
                        : (message.type == DirectMessageType.callLog
                            ? "📞 Call"
                            : "Message"));
                final textStyle = TextStyle(
                  color: isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther,
                  fontSize: 14.5,
                  height: 1.34,
                  letterSpacing: 0.1,
                );
                final textSpan = TextSpan(text: text, style: textStyle);
                final textPainter = TextPainter(
                  text: textSpan,
                  textDirection: Directionality.of(context),
                  maxLines: null,
                )..layout(maxWidth: constraints.maxWidth);

                // Approximate timestamp width (~65px)
                const timestampWidth = 65.0;
                final lineMetrics = textPainter.computeLineMetrics();
                final isSingleLine = lineMetrics.length <= 1;
                final fitsSideBySide = isSingleLine &&
                    (textPainter.width + timestampWidth + 10 <= constraints.maxWidth);

                if (fitsSideBySide) {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Flexible(
                        child: Text.rich(textSpan),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 1.0),
                        child: _buildTimestampAndStatus(isMe, timeStr),
                      ),
                    ],
                  );
                } else {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text.rich(textSpan),
                      const SizedBox(height: 3),
                      Align(
                        alignment: Alignment.bottomRight,
                        child: _buildTimestampAndStatus(isMe, timeStr),
                      ),
                    ],
                  );
                }
              },
            ),
          ),

        // Non-text, non-image bottom timestamp fallback (Excluded for stickers)
        if (message.type != DirectMessageType.text &&
            message.type != DirectMessageType.callLog &&
            !isSticker &&
            !isMediaMessage) ...[
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.bottomRight,
            child: _buildTimestampAndStatus(isMe, timeStr),
          ),
        ],
      ],
    );
  }

  Widget _buildTimestampAndStatus(bool isMe, String timeStr, {bool forceWhite = false}) {
    final currentTheme = _effectiveTheme;
    final textColor = forceWhite
        ? Colors.white.withValues(alpha: 0.92)
        : (isMe
            ? currentTheme.bubbleTextMe.withValues(alpha: 0.85)
            : currentTheme.bubbleTextOther.withValues(alpha: 0.72));

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (widget.message.expiresAt != null) ...[
          Icon(
            Icons.timer_outlined,
            size: 11.0,
            color: textColor,
          ),
          const SizedBox(width: 3.0),
        ],
        Text(
          timeStr,
          style: TextStyle(
            color: textColor,
            fontSize: 10.5,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.15,
          ),
        ),
        if (isMe) ...[
          const SizedBox(width: 4.0),
          _buildStatusTick(widget.message.status, forceWhite: forceWhite),
        ],
      ],
    );
  }

  Widget _buildStatusTick(MessageDeliveryStatus status, {bool forceWhite = false}) {
    final currentTheme = _effectiveTheme;
    final tickColor = forceWhite
        ? Colors.white.withValues(alpha: 0.90)
        : currentTheme.bubbleTextMe.withValues(alpha: 0.75);

    Widget icon;
    switch (status) {
      case MessageDeliveryStatus.sending:
        icon = Icon(
          Icons.access_time_rounded,
          key: const ValueKey('tick_sending'),
          color: forceWhite
              ? Colors.white.withValues(alpha: 0.70)
              : currentTheme.bubbleTextMe.withValues(alpha: 0.60),
          size: 11.0,
        );
        break;
      case MessageDeliveryStatus.sent:
        icon = Icon(
          Icons.check_rounded,
          key: const ValueKey('tick_sent'),
          color: tickColor,
          size: 13.0,
        );
        break;
      case MessageDeliveryStatus.delivered:
        icon = Icon(
          Icons.done_all_rounded,
          key: const ValueKey('tick_delivered'),
          color: tickColor,
          size: 14.0,
        );
        break;
      case MessageDeliveryStatus.read:
        icon = const Icon(
          Icons.done_all_rounded,
          key: ValueKey('tick_read'),
          color: Color(0xFF38BDF8),
          size: 14.0,
        );
        break;
      case MessageDeliveryStatus.failed:
        icon = const Icon(
          Icons.error_outline_rounded,
          key: ValueKey('tick_failed'),
          color: Colors.redAccent,
          size: 13.0,
        );
        break;
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      transitionBuilder: (child, anim) => ScaleTransition(
        scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
        child: FadeTransition(opacity: anim, child: child),
      ),
      child: icon,
    );
  }

  Widget _buildQuotedReplyBox() {
    final message = widget.message;
    final isMe = widget.isMe;
    final currentTheme = _effectiveTheme;

    final senderName = message.replyToSenderName?.isNotEmpty == true
        ? message.replyToSenderName!
        : 'Friend';
    final replyText = message.replyToText?.isNotEmpty == true
        ? message.replyToText!
        : 'Message';

    final barColor = isMe
        ? currentTheme.bubbleTextMe
        : (currentTheme.isLight ? currentTheme.accentColor : const Color(0xFF38BDF8));

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          if (message.replyToMessageId != null &&
              message.replyToMessageId!.isNotEmpty) {
            widget.onQuotedReplyTap?.call(message.replyToMessageId!);
          }
        },
        borderRadius: BorderRadius.circular(8),
        splashColor: AppColors.primaryLight.withValues(alpha: 0.25),
        highlightColor: AppColors.primaryLight.withValues(alpha: 0.15),
        child: Container(
          constraints: const BoxConstraints(minWidth: 110),
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isMe
                ? (currentTheme.isLight
                    ? Colors.black.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.16))
                : (currentTheme.isLight
                    ? const Color(0xFFF1F5F9)
                    : Colors.black.withValues(alpha: 0.28)),
            borderRadius: BorderRadius.circular(8),
            border: Border(
              left: BorderSide(
                color: barColor,
                width: 3.5,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      senderName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: barColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.subdirectory_arrow_right_rounded,
                    size: 13,
                    color: barColor.withValues(alpha: 0.7),
                  ),
                ],
              ),
              const SizedBox(height: 2.5),
              Text(
                replyText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isMe
                      ? currentTheme.bubbleTextMe.withValues(alpha: 0.90)
                      : currentTheme.bubbleTextOther.withValues(alpha: 0.80),
                  fontSize: 12,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReactionPill() {
    final message = widget.message;
    final currentTheme = _effectiveTheme;
    final reactionList = message.reactions.values.toSet().toList();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: currentTheme.isLight ? Colors.white : const Color(0xFF262C38),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: currentTheme.podBorder),
        boxShadow: [
          BoxShadow(
            color: currentTheme.isLight
                ? const Color(0x140A1128)
                : Colors.black.withValues(alpha: 0.3),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            reactionList.join(''),
            style: const TextStyle(fontSize: 12),
          ),
          if (message.reactions.length > 1) ...[
            const SizedBox(width: 3),
            Text(
              "${message.reactions.length}",
              style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 10,
                  fontWeight: FontWeight.bold),
            ),
          ],
        ],
      ),
    );
  }

  // ==========================================
  // WHATSAPP STYLE STICKERS & GBOARD CONTENT
  // ==========================================
  Widget _buildStickerContent(BuildContext context) {
    final message = widget.message;
    final isMe = widget.isMe;
    final timeStr = formatTime(message.timestamp);

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onTap: () {
          ChatMediaViewerDialog.show(
            context,
            messages: [message],
            initialIndex: 0,
            title: message.senderName,
          );
        },
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              constraints: const BoxConstraints(
                maxWidth: 165,
                maxHeight: 165,
                minWidth: 100,
                minHeight: 100,
              ),
              alignment: Alignment.center,
              child: _buildImageWidget(message, fit: BoxFit.contain),
            ),
            // WhatsApp style floating dark pill badge for transparent stickers
            Positioned(
              bottom: 4,
              right: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2.5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.52),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: _buildTimestampAndStatus(isMe, timeStr, forceWhite: true),
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _isDefaultPhotoPlaceholder(String text) {
    final t = text.trim();
    return t.isEmpty ||
        t == '📷 Photo' ||
        t == 'Photo' ||
        (t.contains('Photo') && (t.contains('ðŸ') || t.contains('📷')));
  }

  // ==========================================
  // 🔒 WHATSAPP STYLE VIEW ONCE BUBBLE
  // ==========================================
  Widget _buildViewOnceBubble() {
    final message = widget.message;
    final isMe = widget.isMe;
    final currentTheme = _effectiveTheme;
    final timeStr = formatTime(message.timestamp);

    final extra = message.extraData;
    final isConsumed = (extra?['isConsumed'] == true) || _locallyConsumed;
    final isVideo = message.type == DirectMessageType.video;
    final mediaLabel = isVideo ? "Video" : "Photo";

    // Text & Subtitle determination
    final String titleText = mediaLabel;
    final String subtitleText;
    final Color titleColor;
    final Color subtitleColor;

    if (isConsumed) {
      subtitleText = "Opened";
      titleColor = (isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther)
          .withValues(alpha: 0.55);
      subtitleColor = (isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther)
          .withValues(alpha: 0.45);
    } else {
      subtitleText = isMe ? "Sent" : "Tap to view";
      titleColor = isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther;
      subtitleColor = (isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther)
          .withValues(alpha: 0.70);
    }

    return InkWell(
      onTap: () async {
        HapticFeedback.lightImpact();
        if (isConsumed) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("This $mediaLabel was already viewed"),
              backgroundColor: const Color(0xFF1E293B),
              duration: const Duration(seconds: 1),
            ),
          );
        } else if (isMe) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("🔒 View once ${mediaLabel.toLowerCase()}s can only be opened by the recipient."),
              backgroundColor: const Color(0xFF1E293B),
              duration: const Duration(seconds: 2),
            ),
          );
        } else {
          if (_isLoadingViewOnce) return;

          setState(() {
            _isLoadingViewOnce = true;
          });

          Uint8List? preloadedBytes;
          try {
            if (message.localFilePath != null && message.localFilePath!.isNotEmpty) {
              final f = File(message.localFilePath!);
              if (await f.exists()) {
                preloadedBytes = await f.readAsBytes();
              }
            }
            if ((preloadedBytes == null || preloadedBytes.isEmpty) &&
                message.mediaUrl != null &&
                message.mediaUrl!.isNotEmpty) {
              final resp = await http.get(Uri.parse(message.mediaUrl!)).timeout(const Duration(seconds: 25));
              if (resp.statusCode == 200) {
                preloadedBytes = resp.bodyBytes;
              }
            }
          } catch (e) {
            debugPrint("Failed to preload view once media: $e");
          }

          if (!mounted) return;

          if (preloadedBytes == null || preloadedBytes.isEmpty) {
            setState(() {
              _isLoadingViewOnce = false;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text("⚠️ Failed to load $mediaLabel. Please check internet connection."),
                backgroundColor: const Color(0xFFEF4444),
                duration: const Duration(seconds: 2),
              ),
            );
            return;
          }

          // 🔒 Preload complete! Mark locally and remotely consumed IMMEDIATELY before opening dialog
          setState(() {
            _isLoadingViewOnce = false;
            _locallyConsumed = true;
          });

          context.read<DirectChatProvider>().consumeEphemeralMessage(
            connectionId: widget.message.chatId,
            messageId: widget.message.id,
          );

          ChatMediaViewerDialog.show(
            context,
            messages: [message],
            preloadedBytes: preloadedBytes,
            initialIndex: 0,
            title: message.senderName,
            onDismissEphemeral: () {
              if (mounted) {
                setState(() {
                  _locallyConsumed = true;
                });
              }
            },
          );
        }
      },
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Left Icon (Fixed 32x32, never clipped or cut-off)
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isConsumed
                    ? Colors.grey.withValues(alpha: 0.16)
                    : (isMe
                        ? currentTheme.bubbleTextMe.withValues(alpha: 0.15)
                        : currentTheme.accentColor.withValues(alpha: 0.16)),
                border: Border.all(
                  color: isConsumed
                      ? Colors.grey.withValues(alpha: 0.5)
                      : (isMe
                          ? currentTheme.bubbleTextMe.withValues(alpha: 0.85)
                          : currentTheme.accentColor),
                  width: 1.5,
                ),
              ),
              child: _isLoadingViewOnce
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: currentTheme.accentColor,
                      ),
                    )
                  : isConsumed
                      ? const Icon(
                          Icons.check_circle_outline_rounded,
                          color: Colors.grey,
                          size: 18,
                        )
                      : Text(
                          "1",
                          style: TextStyle(
                            color: isMe
                                ? currentTheme.bubbleTextMe
                                : currentTheme.accentColor,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                          textAlign: TextAlign.center,
                        ),
            ),
            const SizedBox(width: 8),

            // Title + Subtitle Column
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  titleText,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.bold,
                    color: titleColor,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitleText,
                  style: TextStyle(
                    fontSize: 12,
                    color: subtitleColor,
                    height: 1.15,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 10),

            // Timestamp and delivery status
            _buildTimestampAndStatus(isMe, timeStr),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // SINGLE IMAGE WITH CAPTION (Image 3)
  // ==========================================
  Widget _buildSingleImageContent(BuildContext context) {
    if (widget.message.isViewOnce) {
      return _buildViewOnceBubble();
    }

    final message = widget.message;
    final isMe = widget.isMe;
    final currentTheme = _effectiveTheme;
    final timeStr = formatTime(message.timestamp);
    final hasCaption = message.text.isNotEmpty && !_isDefaultPhotoPlaceholder(message.text);

    final extra = message.extraData;

    // Dynamic natural aspect ratio (clamped to prevent awkward shapes)
    double? naturalRatio;
    if (extra != null) {
      final width = (extra['width'] is num) ? (extra['width'] as num).toDouble() : null;
      final height = (extra['height'] is num) ? (extra['height'] as num).toDouble() : null;
      if (width != null && height != null && width > 0 && height > 0) {
        naturalRatio = (width / height).clamp(0.68, 1.85);
      } else if (extra['aspectRatio'] is num) {
        naturalRatio = (extra['aspectRatio'] as num).toDouble().clamp(0.68, 1.85);
      }
    }

    final effectiveRatio = naturalRatio ?? 1.25;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () {
            ChatMediaViewerDialog.show(
              context,
              messages: [message],
              initialIndex: 0,
              title: message.senderName,
            );
          },
          child: Stack(
            children: [
              AspectRatio(
                aspectRatio: effectiveRatio,
                child: _buildImageWidget(message, fit: BoxFit.cover),
              ),
              // Floating time badge when no caption
              if (!hasCaption)
                Positioned(
                  bottom: 6,
                  right: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 7, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: _buildTimestampAndStatus(isMe, timeStr),
                  ),
                ),
            ],
          ),
        ),

        // Telegram Style Caption Area (Image 3: "Heyy  3:22 PM ✓")
        if (hasCaption)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 7, 10, 6),
            child: Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 8,
              runSpacing: 2,
              children: [
                Text(
                  message.text,
                  style: TextStyle(
                    color: isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther,
                    fontSize: 15,
                    height: 1.25,
                  ),
                ),
                _buildTimestampAndStatus(isMe, timeStr),
              ],
            ),
          ),
      ],
    );
  }

  // ==========================================
  // TELEGRAM ALBUM COLLAGE LAYOUT (Image 4)
  // ==========================================
  Widget _buildAlbumCollageContent(
      BuildContext context, List<DirectChatMessageModel> items) {
    final count = items.length;
    final isMe = widget.isMe;
    final currentTheme = _effectiveTheme;
    final timeStr = formatTime(items.last.timestamp);

    // Look for caption in any of the album items
    String? caption;
    for (final m in items) {
      if (m.text.isNotEmpty && !_isDefaultPhotoPlaceholder(m.text)) {
        caption = m.text;
        break;
      } else if (m.extraData?['caption'] != null &&
          (m.extraData!['caption'] as String).isNotEmpty &&
          !_isDefaultPhotoPlaceholder(m.extraData!['caption'] as String)) {
        caption = m.extraData!['caption'];
        break;
      }
    }
    final hasCaption = caption != null && caption.trim().isNotEmpty;

    Widget collageGrid;
    if (count == 2) {
      collageGrid = _buildTwoImagesCollage(context, items);
    } else if (count == 3) {
      collageGrid = _buildThreeImagesCollage(context, items);
    } else if (count == 4) {
      // EXACT Image 4 reference layout!
      collageGrid = _buildFourImagesCollage(context, items);
    } else {
      collageGrid = _buildMultiImagesCollage(context, items);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          children: [
            collageGrid,
            // Floating time badge over bottom-right image if no caption
            if (!hasCaption)
              Positioned(
                bottom: 6,
                right: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: _buildTimestampAndStatus(isMe, timeStr),
                ),
              ),
          ],
        ),

        // Caption below Album Collage (if any)
        if (hasCaption)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 7, 10, 6),
            child: Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 8,
              runSpacing: 2,
              children: [
                Text(
                  caption,
                  style: TextStyle(
                    color: isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther,
                    fontSize: 15,
                    height: 1.25,
                  ),
                ),
                _buildTimestampAndStatus(isMe, timeStr),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildTwoImagesCollage(
      BuildContext context, List<DirectChatMessageModel> items) {
    return SizedBox(
      height: 200,
      child: Row(
        children: [
          Expanded(
            child: _buildCollageTile(
              context: context,
              item: items[0],
              index: 0,
              allItems: items,
            ),
          ),
          const SizedBox(width: 2),
          Expanded(
            child: _buildCollageTile(
              context: context,
              item: items[1],
              index: 1,
              allItems: items,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThreeImagesCollage(
      BuildContext context, List<DirectChatMessageModel> items) {
    return SizedBox(
      height: 260,
      child: Row(
        children: [
          Expanded(
            flex: 6,
            child: _buildCollageTile(
              context: context,
              item: items[0],
              index: 0,
              allItems: items,
            ),
          ),
          const SizedBox(width: 2),
          Expanded(
            flex: 4,
            child: Column(
              children: [
                Expanded(
                  child: _buildCollageTile(
                    context: context,
                    item: items[1],
                    index: 1,
                    allItems: items,
                  ),
                ),
                const SizedBox(height: 2),
                Expanded(
                  child: _buildCollageTile(
                    context: context,
                    item: items[2],
                    index: 2,
                    allItems: items,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 4 Images Telegram Collage Layout (Matching user screenshot 4!)
  Widget _buildFourImagesCollage(
      BuildContext context, List<DirectChatMessageModel> items) {
    return SizedBox(
      height: 285,
      child: Row(
        children: [
          // Left Column (58% width): Image 0 full height
          Expanded(
            flex: 58,
            child: _buildCollageTile(
              context: context,
              item: items[0],
              index: 0,
              allItems: items,
            ),
          ),
          const SizedBox(width: 2),
          // Right Column (42% width): Images 1, 2, 3 stacked vertically
          Expanded(
            flex: 42,
            child: Column(
              children: [
                Expanded(
                  child: _buildCollageTile(
                    context: context,
                    item: items[1],
                    index: 1,
                    allItems: items,
                  ),
                ),
                const SizedBox(height: 2),
                Expanded(
                  child: _buildCollageTile(
                    context: context,
                    item: items[2],
                    index: 2,
                    allItems: items,
                  ),
                ),
                const SizedBox(height: 2),
                Expanded(
                  child: _buildCollageTile(
                    context: context,
                    item: items[3],
                    index: 3,
                    allItems: items,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMultiImagesCollage(
      BuildContext context, List<DirectChatMessageModel> items) {
    return SizedBox(
      height: 285,
      child: Row(
        children: [
          Expanded(
            flex: 58,
            child: _buildCollageTile(
              context: context,
              item: items[0],
              index: 0,
              allItems: items,
            ),
          ),
          const SizedBox(width: 2),
          Expanded(
            flex: 42,
            child: Column(
              children: [
                Expanded(
                  child: _buildCollageTile(
                    context: context,
                    item: items[1],
                    index: 1,
                    allItems: items,
                  ),
                ),
                const SizedBox(height: 2),
                Expanded(
                  child: _buildCollageTile(
                    context: context,
                    item: items[2],
                    index: 2,
                    allItems: items,
                  ),
                ),
                const SizedBox(height: 2),
                Expanded(
                  child: _buildCollageTile(
                    context: context,
                    item: items[3],
                    index: 3,
                    allItems: items,
                    overlayBadge: "+${items.length - 3}",
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCollageTile({
    required BuildContext context,
    required DirectChatMessageModel item,
    required int index,
    required List<DirectChatMessageModel> allItems,
    String? overlayBadge,
  }) {
    return GestureDetector(
      onTap: () {
        ChatMediaViewerDialog.show(
          context,
          messages: allItems,
          initialIndex: index,
          title: item.senderName,
        );
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          _buildImageWidget(item),
          if (overlayBadge != null)
            Container(
              color: Colors.black.withValues(alpha: 0.55),
              child: Center(
                child: Text(
                  overlayBadge,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildImageWidget(DirectChatMessageModel message, {double? height, BoxFit fit = BoxFit.cover}) {
    String? localPath = message.localFilePath;
    bool hasLocal = localPath != null && File(localPath).existsSync();
    final hasCloud = message.mediaUrl != null && message.mediaUrl!.isNotEmpty;

    // Fast check: Check if media was already cached in app storage
    if (!hasLocal && hasCloud) {
      final ext = message.type == DirectMessageType.video ? '.mp4' : '.jpg';
      String deterministicName;
      try {
        final uri = Uri.parse(message.mediaUrl!);
        final segment = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '';
        if (segment.isNotEmpty && segment.length >= 6) {
          deterministicName = segment.endsWith(ext) ? segment : '$segment$ext';
        } else {
          deterministicName = "${message.type.name}_${message.mediaUrl.hashCode.abs()}$ext";
        }
      } catch (_) {
        deterministicName = "${message.type.name}_${message.mediaUrl.hashCode.abs()}$ext";
      }

      final fastPath = ChatLocalStorageService.getFastCachedFilePath(deterministicName, message.type);
      if (fastPath != null) {
        localPath = fastPath;
        message.localFilePath = fastPath;
        hasLocal = true;
      }
    }

    final thumbBase64 = message.extraData?['thumb'] as String?;
    final hasThumb = thumbBase64 != null && thumbBase64.isNotEmpty;

    if (!hasLocal && !hasCloud) {
      if (hasThumb) {
        try {
          final thumbBytes = base64Decode(thumbBase64);
          return Image.memory(
            thumbBytes,
            fit: fit,
            width: double.infinity,
            height: height,
          );
        } catch (_) {}
      }
      return Container(
        height: height ?? 100,
        alignment: Alignment.center,
        color: Colors.black38,
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.broken_image_rounded,
                color: Colors.white54, size: 24),
            SizedBox(height: 4),
            Text("Media unavailable",
                style: TextStyle(color: Colors.white70, fontSize: 11)),
          ],
        ),
      );
    }

    final isStk = message.isSticker;
    final isAnimated = isStk ||
        message.localFilePath?.toLowerCase().endsWith('.gif') == true ||
        message.localFilePath?.toLowerCase().endsWith('.webp') == true ||
        message.mediaUrl?.toLowerCase().contains('.gif') == true ||
        message.mediaUrl?.toLowerCase().contains('.webp') == true;

    Widget baseImage;
    if (hasLocal) {
      baseImage = Image.file(
        File(message.localFilePath!),
        fit: isStk ? BoxFit.contain : fit,
        width: isStk ? null : double.infinity,
        height: height,
        cacheWidth: isAnimated ? null : 400,
        cacheHeight: (isAnimated || height == null) ? null : (height * 1.5).toInt(),
        errorBuilder: (context, error, stackTrace) => Container(
          color: isStk ? Colors.transparent : const Color(0xFF1E293B),
          alignment: Alignment.center,
          height: height ?? 120,
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.perm_media_rounded, color: Colors.white54, size: 28),
              SizedBox(height: 4),
              Text("Media Preview", style: TextStyle(color: Colors.white70, fontSize: 11)),
            ],
          ),
        ),
      );
    } else {
      baseImage = CachedNetworkImage(
        imageUrl: message.mediaUrl!,
        fit: isStk ? BoxFit.contain : fit,
        width: isStk ? null : double.infinity,
        height: height,
        memCacheWidth: isAnimated ? null : 400,
        memCacheHeight: (isAnimated || height == null) ? null : (height * 1.5).toInt(),
        maxWidthDiskCache: isAnimated ? null : 600,
        maxHeightDiskCache: isAnimated ? null : 600,
        httpHeaders: const {
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
          'Accept': 'image/avif,image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8',
        },
        placeholder: (context, url) {
          if (hasThumb) {
            try {
              final thumbBytes = base64Decode(thumbBase64);
              return Image.memory(
                thumbBytes,
                fit: isStk ? BoxFit.contain : fit,
                width: isStk ? null : double.infinity,
                height: height,
              );
            } catch (_) {}
          }
          return Container(
            color: isStk ? Colors.transparent : const Color(0xFF1E293B),
            child: const Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white54),
              ),
            ),
          );
        },
        errorWidget: (context, url, error) {
          if (hasThumb) {
            try {
              final thumbBytes = base64Decode(thumbBase64);
              return Image.memory(
                thumbBytes,
                fit: fit,
                width: double.infinity,
                height: height,
              );
            } catch (_) {}
          }
          return Container(
            color: const Color(0xFF1E293B),
            child: const Center(
              child: Icon(Icons.broken_image_rounded, color: Colors.white54),
            ),
          );
        },
      );
    }

    // ⚡ WhatsApp / Telegram Style In-Bubble Uploading Spinner
    if (message.status == MessageDeliveryStatus.sending) {
      return Stack(
        fit: height != null ? StackFit.loose : StackFit.passthrough,
        alignment: Alignment.center,
        children: [
          baseImage,
          Positioned.fill(
            child: Container(
              color: Colors.black.withValues(alpha: 0.35),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.black.withValues(alpha: 0.65),
                    border: Border.all(color: Colors.white24, width: 1.2),
                  ),
                  child: const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    // ⚡ WhatsApp / Telegram Style In-Bubble Failed / Retry Overlay
    if (message.status == MessageDeliveryStatus.failed) {
      return Stack(
        fit: height != null ? StackFit.loose : StackFit.passthrough,
        alignment: Alignment.center,
        children: [
          baseImage,
          Positioned.fill(
            child: Container(
              color: Colors.black.withValues(alpha: 0.45),
              child: Center(
                child: GestureDetector(
                  onTap: () {
                    context.read<DirectChatProvider>().retryMediaUpload(
                          connectionId: message.chatId,
                          messageId: message.id,
                        );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.35),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.refresh_rounded,
                            color: Colors.white, size: 16),
                        SizedBox(width: 4),
                        Text(
                          'Retry',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return baseImage;
  }

  // ==========================================
  // OTHER MESSAGE TYPES (Video, Audio, Link, etc.)
  // ==========================================
  Widget _buildVideoContent(BuildContext context) {
    if (widget.message.isViewOnce) {
      return _buildViewOnceBubble();
    }
    final message = widget.message;
    final isMe = widget.isMe;
    final currentTheme = _effectiveTheme;
    final timeStr = formatTime(message.timestamp);
    final hasCaption = message.text.isNotEmpty &&
        message.text != '🎥 Video' &&
        message.text != 'Video' &&
        !_isDefaultPhotoPlaceholder(message.text);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          children: [
            ChatInlineVideoPlayer(
              message: message,
              isMe: isMe,
            ),
            // Floating time badge over video if no caption
            if (!hasCaption)
              Positioned(
                bottom: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: _buildTimestampAndStatus(isMe, timeStr),
                ),
              ),
          ],
        ),

        // Caption below video (if any)
        if (hasCaption)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 7, 10, 6),
            child: Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 8,
              runSpacing: 2,
              children: [
                Text(
                  message.text,
                  style: TextStyle(
                    color: isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther,
                    fontSize: 15,
                    height: 1.25,
                  ),
                ),
                _buildTimestampAndStatus(isMe, timeStr),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildAudioContent() {
    final message = widget.message;
    final isMe = widget.isMe;
    final extra = message.extraData;
    final explicitCaption = extra?['caption']?.toString();
    final hasCaption = (explicitCaption != null && explicitCaption.trim().isNotEmpty) ||
        (message.text.isNotEmpty && !message.text.startsWith('🎙️ Voice Message'));
    final captionText = (explicitCaption != null && explicitCaption.trim().isNotEmpty)
        ? explicitCaption.trim()
        : message.text.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        ChatVoicePlayerWidget(
          message: widget.message,
          isMe: widget.isMe,
        ),
        if (hasCaption)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
            child: Text(
              captionText,
              style: TextStyle(
                color: isMe ? Colors.white : Colors.white.withValues(alpha: 0.95),
                fontSize: 14.5,
                fontWeight: FontWeight.w400,
                height: 1.3,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildWatchPartyInviteContent(BuildContext context) {
    final message = widget.message;
    final extra = message.extraData ?? {};
    final roomCode = extra['roomCode']?.toString() ?? '';
    final videoTitle = extra['videoTitle']?.toString() ?? 'Watch Party';

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: const Color(0xFFA855F7).withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Row(
            children: [
              Icon(Icons.live_tv_rounded,
                  color: Color(0xFFA855F7), size: 18),
              SizedBox(width: 6),
              Text(
                "Watch Party Invitation",
                style: TextStyle(
                  color: Color(0xFFA855F7),
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            videoTitle,
            style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 14),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            onPressed: () {
              final auth = context.read<AuthProvider>();
              final wp = context.read<WatchPartyProvider>();
              wp.joinRoom(
                roomCode: roomCode,
                guestUser: auth.userModel,
              );
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const WatchPartyRoomScreen(),
                ),
              );
            },
            icon: const Icon(Icons.play_arrow_rounded, size: 16),
            label: const Text("Join Party",
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFA855F7),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 6),
              minimumSize: const Size(0, 32),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLinkShareContent(BuildContext context, String timeStr) {
    final message = widget.message;
    final extra = message.extraData ?? {};
    final shareType = extra['shareType']?.toString().toLowerCase() ?? 'video';
    final title = extra['title']?.toString() ?? extra['linkTitle']?.toString() ?? message.text.replaceFirst(RegExp(r'^[🔗🎬📁📺🖼️]\s*'), '');
    final url = extra['url']?.toString() ?? extra['linkUrl']?.toString() ?? '';
    final thumbnailUrl = extra['thumbnailUrl']?.toString() ?? '';
    final caption = extra['caption']?.toString() ?? '';
    final duration = extra['duration']?.toString() ?? '';
    final quality = extra['quality']?.toString() ?? '';
    final albumId = extra['albumId']?.toString() ?? '';
    final channelName = extra['channelName']?.toString() ?? '';
    final channelLogo = extra['channelLogo']?.toString() ?? '';
    final streamUrl = extra['streamUrl']?.toString() ?? '';
    final price = extra['price'] != null ? double.tryParse(extra['price'].toString()) : null;
    final itemCount = extra['itemCount'] != null ? int.tryParse(extra['itemCount'].toString()) : null;

    if (shareType == 'album') {
      return _buildAlbumShareCard(
        context,
        albumId: albumId,
        title: title,
        coverUrl: thumbnailUrl.isNotEmpty ? thumbnailUrl : url,
        caption: caption,
        price: price,
        itemCount: itemCount,
        extra: extra,
        timeStr: timeStr,
      );
    } else if (shareType == 'livetv') {
      return _buildLiveTvShareCard(
        context,
        channelName: channelName.isNotEmpty ? channelName : title,
        logoUrl: channelLogo.isNotEmpty ? channelLogo : thumbnailUrl,
        streamUrl: streamUrl.isNotEmpty ? streamUrl : url,
        quality: quality,
        caption: caption,
        extra: extra,
        timeStr: timeStr,
      );
    } else {
      // Default: Video / Movie / Extracted Link / Image
      return _buildVideoShareCard(
        context,
        title: title,
        url: url,
        thumbnailUrl: thumbnailUrl,
        caption: caption,
        duration: duration,
        quality: quality,
        streamUrl: streamUrl,
        isImage: shareType == 'image',
        extra: extra,
        timeStr: timeStr,
      );
    }
  }

  /// 🎬 Structured Rich Video / Movie Share Card
  Widget _buildVideoShareCard(
    BuildContext context, {
    required String title,
    required String url,
    required String thumbnailUrl,
    required String caption,
    required String duration,
    required String quality,
    required String streamUrl,
    required bool isImage,
    required Map<String, dynamic> extra,
    required String timeStr,
  }) {
    final isMe = widget.isMe;
    final currentTheme = _effectiveTheme;

    // Clean title (strip leading symbols or extra spaces)
    final rawTitle = title.replaceFirst(RegExp(r'^[🔗🎬📁📺🖼️]\s*'), '').trim();
    final cleanTitle = rawTitle.isNotEmpty
        ? rawTitle
        : (isImage ? "Shared Photo" : "Shared Video");

    // Caption extraction (from extra or message text newline)
    String effectiveCaption = caption.trim();
    if (effectiveCaption.isEmpty && widget.message.text.contains('\n')) {
      effectiveCaption = widget.message.text.substring(widget.message.text.indexOf('\n') + 1).trim();
    }

    final subtitle = extra['subtitle']?.toString() ?? extra['userName']?.toString() ?? '';
    final category = extra['category']?.toString().toUpperCase() ?? (isImage ? 'PHOTO' : 'MOVIE');

    // Smart quality label (single clean badge, never duplicated)
    String effectiveQuality = quality.trim().toUpperCase();
    if (effectiveQuality.isEmpty) {
      if (cleanTitle.toUpperCase().contains('4K')) {
        effectiveQuality = '4K';
      } else if (cleanTitle.toUpperCase().contains('1080')) {
        effectiveQuality = '1080P';
      } else if (cleanTitle.toUpperCase().contains('720')) {
        effectiveQuality = '720P';
      } else if (!isImage) {
        effectiveQuality = 'HD';
      }
    }

    // Clean duration - avoid dummy or broken strings
    final bool hasValidDuration = duration.isNotEmpty &&
        duration != 'HD • 45 min left' &&
        duration.toLowerCase() != 'null' &&
        duration != '0:00';
    final cleanDuration = hasValidDuration ? duration.trim() : '';

    final rawStream = streamUrl.isNotEmpty
        ? streamUrl
        : (extra['extractedMp4Url']?.toString() ?? '');
    // Only treat as direct extracted stream if it's NOT an HTML webpage
    final bool isDirectMedia = rawStream.isNotEmpty &&
        (rawStream.contains('.mp4') ||
         rawStream.contains('.m3u8') ||
         rawStream.contains('.mkv') ||
         rawStream.contains('r2.cloudflarestorage.com') ||
         rawStream.contains('/api/pb-stream') ||
         rawStream.contains('googlevideo.com') ||
         rawStream.contains('workers.dev') ||
         rawStream.contains('.webm') ||
         rawStream.contains('surify.online/proxy'));

    final linkModel = LinkModel(
      id: extra['linkId']?.toString() ?? 'temp_msg_${widget.message.id}',
      userId: '',
      userName: extra['userName']?.toString() ?? (subtitle.isNotEmpty ? subtitle : 'CNEVOZ'),
      title: cleanTitle,
      originalUrl: extra['originalUrl']?.toString() ?? url,
      extractedMp4Url: isDirectMedia ? rawStream : null,
      thumbnailUrl: thumbnailUrl,
      duration: hasValidDuration ? cleanDuration : null,
      createdAt: DateTime.now(),
      isImage: isImage,
    );

    final screenWidth = MediaQuery.sizeOf(context).width;
    final cardWidth = screenWidth < 500
        ? (screenWidth * 0.78).clamp(275.0, 330.0)
        : 340.0;

    void openPlayback() {
      if (isImage) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ImageViewerScreen(
              imageUrl: linkModel.thumbnailUrl.isNotEmpty
                  ? linkModel.thumbnailUrl
                  : (linkModel.extractedMp4Url ?? linkModel.originalUrl),
              title: linkModel.title,
              originalUrl: linkModel.originalUrl,
            ),
          ),
        );
      } else {
        PluginPlaybackHelper.playSharedMedia(
          context,
          link: linkModel,
          extra: extra,
        );
      }
    }

    return SizedBox(
      width: cardWidth,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. Cinematic 16:9 Thumbnail Header with Play Button & Badges
          InkWell(
            onTap: openPlayback,
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Base image / placeholder
                  Container(
                    color: const Color(0xFF141923),
                    child: thumbnailUrl.isNotEmpty
                        ? FastNetworkImage(
                            imageUrl: thumbnailUrl,
                            fit: BoxFit.cover,
                            memCacheWidth: 600,
                          )
                        : Container(
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                            ),
                            child: Center(
                              child: Icon(
                                isImage ? Icons.image_rounded : Icons.movie_filter_rounded,
                                color: currentTheme.accentColor.withValues(alpha: 0.8),
                                size: 42,
                              ),
                            ),
                          ),
                  ),

                  // Cinematic Top & Bottom Vignette Gradients
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.55),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.65),
                          ],
                          stops: const [0.0, 0.45, 1.0],
                        ),
                      ),
                    ),
                  ),

                  // Top Badges Row
                  Positioned(
                    top: 8,
                    left: 8,
                    right: 8,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Media Type Pill (e.g. MOVIE / VIDEO / PHOTO)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.2),
                              width: 0.7,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isImage ? Icons.image_rounded : Icons.movie_creation_rounded,
                                color: currentTheme.accentColor,
                                size: 11,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                category,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Quality Badge (e.g. 4K / HD)
                        if (!isImage && effectiveQuality.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: effectiveQuality == '4K'
                                  ? const Color(0xFFFFB800)
                                  : Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(
                                color: effectiveQuality == '4K'
                                    ? Colors.amberAccent
                                    : Colors.white.withValues(alpha: 0.22),
                                width: 0.7,
                              ),
                            ),
                            child: Text(
                              effectiveQuality,
                              style: TextStyle(
                                color: effectiveQuality == '4K' ? Colors.black : Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  // Center Play Button
                  if (!isImage)
                    Center(
                      child: Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.52),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.85),
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.45),
                              blurRadius: 12,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                      ),
                    ),

                  // Bottom Right: Duration Pill
                  if (hasValidDuration)
                    Positioned(
                      bottom: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.18),
                            width: 0.6,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.access_time_rounded,
                              color: Colors.white,
                              size: 10,
                            ),
                            const SizedBox(width: 3.5),
                            Text(
                              cleanDuration,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // 2. Structured Metadata & Content Section
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Video / Movie Title
                InkWell(
                  onTap: openPlayback,
                  child: Text(
                    cleanTitle,
                    style: TextStyle(
                      color: isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      height: 1.25,
                      letterSpacing: -0.1,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),

                // Optional Caption (if any)
                if (effectiveCaption.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    effectiveCaption,
                    style: TextStyle(
                      color: (isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther)
                          .withValues(alpha: 0.88),
                      fontSize: 12.5,
                      height: 1.25,
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],

                // Subtitle / Stream Provider Info
                const SizedBox(height: 5),
                Row(
                  children: [
                    Icon(
                      Icons.stream_rounded,
                      size: 12,
                      color: currentTheme.accentColor,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        subtitle.isNotEmpty
                            ? subtitle
                            : (extra['userName']?.toString() ?? "Direct Stream"),
                        style: TextStyle(
                          color: (isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther)
                              .withValues(alpha: 0.65),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 8),
                Divider(
                  height: 1,
                  thickness: 0.5,
                  color: (isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther)
                      .withValues(alpha: 0.14),
                ),
                const SizedBox(height: 6),

                // Bottom Action & Timestamp Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Action Buttons Row: "Watch Now" Pill & Share Icon
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: openPlayback,
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: currentTheme.accentColor.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: currentTheme.accentColor.withValues(alpha: 0.35),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.play_arrow_rounded,
                                  size: 14,
                                  color: currentTheme.accentColor,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  isImage ? "View" : "Watch Now",
                                  style: TextStyle(
                                    color: isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        // Quick Forward / Share
                        InkWell(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            DirectMediaShareSheet.showForLink(context, linkModel);
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: (isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther)
                                  .withValues(alpha: 0.08),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.share_outlined,
                              size: 13,
                              color: (isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther)
                                  .withValues(alpha: 0.7),
                            ),
                          ),
                        ),
                      ],
                    ),

                    // Timestamp and Delivery Status
                    _buildTimestampAndStatus(isMe, timeStr),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 📁 Rich Album Share Card
  Widget _buildAlbumShareCard(
    BuildContext context, {
    required String albumId,
    required String title,
    required String coverUrl,
    required String caption,
    required double? price,
    required int? itemCount,
    required Map<String, dynamic> extra,
    required String timeStr,
  }) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 320),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFFA855F7).withValues(alpha: 0.25),
            Colors.black.withValues(alpha: 0.4),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFA855F7).withValues(alpha: 0.4), width: 1),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () {
                final albumProvider = context.read<AlbumProvider>();
                AlbumModel? foundAlbum;
                for (final a in [...albumProvider.userAlbums, ...albumProvider.publicAlbums, ...albumProvider.purchasedAlbums]) {
                  if (a.id == albumId) {
                    foundAlbum = a;
                    break;
                  }
                }

                final album = foundAlbum ??
                    AlbumModel(
                      id: albumId.isNotEmpty ? albumId : 'album_${widget.message.id}',
                      userId: extra['userId']?.toString() ?? '',
                      userName: extra['userName']?.toString() ?? 'CNEVOZ',
                      title: title,
                      description: extra['description']?.toString() ?? '',
                      isPublic: true,
                      createdAt: DateTime.now(),
                      coverUrl: coverUrl,
                      linkIds: const [],
                      isPaid: price != null && price > 0,
                      price: price ?? 0.0,
                      saleType: 'lifetime',
                      subscriptionDuration: 'lifetime',
                      tierPrices: const {},
                      purchaseTypes: const {},
                      purchaseExpiries: const {},
                      purchasedUserIds: const [],
                      demoLinkIds: const [],
                      demoLinkId: '',
                      demoLinkTitle: '',
                      demoLinkUrl: '',
                      savedByUsers: const [],
                      sortOrder: 0,
                      subAlbumIds: const [],
                      videoCount: itemCount ?? (int.tryParse(extra['videoCount']?.toString() ?? '0') ?? 0),
                      photoCount: int.tryParse(extra['photoCount']?.toString() ?? '0') ?? 0,
                      subAlbumCount: int.tryParse(extra['subAlbumCount']?.toString() ?? '0') ?? 0,
                      thumbnailIsPortrait: false,
                    );

                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AlbumDetailScreen(album: album),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    // Album Cover Image
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: 64,
                        height: 64,
                        color: const Color(0xFF1E162E),
                        child: coverUrl.isNotEmpty
                            ? FastNetworkImage(
                                imageUrl: coverUrl,
                                fit: BoxFit.cover,
                                memCacheWidth: 140,
                              )
                            : const Center(
                                child: Icon(
                                  Icons.folder_special_rounded,
                                  color: Color(0xFFA855F7),
                                  size: 32,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Album Details
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFA855F7).withValues(alpha: 0.3),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: const Color(0xFFA855F7), width: 0.8),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.folder_special_rounded, color: Color(0xFFA855F7), size: 10),
                                    SizedBox(width: 3),
                                    Text(
                                      "ALBUM",
                                      style: TextStyle(
                                        color: Color(0xFFA855F7),
                                        fontSize: 9,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (price != null) ...[
                                const SizedBox(width: 6),
                                Text(
                                  price > 0 ? "₹${price.toStringAsFixed(0)}" : "FREE",
                                  style: TextStyle(
                                    color: price > 0 ? const Color(0xFF22C55E) : Colors.amber,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              height: 1.2,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            "${itemCount ?? 0} Videos • Tap to View",
                            style: const TextStyle(color: Colors.white60, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white38, size: 14),
                  ],
                ),
              ),
            ),
            if (caption.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    caption,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
              child: Align(
                alignment: Alignment.bottomRight,
                child: _buildTimestampAndStatus(widget.isMe, timeStr),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 📺 Rich Live TV Share Card
  Widget _buildLiveTvShareCard(
    BuildContext context, {
    required String channelName,
    required String logoUrl,
    required String streamUrl,
    required String quality,
    required String caption,
    required Map<String, dynamic> extra,
    required String timeStr,
  }) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 320),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFFFF334B).withValues(alpha: 0.2),
            Colors.black.withValues(alpha: 0.45),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFF334B).withValues(alpha: 0.4), width: 1),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () async {
                final canPlay = await PluginPlaybackHelper.checkAndPromptPluginInstallation(
                  context,
                  PluginService.livetvOfficialPlugin,
                );
                if (!canPlay || !context.mounted) return;

                final channel = ChannelModel(
                  name: channelName,
                  logoUrl: logoUrl,
                  streamUrl: streamUrl,
                  country: extra['country']?.toString() ?? 'IN',
                  groupTitle: extra['groupTitle']?.toString() ?? extra['category']?.toString() ?? 'Live',
                  tvgId: extra['tvgId']?.toString() ?? '',
                  language: extra['language']?.toString() ?? 'Hindi',
                  quality: quality.isNotEmpty ? quality : 'HD',
                  isYouTube: extra['isYouTube'] == true,
                  isTwitch: extra['isTwitch'] == true,
                );

                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => LiveTvPlayerScreen(channel: channel),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    // Channel Logo
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: 54,
                        height: 54,
                        color: const Color(0xFF1F1A24),
                        child: logoUrl.isNotEmpty
                            ? FastNetworkImage(
                                imageUrl: logoUrl,
                                fit: BoxFit.contain,
                                memCacheWidth: 120,
                              )
                            : const Center(
                                child: Icon(
                                  Icons.live_tv_rounded,
                                  color: Color(0xFFFF334B),
                                  size: 28,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Channel Info
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFF334B),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.circle, color: Colors.white, size: 6),
                                    SizedBox(width: 3),
                                    Text(
                                      "LIVE",
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (quality.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Text(
                                  quality.toUpperCase(),
                                  style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            channelName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              height: 1.2,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            "Tap to Watch Live TV 📺",
                            style: TextStyle(color: Colors.white60, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.play_circle_fill_rounded, color: Color(0xFFFF334B), size: 28),
                  ],
                ),
              ),
            ),
            if (caption.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    caption,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
              child: Align(
                alignment: Alignment.bottomRight,
                child: _buildTimestampAndStatus(widget.isMe, timeStr),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 📞 WhatsApp Style Call Log Card
  Widget _buildCallLogContent(BuildContext context) {
    final message = widget.message;
    final isMe = widget.isMe;
    final currentTheme = _effectiveTheme;
    final extra = message.extraData ?? {};
    final isVideo = (extra['callType']?.toString() == 'video') || message.text.toLowerCase().contains('video');
    final callStatus = extra['callStatus']?.toString().toLowerCase() ?? '';
    final durationSec = int.tryParse(extra['durationSeconds']?.toString() ?? '0') ?? 0;
    final timeStr = formatTime(message.timestamp);

    final isMissed = callStatus == 'missed' || (callStatus == 'unanswered' && !isMe);
    final isDeclined = callStatus == 'declined';

    // Determine status arrow icon and color (WhatsApp Style)
    final IconData arrowIcon;
    final Color arrowColor;
    final String statusLabel;

    if (isMissed) {
      arrowIcon = Icons.call_received_rounded;
      arrowColor = const Color(0xFFFF5252);
      statusLabel = isMe ? "Unanswered" : "Missed";
    } else if (isDeclined) {
      arrowIcon = Icons.call_missed_rounded;
      arrowColor = const Color(0xFFFF5252);
      statusLabel = "Declined";
    } else if (durationSec > 0) {
      arrowIcon = isMe ? Icons.call_made_rounded : Icons.call_received_rounded;
      arrowColor = const Color(0xFF25D366);
      final m = durationSec ~/ 60;
      final s = durationSec % 60;
      statusLabel = m > 0 ? "$m min $s sec" : "$s sec";
    } else {
      arrowIcon = isMe ? Icons.call_made_rounded : Icons.call_received_rounded;
      arrowColor = isMe ? Colors.white60 : const Color(0xFFFF5252);
      statusLabel = isMe ? "Cancelled" : "Missed";
    }

    // Remote peer contact info for one-tap callback
    final targetUid = isMe
        ? (extra['receiverId']?.toString() ?? message.receiverId)
        : (extra['callerId']?.toString() ?? message.senderId);
    final targetName = isMe
        ? (extra['receiverName']?.toString() ?? 'Contact')
        : (extra['callerName']?.toString() ?? message.senderName);
    final targetPhoto = isMe
        ? (extra['receiverPhoto']?.toString() ?? '')
        : (extra['callerPhoto']?.toString() ?? message.senderPhoto);

    return Container(
      constraints: const BoxConstraints(minWidth: 210),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Left Icon Circle
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isMissed || isDeclined
                  ? const Color(0xFFFF5252).withValues(alpha: 0.15)
                  : Colors.white.withValues(alpha: 0.12),
              border: Border.all(
                color: isMissed || isDeclined
                    ? const Color(0xFFFF5252).withValues(alpha: 0.35)
                    : Colors.white24,
                width: 1.0,
              ),
            ),
            child: Center(
              child: Icon(
                isVideo ? Icons.videocam_rounded : Icons.phone_rounded,
                color: isMissed || isDeclined ? const Color(0xFFFF5252) : Colors.white,
                size: 20,
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Middle Column: Title & Subtitle + Arrow
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isVideo ? "Video call" : "Voice call",
                  style: TextStyle(
                    color: isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther,
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Icon(
                      arrowIcon,
                      color: arrowColor,
                      size: 13.5,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      statusLabel,
                      style: TextStyle(
                        color: isMissed || isDeclined
                            ? const Color(0xFFFF5252)
                            : (isMe ? currentTheme.bubbleTextMe.withValues(alpha: 0.8) : currentTheme.bubbleTextOther.withValues(alpha: 0.75)),
                        fontSize: 12,
                        fontWeight: isMissed || isDeclined ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      timeStr,
                      style: TextStyle(
                        color: isMe
                            ? currentTheme.bubbleTextMe.withValues(alpha: 0.7)
                            : currentTheme.bubbleTextOther.withValues(alpha: 0.65),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // Right: Direct Call Back Button
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () async {
                if (targetUid.isEmpty) return;
                try {
                  final callProvider = context.read<DirectCallProvider>();
                  final call = await callProvider.makeCall(
                    receiverId: targetUid,
                    receiverName: targetName,
                    receiverPhoto: targetPhoto,
                    callType: isVideo ? DirectCallType.video : DirectCallType.audio,
                  );
                  if (call != null && context.mounted) {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => DirectCallScreen(call: call),
                      ),
                    );
                  }
                } catch (e) {
                  debugPrint("Call back error: $e");
                }
              },
              child: Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: currentTheme.accentColor.withValues(alpha: 0.18),
                  border: Border.all(
                    color: currentTheme.accentColor.withValues(alpha: 0.35),
                    width: 1.0,
                  ),
                ),
                child: Icon(
                  isVideo ? Icons.videocam_rounded : Icons.phone_rounded,
                  color: currentTheme.accentColor,
                  size: 17,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 🚫 WhatsApp Style Deleted Message Content
  Widget _buildDeletedMessageContent(bool isMe, String timeStr) {
    final currentTheme = _effectiveTheme;
    final deletedText =
        isMe ? "You deleted this message" : "This message was deleted";

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Wrap(
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: 8,
        runSpacing: 2,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.block_rounded,
                size: 14,
                color: isMe
                    ? currentTheme.bubbleTextMe.withValues(alpha: 0.5)
                    : currentTheme.bubbleTextOther.withValues(alpha: 0.5),
              ),
              const SizedBox(width: 5),
              Text(
                deletedText,
                style: TextStyle(
                  color: isMe
                      ? currentTheme.bubbleTextMe.withValues(alpha: 0.7)
                      : currentTheme.bubbleTextOther.withValues(alpha: 0.6),
                  fontSize: 13.5,
                  fontStyle: FontStyle.italic,
                  height: 1.3,
                ),
              ),
            ],
          ),
          _buildTimestampAndStatus(isMe, timeStr),
        ],
      ),
    );
  }
}

/// A Telegram/WhatsApp style bidirectional rubber-band swipe gesture wrapper.
/// - Drag RIGHT: Triggers Reply action with animated curved reply indicator and haptics.
/// - Drag LEFT: Triggers Message Info / Seen Timestamps Sheet with animated info indicator and haptics.
class SwipeToReplyWrapper extends StatefulWidget {
  final Widget child;
  final VoidCallback onReply;
  final VoidCallback? onInfo;
  final bool enabled;

  const SwipeToReplyWrapper({
    super.key,
    required this.child,
    required this.onReply,
    this.onInfo,
    this.enabled = true,
  });

  @override
  State<SwipeToReplyWrapper> createState() => _SwipeToReplyWrapperState();
}

class _SwipeToReplyWrapperState extends State<SwipeToReplyWrapper>
    with SingleTickerProviderStateMixin {
  late final AnimationController _springController;
  late Animation<double> _springAnim;

  double _dragOffset = 0.0;
  bool _hasTriggeredHapticRight = false;
  bool _hasTriggeredHapticLeft = false;

  static const double _maxAllowedDragRight = 72.0;
  static const double _triggerThresholdRight = 36.0;

  static const double _maxAllowedDragLeft = -72.0;
  static const double _triggerThresholdLeft = -36.0;

  @override
  void initState() {
    super.initState();
    _springController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
    _springAnim = Tween<double>(begin: 0.0, end: 0.0).animate(
      CurvedAnimation(parent: _springController, curve: Curves.easeOutCubic),
    )..addListener(() {
        setState(() {
          _dragOffset = _springAnim.value;
        });
      });
  }

  @override
  void dispose() {
    _springController.dispose();
    super.dispose();
  }

  void _onHorizontalDragStart(DragStartDetails details) {
    if (!widget.enabled) return;
    _springController.stop();
    _hasTriggeredHapticRight = false;
    _hasTriggeredHapticLeft = false;
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    if (!widget.enabled) return;
    final delta = details.primaryDelta ?? 0.0;
    final newOffset = _dragOffset + delta;

    double clamped;
    if (newOffset >= 0) {
      // ➡️ Swiping Right -> Reply Action
      if (newOffset <= _triggerThresholdRight) {
        clamped = newOffset;
      } else {
        final excess = newOffset - _triggerThresholdRight;
        clamped = _triggerThresholdRight +
            (excess * 0.35).clamp(0.0, _maxAllowedDragRight - _triggerThresholdRight);
      }

      if (clamped >= _triggerThresholdRight && !_hasTriggeredHapticRight) {
        HapticFeedback.mediumImpact();
        _hasTriggeredHapticRight = true;
      } else if (clamped < _triggerThresholdRight && _hasTriggeredHapticRight) {
        _hasTriggeredHapticRight = false;
      }
    } else {
      // ⬅️ Swiping Left -> Message Info & Timestamps Action
      if (widget.onInfo == null) {
        if (_dragOffset != 0) setState(() => _dragOffset = 0);
        return;
      }

      if (newOffset >= _triggerThresholdLeft) {
        clamped = newOffset;
      } else {
        final excess = newOffset - _triggerThresholdLeft;
        clamped = _triggerThresholdLeft +
            (excess * 0.35).clamp(_maxAllowedDragLeft - _triggerThresholdLeft, 0.0);
      }

      if (clamped <= _triggerThresholdLeft && !_hasTriggeredHapticLeft) {
        HapticFeedback.mediumImpact();
        _hasTriggeredHapticLeft = true;
      } else if (clamped > _triggerThresholdLeft && _hasTriggeredHapticLeft) {
        _hasTriggeredHapticLeft = false;
      }
    }

    setState(() {
      _dragOffset = clamped;
    });
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (!widget.enabled) return;
    if (_dragOffset >= _triggerThresholdRight) {
      widget.onReply();
    } else if (_dragOffset <= _triggerThresholdLeft && widget.onInfo != null) {
      widget.onInfo!();
    }
    _animateBack();
  }

  void _onHorizontalDragCancel() {
    if (!widget.enabled) return;
    _animateBack();
  }

  void _animateBack() {
    _springAnim = Tween<double>(begin: _dragOffset, end: 0.0).animate(
      CurvedAnimation(parent: _springController, curve: Curves.easeOutCubic),
    );
    _springController.forward(from: 0.0);
    _hasTriggeredHapticRight = false;
    _hasTriggeredHapticLeft = false;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;

    final progressRight = (_dragOffset / _triggerThresholdRight).clamp(0.0, 1.0);
    final isTriggeredRight = _dragOffset >= _triggerThresholdRight;

    final progressLeft = (_dragOffset / _triggerThresholdLeft).clamp(0.0, 1.0);
    final isTriggeredLeft = _dragOffset <= _triggerThresholdLeft;

    return GestureDetector(
      onHorizontalDragStart: _onHorizontalDragStart,
      onHorizontalDragUpdate: _onHorizontalDragUpdate,
      onHorizontalDragEnd: _onHorizontalDragEnd,
      onHorizontalDragCancel: _onHorizontalDragCancel,
      behavior: HitTestBehavior.translucent,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // 1. Reply Icon Indicator on the Left (Swiping Right)
          if (_dragOffset > 1)
            Positioned(
              left: 10,
              child: Opacity(
                opacity: progressRight,
                child: Transform.scale(
                  scale: 0.55 + (0.45 * progressRight),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isTriggeredRight
                          ? AppColors.primaryLight
                          : AppColors.primaryLight.withValues(alpha: 0.22),
                      boxShadow: isTriggeredRight
                          ? [
                              BoxShadow(
                                color: AppColors.primaryLight
                                    .withValues(alpha: 0.5),
                                blurRadius: 12,
                                spreadRadius: 2,
                              )
                            ]
                          : null,
                    ),
                    child: Icon(
                      Icons.reply_rounded,
                      size: 20,
                      color: isTriggeredRight ? Colors.black : AppColors.primaryLight,
                    ),
                  ),
                ),
              ),
            ),

          // 2. Message Info / Timestamps Indicator on the Right (Swiping Left)
          if (_dragOffset < -1 && widget.onInfo != null)
            Positioned(
              right: 10,
              child: Opacity(
                opacity: progressLeft,
                child: Transform.scale(
                  scale: 0.55 + (0.45 * progressLeft),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isTriggeredLeft
                          ? const Color(0xFF38BDF8)
                          : const Color(0xFF38BDF8).withValues(alpha: 0.22),
                      boxShadow: isTriggeredLeft
                          ? [
                              BoxShadow(
                                color: const Color(0xFF38BDF8)
                                    .withValues(alpha: 0.5),
                                blurRadius: 12,
                                spreadRadius: 2,
                              )
                            ]
                          : null,
                    ),
                    child: Icon(
                      Icons.info_outline_rounded,
                      size: 20,
                      color: isTriggeredLeft ? Colors.black : const Color(0xFF38BDF8),
                    ),
                  ),
                ),
              ),
            ),

          // Clamped animated sliding message bubble
          Transform.translate(
            offset: Offset(_dragOffset, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}


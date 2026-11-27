import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import '../../../models/direct_chat_message_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/watch_party_provider.dart';
import '../../../utils/constants.dart';
import '../../../services/chat_theme_service.dart';
import '../../../services/chat_local_storage_service.dart';
import '../../../services/chat_encryption_service.dart';
import '../../../services/direct_chat_service.dart';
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
import '../../../utils/animated_emoji_registry.dart';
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
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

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
  DateTime? _activeTimerExpiresAt;
  Timer? _ephemeralLiveTimer;
  Uint8List? _ephemeralCachedBytes;

  @override
  void initState() {
    super.initState();
    _activeTimerExpiresAt = DirectChatService.getEphemeralExpiry(
      widget.message.id,
      widget.message,
    );
    if (DirectChatService.isEphemeralConsumed(
          widget.message.id,
          widget.message,
        ) ||
        widget.message.extraData?['isConsumed'] == true) {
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
        CurvedAnimation(parent: _animController!, curve: Curves.easeOutBack),
      );

      _slideAnim =
          Tween<Offset>(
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

  void _checkOrStartEphemeralLiveTimer(
    DateTime timerExpiresAt,
    String connectionId,
    String messageId,
  ) {
    _ephemeralLiveTimer?.cancel();
    if (DateTime.now().isAfter(timerExpiresAt)) {
      if (!_locallyConsumed) {
        _locallyConsumed = true;
        _ephemeralCachedBytes = null;
        context.read<DirectChatProvider>().consumeEphemeralMessage(
          connectionId: connectionId,
          messageId: messageId,
        );
        if (mounted) setState(() {});
      }
      return;
    }

    _ephemeralLiveTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (DateTime.now().isAfter(timerExpiresAt)) {
        timer.cancel();
        _locallyConsumed = true;
        _ephemeralCachedBytes = null;
        context.read<DirectChatProvider>().consumeEphemeralMessage(
          connectionId: connectionId,
          messageId: messageId,
        );
        setState(() {});
      } else {
        setState(() {});
      }
    });
  }

  @override
  void didUpdateWidget(covariant ChatMessageBubbleWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final exp = DirectChatService.getEphemeralExpiry(
      widget.message.id,
      widget.message,
    );
    if (exp != null && _activeTimerExpiresAt == null) {
      _activeTimerExpiresAt = exp;
    }
    if ((DirectChatService.isEphemeralConsumed(
              widget.message.id,
              widget.message,
            ) ||
            widget.message.extraData?['isConsumed'] == true) &&
        !_locallyConsumed) {
      _locallyConsumed = true;
    }
  }

  @override
  void dispose() {
    _ephemeralLiveTimer?.cancel();
    _animController?.dispose();
    super.dispose();
  }

  bool get _isAlbum =>
      !widget.message.isDeleted &&
      widget.albumMessages != null &&
      widget.albumMessages!.where((m) => !m.isDeleted).length > 1;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final message = widget.message;
    final isMe = widget.isMe;
    final isSticker = message.isSticker;
    final animatedEmojiAsset =
        (message.type == DirectMessageType.text && !message.isViewOnce)
        ? AnimatedEmojiRegistry.getAnimatedAsset(message.text)
        : null;
    final int staticEmojiCount = (message.type == DirectMessageType.text &&
            !message.isViewOnce &&
            animatedEmojiAsset == null)
        ? AnimatedEmojiRegistry.getOnlyEmojiCount(message.text)
        : 0;
    final bool isStaticJumboEmoji = staticEmojiCount > 0;
    final isStickerOrAnimated = isSticker || (animatedEmojiAsset != null) || isStaticJumboEmoji;
    final isMediaMessage =
        (message.type == DirectMessageType.image && !isSticker) ||
        message.type == DirectMessageType.video ||
        message.type == DirectMessageType.linkShare ||
        message.type == DirectMessageType.location ||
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

    final bool isCardShare = message.type == DirectMessageType.linkShare ||
        message.type == DirectMessageType.watchPartyInvite;

    final BorderRadius bubbleBorderRadius = isStickerOrAnimated
        ? BorderRadius.circular(12)
        : (isCardShare
            ? BorderRadius.circular(16)
            : BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(isMe ? 18 : 4),
                bottomRight: Radius.circular(isMe ? 4 : 18),
              ));

    final Border? bubbleBorder = isStickerOrAnimated
        ? null
        : Border.all(
            color: isMe
                ? (currentTheme.isLight
                    ? const Color(0xFFB8D8F4)
                    : currentTheme.accentColor.withValues(
                        alpha: 0.35,
                      ))
                : (currentTheme.isLight
                    ? const Color(0xFFDED3C4)
                    : const Color(0xFF334155)),
            width: isCardShare ? 1.0 : 0.9,
          );

    final bubbleContainer = Container(
      constraints: BoxConstraints(maxWidth: maxBubbleWidth),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          widget.isHighlighted
              ? AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut,
                  decoration: BoxDecoration(
                    color: isStickerOrAnimated
                        ? Colors.transparent
                        : (isMe
                              ? currentTheme.bubbleColorMe.withValues(
                                  alpha: 0.95,
                                )
                              : currentTheme.bubbleColorOther.withValues(
                                  alpha: 0.95,
                                )),
                    borderRadius: bubbleBorderRadius,
                    border: isStickerOrAnimated
                        ? Border.all(color: AppColors.primaryLight, width: 2.0)
                        : Border.all(color: AppColors.primaryLight, width: 2.4),
                    boxShadow: isStickerOrAnimated
                        ? null
                        : [
                            BoxShadow(
                              color: AppColors.primaryLight.withValues(
                                alpha: 0.65,
                              ),
                              blurRadius: 18,
                              spreadRadius: 2.5,
                            ),
                          ],
                  ),
                  foregroundDecoration: isStickerOrAnimated
                      ? null
                      : BoxDecoration(
                          borderRadius: bubbleBorderRadius,
                          border: Border.all(
                            color: AppColors.primaryLight,
                            width: 2.2,
                          ),
                        ),
                  clipBehavior: (isMediaMessage && !isStickerOrAnimated)
                      ? Clip.antiAlias
                      : Clip.none,
                  padding: isStickerOrAnimated
                      ? EdgeInsets.zero
                      : (isMediaMessage
                            ? EdgeInsets.zero
                            : const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 8,
                              )),
                  child: _buildBubbleBody(
                    isMe,
                    timeStr,
                    isSticker,
                    isMediaMessage,
                    currentTheme,
                    animatedEmojiAsset: animatedEmojiAsset,
                    isStaticJumboEmoji: isStaticJumboEmoji,
                    staticEmojiCount: staticEmojiCount,
                  ),
                )
              : Container(
                  decoration: BoxDecoration(
                    color: isStickerOrAnimated
                        ? Colors.transparent
                        : (isMe
                              ? currentTheme.bubbleColorMe
                              : currentTheme.bubbleColorOther),
                    borderRadius: bubbleBorderRadius,
                    border: bubbleBorder,
                    boxShadow: isStickerOrAnimated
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
                  foregroundDecoration: isStickerOrAnimated
                      ? null
                      : BoxDecoration(
                          borderRadius: bubbleBorderRadius,
                          border: bubbleBorder,
                        ),
                  clipBehavior: (isMediaMessage && !isStickerOrAnimated)
                      ? Clip.antiAlias
                      : Clip.none,
                  padding: isStickerOrAnimated
                      ? EdgeInsets.zero
                      : (isMediaMessage
                            ? EdgeInsets.zero
                            : const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 8,
                              )),
                  child: _buildBubbleBody(
                    isMe,
                    timeStr,
                    isSticker,
                    isMediaMessage,
                    currentTheme,
                    animatedEmojiAsset: animatedEmojiAsset,
                    isStaticJumboEmoji: isStaticJumboEmoji,
                    staticEmojiCount: staticEmojiCount,
                  ),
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
                  alignment: isMe
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: bubbleContainer,
                ),
        ),
      ),
    );

    Widget result = bubble;
    if (widget.animateEntrance &&
        _fadeAnim != null &&
        _slideAnim != null &&
        _scaleAnim != null &&
        _sizeAnim != null) {
      result = SizeTransition(
        sizeFactor: _sizeAnim!,
        child: FadeTransition(
          opacity: _fadeAnim!,
          child: SlideTransition(
            position: _slideAnim!,
            child: ScaleTransition(scale: _scaleAnim!, child: bubble),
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
    ChatThemeModel currentTheme, {
    String? animatedEmojiAsset,
    bool isStaticJumboEmoji = false,
    int staticEmojiCount = 0,
  }) {
    final message = widget.message;
    return Column(
      crossAxisAlignment: (isSticker || animatedEmojiAsset != null || isStaticJumboEmoji)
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
        // 🌟 Telegram/WhatsApp Style Animated Single Emoji
        else if (animatedEmojiAsset != null)
          _buildAnimatedEmojiContent(context, animatedEmojiAsset)
        // 🌟 WhatsApp Style Static Jumbo Emoji (1 to 3 Emojis with Structured Transparent Layout)
        else if (isStaticJumboEmoji)
          _buildStaticJumboEmojiContent(context, message.text, staticEmojiCount)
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
        // 8.5 Interactive Location Message
        else if (message.type == DirectMessageType.location)
          _buildLocationContent(context, timeStr)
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
                  color: isMe
                      ? currentTheme.bubbleTextMe
                      : currentTheme.bubbleTextOther,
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
                final fitsSideBySide =
                    isSingleLine &&
                    (textPainter.width + timestampWidth + 10 <=
                        constraints.maxWidth);

                if (fitsSideBySide) {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Flexible(child: Text.rich(textSpan)),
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

        // Non-text, non-image bottom timestamp fallback (Excluded for stickers & animated emojis)
        if (message.type != DirectMessageType.text &&
            message.type != DirectMessageType.callLog &&
            !isSticker &&
            animatedEmojiAsset == null &&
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

  Widget _buildTimestampAndStatus(
    bool isMe,
    String timeStr, {
    bool forceWhite = false,
  }) {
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
          Icon(Icons.timer_outlined, size: 11.0, color: textColor),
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

  Widget _buildStatusTick(
    MessageDeliveryStatus status, {
    bool forceWhite = false,
  }) {
    final currentTheme = _effectiveTheme;
    final tickColor = forceWhite
        ? Colors.white.withValues(alpha: 0.90)
        : currentTheme.bubbleTextMe.withValues(alpha: 0.75);

    Widget icon;
    switch (status) {
      case MessageDeliveryStatus.sending:
        icon = SizedBox(
          key: const ValueKey('tick_sending'),
          width: 11.0,
          height: 11.0,
          child: CircularProgressIndicator(
            strokeWidth: 1.4,
            valueColor: AlwaysStoppedAnimation<Color>(
              forceWhite
                  ? Colors.white.withValues(alpha: 0.85)
                  : currentTheme.bubbleTextMe.withValues(alpha: 0.65),
            ),
          ),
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
        : (currentTheme.isLight
              ? currentTheme.accentColor
              : const Color(0xFF38BDF8));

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
            border: Border(left: BorderSide(color: barColor, width: 3.5)),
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
          Text(reactionList.join(''), style: const TextStyle(fontSize: 12)),
          if (message.reactions.length > 1) ...[
            const SizedBox(width: 3),
            Text(
              "${message.reactions.length}",
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 6.5,
                  vertical: 2.5,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.52),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: _buildTimestampAndStatus(
                  isMe,
                  timeStr,
                  forceWhite: true,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // 🌟 WHATSAPP STYLE STATIC JUMBO EMOJI (1 to 3 Emojis with Structured Transparent Layout)
  // ==========================================
  Widget _buildStaticJumboEmojiContent(
      BuildContext context, String emojiText, int emojiCount) {
    final message = widget.message;
    final isMe = widget.isMe;
    final timeStr = formatTime(message.timestamp);

    // Dynamic scale matching authentic WhatsApp sizing:
    // 1 emoji -> 52px (Jumbo single emoji)
    // 2 emojis -> 38px
    // 3 emojis -> 30px
    final double fontSize = emojiCount == 1 ? 52.0 : (emojiCount == 2 ? 38.0 : 30.0);

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: emojiCount == 1 ? 8 : 4,
              vertical: 2,
            ),
            child: Text(
              emojiText.trim(),
              style: TextStyle(
                fontSize: fontSize,
                height: 1.15,
              ),
            ),
          ),
          const SizedBox(height: 2),
          // WhatsApp/Telegram style floating dark pill badge placed cleanly beneath emoji (no overlap!)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 6.5,
              vertical: 2.0,
            ),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.52),
              borderRadius: BorderRadius.circular(10),
            ),
            child: _buildTimestampAndStatus(isMe, timeStr, forceWhite: true),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // 🌟 TELEGRAM STYLE ANIMATED SINGLE EMOJI
  // ==========================================
  Widget _buildAnimatedEmojiContent(BuildContext context, String assetPath) {
    final message = widget.message;
    final isMe = widget.isMe;
    final timeStr = formatTime(message.timestamp);

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Container(
            constraints: const BoxConstraints(
              maxWidth: 130,
              maxHeight: 130,
              minWidth: 80,
              minHeight: 80,
            ),
            alignment: Alignment.center,
            child: _InteractiveAnimatedEmoji(
              assetPath: assetPath,
              fallbackText: message.text,
            ),
          ),
          const SizedBox(height: 2),
          // WhatsApp/Telegram style floating dark pill badge placed cleanly beneath emoji (no overlap!)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 6.5,
              vertical: 2.0,
            ),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.52),
              borderRadius: BorderRadius.circular(10),
            ),
            child: _buildTimestampAndStatus(isMe, timeStr, forceWhite: true),
          ),
        ],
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
  // 🔒 WHATSAPP STYLE VIEW ONCE & TIMED EPHEMERAL BUBBLE
  // ==========================================
  Widget _buildViewOnceBubble() {
    final message = widget.message;
    final isMe = widget.isMe;
    final currentTheme = _effectiveTheme;
    final timeStr = formatTime(message.timestamp);

    final extra = message.extraData;
    final duration = (extra?['viewDurationSeconds'] as num?)?.toInt() ?? 0;
    final bool isTimed = duration > 1;

    // Check timer expiration from persistent registry or message extraData
    final DateTime? timerExpiresAt =
        _activeTimerExpiresAt ??
        DirectChatService.getEphemeralExpiry(widget.message.id, widget.message);
    if (timerExpiresAt != null && _activeTimerExpiresAt == null) {
      _activeTimerExpiresAt = timerExpiresAt;
    }

    final bool isTimerExpired =
        isTimed &&
        timerExpiresAt != null &&
        DateTime.now().isAfter(timerExpiresAt);

    final isConsumed =
        DirectChatService.isEphemeralConsumed(
          widget.message.id,
          widget.message,
        ) ||
        (extra?['isConsumed'] == true) ||
        _locallyConsumed ||
        isTimerExpired;

    final isVideo = message.type == DirectMessageType.video;
    final mediaLabel = isVideo ? "Video" : "Photo";
    final isSending = message.status == MessageDeliveryStatus.sending;

    // If timed and active (opened but not expired), ensure live countdown timer is ticking on bubble
    if (isTimed &&
        timerExpiresAt != null &&
        !isConsumed &&
        _ephemeralLiveTimer == null &&
        !isMe) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !isConsumed) {
          _checkOrStartEphemeralLiveTimer(
            timerExpiresAt,
            widget.message.chatId,
            widget.message.id,
          );
        }
      });
    }

    int? remainingSeconds;
    if (isTimed && timerExpiresAt != null && !isConsumed) {
      final rem = timerExpiresAt.difference(DateTime.now()).inSeconds;
      remainingSeconds = rem > 0 ? rem : 0;
    }

    // Text & Subtitle determination
    final String titleText = mediaLabel;
    final String subtitleText;
    final Color titleColor;
    final Color subtitleColor;

    if (isConsumed) {
      subtitleText = isTimerExpired ? "Expired" : "Opened";
      titleColor =
          (isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther)
              .withValues(alpha: 0.55);
      subtitleColor =
          (isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther)
              .withValues(alpha: 0.45);
    } else if (isSending) {
      subtitleText = "Sending...";
      titleColor = isMe
          ? currentTheme.bubbleTextMe
          : currentTheme.bubbleTextOther;
      subtitleColor =
          (isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther)
              .withValues(alpha: 0.70);
    } else if (_isLoadingViewOnce) {
      subtitleText = "Loading...";
      titleColor = isMe
          ? currentTheme.bubbleTextMe
          : currentTheme.bubbleTextOther;
      subtitleColor =
          (isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther)
              .withValues(alpha: 0.70);
    } else {
      if (isMe) {
        subtitleText = isTimed ? "${duration}s View Once" : "View Once";
      } else if (isTimed && remainingSeconds != null && remainingSeconds > 0) {
        subtitleText = "Tap to view (${remainingSeconds}s left)";
      } else {
        subtitleText = "Tap to view";
      }
      titleColor = isMe
          ? currentTheme.bubbleTextMe
          : currentTheme.bubbleTextOther;
      subtitleColor =
          (isMe ? currentTheme.bubbleTextMe : currentTheme.bubbleTextOther)
              .withValues(alpha: 0.70);
    }

    return InkWell(
      onTap: () async {
        HapticFeedback.lightImpact();
        if (isConsumed) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isTimerExpired
                    ? "This $mediaLabel has expired"
                    : "This $mediaLabel was already viewed",
              ),
              backgroundColor: const Color(0xFF1E293B),
              duration: const Duration(seconds: 1),
            ),
          );
        } else if (isMe) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                "🔒 View once ${mediaLabel.toLowerCase()}s can only be opened by the recipient.",
              ),
              backgroundColor: const Color(0xFF1E293B),
              duration: const Duration(seconds: 2),
            ),
          );
        } else {
          if (_isLoadingViewOnce) return;

          int? effectiveSeconds;
          DateTime? activeExpiresAt =
              _activeTimerExpiresAt ??
              DirectChatService.getEphemeralExpiry(
                widget.message.id,
                widget.message,
              );

          if (isTimed) {
            if (activeExpiresAt == null) {
              // ⏱️ FIRST TIME EVER OPENING! Start absolute expiry countdown
              activeExpiresAt = DateTime.now().add(Duration(seconds: duration));
              _activeTimerExpiresAt = activeExpiresAt;
              DirectChatService.setEphemeralExpiry(
                widget.message.id,
                activeExpiresAt,
              );

              unawaited(
                context.read<DirectChatProvider>().recordEphemeralFirstOpened(
                  connectionId: widget.message.chatId,
                  messageId: widget.message.id,
                  expiresAt: activeExpiresAt,
                ),
              );
              if (mounted) {
                _checkOrStartEphemeralLiveTimer(
                  activeExpiresAt,
                  widget.message.chatId,
                  widget.message.id,
                );
              }
              effectiveSeconds = duration;
            } else {
              // Reopening within time window!
              final rem = activeExpiresAt.difference(DateTime.now()).inSeconds;
              if (rem <= 0) {
                // Expired just now!
                setState(() {
                  _locallyConsumed = true;
                  _ephemeralCachedBytes = null;
                });
                DirectChatService.setEphemeralConsumed(widget.message.id);
                context.read<DirectChatProvider>().consumeEphemeralMessage(
                  connectionId: widget.message.chatId,
                  messageId: widget.message.id,
                );
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text("This $mediaLabel has expired"),
                    backgroundColor: const Color(0xFF1E293B),
                    duration: const Duration(seconds: 1),
                  ),
                );
                return;
              }
              effectiveSeconds = rem;
            }
          }

          // Fetch preloaded bytes if not in memory
          Uint8List? preloadedBytes = _ephemeralCachedBytes;
          if (preloadedBytes == null || preloadedBytes.isEmpty) {
            setState(() {
              _isLoadingViewOnce = true;
            });

            try {
              if (message.localFilePath != null &&
                  message.localFilePath!.isNotEmpty) {
                final f = File(message.localFilePath!);
                if (await f.exists()) {
                  preloadedBytes = await f.readAsBytes();
                }
              }
              if ((preloadedBytes == null || preloadedBytes.isEmpty) &&
                  message.mediaUrl != null &&
                  message.mediaUrl!.isNotEmpty) {
                final resp = await http
                    .get(Uri.parse(message.mediaUrl!))
                    .timeout(const Duration(seconds: 60));
                if (resp.statusCode == 200) {
                  preloadedBytes = resp.bodyBytes;
                }
              }

              // 🔒 Decrypt if AES-256 encrypted
              if (preloadedBytes != null && preloadedBytes.isNotEmpty) {
                if (message.extraData?['isEncrypted'] == true) {
                  preloadedBytes = ChatEncryptionService.decryptBytes(
                    preloadedBytes,
                    widget.message.chatId,
                  );
                }
              }
            } catch (e) {
              debugPrint("Failed to preload view once media: $e");
            }

            if (!mounted) return;

            setState(() {
              _isLoadingViewOnce = false;
            });

            if (preloadedBytes == null || preloadedBytes.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    "⚠️ Failed to load $mediaLabel. Please check internet connection.",
                  ),
                  backgroundColor: const Color(0xFFEF4444),
                  duration: const Duration(seconds: 2),
                ),
              );
              return;
            }

            // Cache in memory for quick reopening within 10s/30s
            _ephemeralCachedBytes = preloadedBytes;
          }

          // Open ChatMediaViewerDialog
          ChatMediaViewerDialog.show(
            context,
            messages: [message],
            preloadedBytes: preloadedBytes,
            initialIndex: 0,
            title: message.senderName,
            effectiveDurationSeconds: effectiveSeconds,
            onTimerExpired: () {
              // ⏱️ Timer ran out (hit 0s)! Permanently consume!
              _ephemeralCachedBytes = null;
              DirectChatService.setEphemeralConsumed(widget.message.id);
              if (mounted) {
                setState(() {
                  _locallyConsumed = true;
                });
              }
              context.read<DirectChatProvider>().consumeEphemeralMessage(
                connectionId: widget.message.chatId,
                messageId: widget.message.id,
              );
            },
            onDismissEphemeral: () {
              if (!isTimed) {
                // 🔒 ONE VIEW: The moment user backs out / closes, permanently consume!
                _ephemeralCachedBytes = null;
                DirectChatService.setEphemeralConsumed(widget.message.id);
                if (mounted) {
                  setState(() {
                    _locallyConsumed = true;
                  });
                }
                context.read<DirectChatProvider>().consumeEphemeralMessage(
                  connectionId: widget.message.chatId,
                  messageId: widget.message.id,
                );
              } else {
                // ⏱️ TIMED VIEW (10s, 30s): User backed out while timer might still be running!
                final exp =
                    _activeTimerExpiresAt ??
                    DirectChatService.getEphemeralExpiry(
                      widget.message.id,
                      widget.message,
                    );
                if (exp != null) {
                  if (DateTime.now().isAfter(exp)) {
                    _ephemeralCachedBytes = null;
                    DirectChatService.setEphemeralConsumed(widget.message.id);
                    if (mounted) {
                      setState(() {
                        _locallyConsumed = true;
                      });
                    }
                    context.read<DirectChatProvider>().consumeEphemeralMessage(
                      connectionId: widget.message.chatId,
                      messageId: widget.message.id,
                    );
                  } else {
                    // Still has remaining seconds! Start bubble countdown timer so it updates live
                    if (mounted) {
                      _checkOrStartEphemeralLiveTimer(
                        exp,
                        widget.message.chatId,
                        widget.message.id,
                      );
                      setState(() {});
                    }
                  }
                }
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
            // Left Circle Icon (Fixed 36x36 with live countdown & loading)
            SizedBox(
              width: 36,
              height: 36,
              child: Stack(
                alignment: Alignment.center,
                fit: StackFit.expand,
                children: [
                  // 1. Background circle
                  Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isConsumed
                          ? Colors.grey.withValues(alpha: 0.14)
                          : (isMe
                                ? currentTheme.bubbleTextMe.withValues(
                                    alpha: 0.12,
                                  )
                                : currentTheme.accentColor.withValues(
                                    alpha: 0.14,
                                  )),
                      border: Border.all(
                        color: isConsumed
                            ? Colors.grey.withValues(alpha: 0.4)
                            : (isMe
                                  ? currentTheme.bubbleTextMe.withValues(
                                      alpha: 0.4,
                                    )
                                  : currentTheme.accentColor.withValues(
                                      alpha: 0.4,
                                    )),
                        width: 1.2,
                      ),
                    ),
                  ),

                  // 2. Active Countdown Progress Arc / Ring
                  if (!isConsumed &&
                      isTimed &&
                      remainingSeconds != null &&
                      remainingSeconds > 0 &&
                      duration > 0)
                    CircularProgressIndicator(
                      value: (remainingSeconds / duration).clamp(0.0, 1.0),
                      strokeWidth: 2.2,
                      backgroundColor: Colors.transparent,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        isMe
                            ? currentTheme.bubbleTextMe
                            : currentTheme.accentColor,
                      ),
                    ),

                  // 3. Loading Spinner when Sending or Preloading View Once
                  if (isSending || _isLoadingViewOnce)
                    CircularProgressIndicator(
                      strokeWidth: 2.2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        isMe
                            ? currentTheme.bubbleTextMe
                            : currentTheme.accentColor,
                      ),
                    ),

                  // 4. Center Label / Icon
                  Center(
                    child: (isSending || _isLoadingViewOnce)
                        ? const SizedBox.shrink()
                        : isConsumed
                        ? Icon(
                            isTimerExpired
                                ? Icons.timer_off_outlined
                                : Icons.check_circle_outline_rounded,
                            color: Colors.grey,
                            size: 19,
                          )
                        : Text(
                            (isTimed &&
                                    remainingSeconds != null &&
                                    remainingSeconds > 0)
                                ? "${remainingSeconds}s"
                                : (isTimed ? "${duration}s" : "1"),
                            style: TextStyle(
                              color: isMe
                                  ? currentTheme.bubbleTextMe
                                  : currentTheme.accentColor,
                              fontSize:
                                  (isTimed &&
                                      (remainingSeconds ?? duration) >= 10)
                                  ? 10.5
                                  : (isTimed ? 11.5 : 13.5),
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                            ),
                            textAlign: TextAlign.center,
                          ),
                  ),
                ],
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
    final hasCaption =
        message.text.isNotEmpty && !_isDefaultPhotoPlaceholder(message.text);

    final extra = message.extraData;

    // Dynamic natural aspect ratio (clamped to prevent awkward shapes)
    double? naturalRatio;
    if (extra != null) {
      final width = (extra['width'] is num)
          ? (extra['width'] as num).toDouble()
          : null;
      final height = (extra['height'] is num)
          ? (extra['height'] as num).toDouble()
          : null;
      if (width != null && height != null && width > 0 && height > 0) {
        naturalRatio = (width / height).clamp(0.68, 1.85);
      } else if (extra['aspectRatio'] is num) {
        naturalRatio = (extra['aspectRatio'] as num).toDouble().clamp(
          0.68,
          1.85,
        );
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
                      horizontal: 7,
                      vertical: 2.5,
                    ),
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
                    color: isMe
                        ? currentTheme.bubbleTextMe
                        : currentTheme.bubbleTextOther,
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
    BuildContext context,
    List<DirectChatMessageModel> items,
  ) {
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
                    horizontal: 7,
                    vertical: 2.5,
                  ),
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
                    color: isMe
                        ? currentTheme.bubbleTextMe
                        : currentTheme.bubbleTextOther,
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
    BuildContext context,
    List<DirectChatMessageModel> items,
  ) {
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
    BuildContext context,
    List<DirectChatMessageModel> items,
  ) {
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
    BuildContext context,
    List<DirectChatMessageModel> items,
  ) {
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
    BuildContext context,
    List<DirectChatMessageModel> items,
  ) {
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

  Widget _buildImageWidget(
    DirectChatMessageModel message, {
    double? height,
    BoxFit fit = BoxFit.cover,
  }) {
    String? localPath = message.localFilePath;
    bool hasLocal = localPath != null && File(localPath).existsSync();
    final hasCloud = message.mediaUrl != null && message.mediaUrl!.isNotEmpty;

    // Fast check: Check if media was already cached in app storage
    if (!hasLocal && hasCloud) {
      final ext = message.type == DirectMessageType.video ? '.mp4' : '.jpg';
      String deterministicName;
      try {
        final uri = Uri.parse(message.mediaUrl!);
        final segment = uri.pathSegments.isNotEmpty
            ? uri.pathSegments.last
            : '';
        if (segment.isNotEmpty && segment.length >= 6) {
          deterministicName = segment.endsWith(ext) ? segment : '$segment$ext';
        } else {
          deterministicName =
              "${message.type.name}_${message.mediaUrl.hashCode.abs()}$ext";
        }
      } catch (_) {
        deterministicName =
            "${message.type.name}_${message.mediaUrl.hashCode.abs()}$ext";
      }

      final fastPath = ChatLocalStorageService.getFastCachedFilePath(
        deterministicName,
        message.type,
      );
      if (fastPath != null) {
        localPath = fastPath;
        message.localFilePath = fastPath;
        hasLocal = true;
      }
    }

    final thumbBase64 = message.extraData?['thumb'] as String?;
    final hasThumb = thumbBase64 != null && thumbBase64.isNotEmpty;

    final isStk = message.isSticker;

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
        color: isStk ? Colors.transparent : Colors.black38,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.broken_image_rounded,
              color: isStk ? Colors.white38 : Colors.white54,
              size: 24,
            ),
            const SizedBox(height: 4),
            Text(
              isStk ? "Sticker unavailable" : "Media unavailable",
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ],
        ),
      );
    }

    final isAnimated =
        isStk ||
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
        cacheHeight: (isAnimated || height == null)
            ? null
            : (height * 1.5).toInt(),
        errorBuilder: (context, error, stackTrace) => Container(
          color: isStk ? Colors.transparent : const Color(0xFF1E293B),
          alignment: Alignment.center,
          height: height ?? 120,
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.perm_media_rounded, color: Colors.white54, size: 28),
              SizedBox(height: 4),
              Text(
                "Media Preview",
                style: TextStyle(color: Colors.white70, fontSize: 11),
              ),
            ],
          ),
        ),
      );
    } else if (message.mediaUrl?.startsWith('assets/') == true) {
      baseImage = Image.asset(
        message.mediaUrl!,
        fit: isStk ? BoxFit.contain : fit,
        width: isStk ? null : double.infinity,
        height: height,
        errorBuilder: (context, error, stackTrace) => Container(
          color: isStk ? Colors.transparent : const Color(0xFF1E293B),
          alignment: Alignment.center,
          height: height ?? 120,
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.broken_image_rounded, color: Colors.white54, size: 28),
              SizedBox(height: 4),
              Text(
                "Sticker not found",
                style: TextStyle(color: Colors.white70, fontSize: 11),
              ),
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
        memCacheHeight: (isAnimated || height == null)
            ? null
            : (height * 1.5).toInt(),
        maxWidthDiskCache: isAnimated ? null : 600,
        maxHeightDiskCache: isAnimated ? null : 600,
        httpHeaders: const {
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
          'Accept':
              'image/avif,image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8',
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
                  strokeWidth: 2,
                  color: Colors.white54,
                ),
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
            color: isStk ? Colors.transparent : const Color(0xFF1E293B),
            child: Center(
              child: Icon(
                isStk
                    ? Icons.sticky_note_2_rounded
                    : Icons.broken_image_rounded,
                color: Colors.white54,
              ),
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
          isStk ? Opacity(opacity: 0.85, child: baseImage) : baseImage,
          Positioned.fill(
            child: Container(
              color: isStk
                  ? Colors.transparent
                  : Colors.black.withValues(alpha: 0.35),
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
              color: isStk
                  ? Colors.transparent
                  : Colors.black.withValues(alpha: 0.45),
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
                      horizontal: 12,
                      vertical: 7,
                    ),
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
                        Icon(
                          Icons.refresh_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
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
    final hasCaption =
        message.text.isNotEmpty &&
        message.text != '🎥 Video' &&
        message.text != 'Video' &&
        !_isDefaultPhotoPlaceholder(message.text);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          children: [
            ChatInlineVideoPlayer(message: message, isMe: isMe),
            // Floating time badge over video if no caption
            if (!hasCaption)
              Positioned(
                bottom: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2.5,
                  ),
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
                    color: isMe
                        ? currentTheme.bubbleTextMe
                        : currentTheme.bubbleTextOther,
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
    final hasCaption =
        (explicitCaption != null && explicitCaption.trim().isNotEmpty) ||
        (message.text.isNotEmpty &&
            !message.text.startsWith('🎙️ Voice Message'));
    final captionText =
        (explicitCaption != null && explicitCaption.trim().isNotEmpty)
        ? explicitCaption.trim()
        : message.text.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        ChatVoicePlayerWidget(message: widget.message, isMe: widget.isMe),
        if (hasCaption)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
            child: Text(
              captionText,
              style: TextStyle(
                color: isMe
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.95),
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
          color: const Color(0xFFA855F7).withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Row(
            children: [
              Icon(Icons.live_tv_rounded, color: Color(0xFFA855F7), size: 18),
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
              fontSize: 14,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            onPressed: () {
              final auth = context.read<AuthProvider>();
              final wp = context.read<WatchPartyProvider>();
              wp.joinRoom(roomCode: roomCode, guestUser: auth.userModel);
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const WatchPartyRoomScreen()),
              );
            },
            icon: const Icon(Icons.play_arrow_rounded, size: 16),
            label: const Text(
              "Join Party",
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFA855F7),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
    final title =
        extra['title']?.toString() ??
        extra['linkTitle']?.toString() ??
        message.text.replaceFirst(RegExp(r'^[🔗🎬📁📺🖼️]\s*'), '');
    final url = extra['url']?.toString() ?? extra['linkUrl']?.toString() ?? '';
    final thumbnailUrl = extra['thumbnailUrl']?.toString() ?? '';
    final caption = extra['caption']?.toString() ?? '';
    final duration = extra['duration']?.toString() ?? '';
    final quality = extra['quality']?.toString() ?? '';
    final albumId = extra['albumId']?.toString() ?? '';
    final channelName = extra['channelName']?.toString() ?? '';
    final channelLogo = extra['channelLogo']?.toString() ?? '';
    final streamUrl = extra['streamUrl']?.toString() ?? '';
    final price = extra['price'] != null
        ? double.tryParse(extra['price'].toString())
        : null;
    final itemCount = extra['itemCount'] != null
        ? int.tryParse(extra['itemCount'].toString())
        : null;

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
    final rawTitle = title
        .replaceFirst(RegExp(r'^[🔗🎬📁📺🖼️]\s*'), '')
        .trim();
    final cleanTitle = rawTitle.isNotEmpty
        ? rawTitle
        : (isImage ? "Shared Photo" : "Shared Video");

    // Caption extraction (from extra or message text newline)
    String effectiveCaption = caption.trim();
    if (effectiveCaption.isEmpty && widget.message.text.contains('\n')) {
      effectiveCaption = widget.message.text
          .substring(widget.message.text.indexOf('\n') + 1)
          .trim();
    }

    final subtitle =
        extra['subtitle']?.toString() ?? extra['userName']?.toString() ?? '';
    final category =
        extra['category']?.toString().toUpperCase() ??
        (isImage ? 'PHOTO' : 'MOVIE');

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
    final bool hasValidDuration =
        duration.isNotEmpty &&
        duration != 'HD • 45 min left' &&
        duration.toLowerCase() != 'null' &&
        duration != '0:00';
    final cleanDuration = hasValidDuration ? duration.trim() : '';

    final rawStream = streamUrl.isNotEmpty
        ? streamUrl
        : (extra['extractedMp4Url']?.toString() ?? '');
    // Only treat as direct extracted stream if it's NOT an HTML webpage
    final bool isDirectMedia =
        rawStream.isNotEmpty &&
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
      userName:
          extra['userName']?.toString() ??
          (subtitle.isNotEmpty ? subtitle : 'CNEVOZ'),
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
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(16),
            ),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(16),
                ),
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
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(16),
                              ),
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
                                  isImage
                                      ? Icons.image_rounded
                                      : Icons.movie_filter_rounded,
                                  color: currentTheme.accentColor.withValues(
                                    alpha: 0.8,
                                  ),
                                  size: 42,
                                ),
                              ),
                            ),
                    ),

                    // Cinematic Top & Bottom Vignette Gradients
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(16),
                          ),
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
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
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
                                isImage
                                    ? Icons.image_rounded
                                    : Icons.movie_creation_rounded,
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
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2.5,
                            ),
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
                                color: effectiveQuality == '4K'
                                    ? Colors.black
                                    : Colors.white,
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
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2.5,
                        ),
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
                      color: isMe
                          ? currentTheme.bubbleTextMe
                          : currentTheme.bubbleTextOther,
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
                      color:
                          (isMe
                                  ? currentTheme.bubbleTextMe
                                  : currentTheme.bubbleTextOther)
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
                            : (extra['userName']?.toString() ??
                                  "Direct Stream"),
                        style: TextStyle(
                          color:
                              (isMe
                                      ? currentTheme.bubbleTextMe
                                      : currentTheme.bubbleTextOther)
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
                  color:
                      (isMe
                              ? currentTheme.bubbleTextMe
                              : currentTheme.bubbleTextOther)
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
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3.5,
                            ),
                            decoration: BoxDecoration(
                              color: currentTheme.accentColor.withValues(
                                alpha: 0.16,
                              ),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: currentTheme.accentColor.withValues(
                                  alpha: 0.35,
                                ),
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
                                    color: isMe
                                        ? currentTheme.bubbleTextMe
                                        : currentTheme.bubbleTextOther,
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
                            DirectMediaShareSheet.showForLink(
                              context,
                              linkModel,
                            );
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color:
                                  (isMe
                                          ? currentTheme.bubbleTextMe
                                          : currentTheme.bubbleTextOther)
                                      .withValues(alpha: 0.08),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.share_outlined,
                              size: 13,
                              color:
                                  (isMe
                                          ? currentTheme.bubbleTextMe
                                          : currentTheme.bubbleTextOther)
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
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFA855F7).withValues(alpha: 0.4),
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () {
                final albumProvider = context.read<AlbumProvider>();
                AlbumModel? foundAlbum;
                for (final a in [
                  ...albumProvider.userAlbums,
                  ...albumProvider.publicAlbums,
                  ...albumProvider.purchasedAlbums,
                ]) {
                  if (a.id == albumId) {
                    foundAlbum = a;
                    break;
                  }
                }

                final album =
                    foundAlbum ??
                    AlbumModel(
                      id: albumId.isNotEmpty
                          ? albumId
                          : 'album_${widget.message.id}',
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
                      videoCount:
                          itemCount ??
                          (int.tryParse(
                                extra['videoCount']?.toString() ?? '0',
                              ) ??
                              0),
                      photoCount:
                          int.tryParse(
                            extra['photoCount']?.toString() ?? '0',
                          ) ??
                          0,
                      subAlbumCount:
                          int.tryParse(
                            extra['subAlbumCount']?.toString() ?? '0',
                          ) ??
                          0,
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
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(
                                    0xFFA855F7,
                                  ).withValues(alpha: 0.3),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color: const Color(0xFFA855F7),
                                    width: 0.8,
                                  ),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.folder_special_rounded,
                                      color: Color(0xFFA855F7),
                                      size: 10,
                                    ),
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
                                  price > 0
                                      ? "₹${price.toStringAsFixed(0)}"
                                      : "FREE",
                                  style: TextStyle(
                                    color: price > 0
                                        ? const Color(0xFF22C55E)
                                        : Colors.amber,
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
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.arrow_forward_ios_rounded,
                      color: Colors.white38,
                      size: 14,
                    ),
                  ],
                ),
              ),
            ),
            if (caption.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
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
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFFF334B).withValues(alpha: 0.4),
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () async {
                final canPlay =
                    await PluginPlaybackHelper.checkAndPromptPluginInstallation(
                      context,
                      PluginService.livetvOfficialPlugin,
                    );
                if (!canPlay || !context.mounted) return;

                final channel = ChannelModel(
                  name: channelName,
                  logoUrl: logoUrl,
                  streamUrl: streamUrl,
                  country: extra['country']?.toString() ?? 'IN',
                  groupTitle:
                      extra['groupTitle']?.toString() ??
                      extra['category']?.toString() ??
                      'Live',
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
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFF334B),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.circle,
                                      color: Colors.white,
                                      size: 6,
                                    ),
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
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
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
                            style: TextStyle(
                              color: Colors.white60,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.play_circle_fill_rounded,
                      color: Color(0xFFFF334B),
                      size: 28,
                    ),
                  ],
                ),
              ),
            ),
            if (caption.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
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
    final isVideo =
        (extra['callType']?.toString() == 'video') ||
        message.text.toLowerCase().contains('video');
    final callStatus = extra['callStatus']?.toString().toLowerCase() ?? '';
    final durationSec =
        int.tryParse(extra['durationSeconds']?.toString() ?? '0') ?? 0;
    final timeStr = formatTime(message.timestamp);

    final isMissed =
        callStatus == 'missed' || (callStatus == 'unanswered' && !isMe);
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
                color: isMissed || isDeclined
                    ? const Color(0xFFFF5252)
                    : Colors.white,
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
                    color: isMe
                        ? currentTheme.bubbleTextMe
                        : currentTheme.bubbleTextOther,
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Icon(arrowIcon, color: arrowColor, size: 13.5),
                    const SizedBox(width: 4),
                    Text(
                      statusLabel,
                      style: TextStyle(
                        color: isMissed || isDeclined
                            ? const Color(0xFFFF5252)
                            : (isMe
                                  ? currentTheme.bubbleTextMe.withValues(
                                      alpha: 0.8,
                                    )
                                  : currentTheme.bubbleTextOther.withValues(
                                      alpha: 0.75,
                                    )),
                        fontSize: 12,
                        fontWeight: isMissed || isDeclined
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      timeStr,
                      style: TextStyle(
                        color: isMe
                            ? currentTheme.bubbleTextMe.withValues(alpha: 0.7)
                            : currentTheme.bubbleTextOther.withValues(
                                alpha: 0.65,
                              ),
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
                    callType: isVideo
                        ? DirectCallType.video
                        : DirectCallType.audio,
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

  /// 📍 Interactive Location Message Card (WhatsApp / Telegram Style)
  Widget _buildLocationContent(BuildContext context, String timeStr) {
    final message = widget.message;
    final isMe = widget.isMe;
    final currentTheme = _effectiveTheme;
    final extra = message.extraData ?? {};

    final double? latitude = (extra['latitude'] is num)
        ? (extra['latitude'] as num).toDouble()
        : double.tryParse(extra['latitude']?.toString() ?? '');
    final double? longitude = (extra['longitude'] is num)
        ? (extra['longitude'] as num).toDouble()
        : double.tryParse(extra['longitude']?.toString() ?? '');

    var locationName =
        extra['locationName']?.toString() ??
        (message.text.contains('-')
            ? message.text.split('-').first.replaceAll('📍', '').trim()
            : 'Shared Location');
    var address =
        extra['address']?.toString() ??
        (message.text.contains('-')
            ? message.text.split('-').sublist(1).join('-').trim()
            : message.text.replaceAll('📍', '').trim());

    // Sanitize Google Plus Codes (e.g. "8P2X+M34") so user sees a clean place name
    if (locationName.contains('+') || locationName == 'Current Location') {
      final cleanParts = address
          .split(',')
          .map((s) => s.trim())
          .where((s) => !s.contains('+') && s.isNotEmpty)
          .toList();
      if (cleanParts.isNotEmpty) {
        locationName = cleanParts.first;
      }
    }
    if (address.contains('+')) {
      address = address.replaceFirst(RegExp(r'^[A-Z0-9\+]{4,10},\s*'), '');
    }

    final mapsUrl = (extra['mapsUrl']?.toString().isNotEmpty == true)
        ? extra['mapsUrl'].toString()
        : (latitude != null && longitude != null
              ? 'https://www.google.com/maps/search/?api=1&query=$latitude,$longitude'
              : '');

    final textColor = isMe
        ? currentTheme.bubbleTextMe
        : currentTheme.bubbleTextOther;
    final subTextColor = textColor.withValues(alpha: 0.72);

    return InkWell(
      onTap: () async {
        if (mapsUrl.isEmpty) return;
        HapticFeedback.lightImpact();
        try {
          final uri = Uri.parse(mapsUrl);
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        } catch (e) {
          debugPrint("Error opening maps: $e");
        }
      },
      child: Container(
        constraints: const BoxConstraints(minWidth: 240, maxWidth: 285),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // 1. Full-Bleed Map Header with Radar & Realistic Stylized Grid
            SizedBox(
              height: 128,
              width: double.infinity,
              child: Stack(
                children: [
                  // Gradient Base
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            currentTheme.accentColor.withValues(
                              alpha: isMe ? 0.38 : 0.28,
                            ),
                            currentTheme.accentColor.withValues(alpha: 0.12),
                            Colors.black.withValues(alpha: 0.25),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                    ),
                  ),
                  // Stylized Map Canvas (Roads, grid, intersections)
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _MapGridPainter(
                        lineColor: Colors.white.withValues(alpha: 0.10),
                      ),
                    ),
                  ),
                  // Centered Radar Rings & Vibrant Pin
                  Center(
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        // Soft Radar Outer Ripple
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(
                              0xFFEF4444,
                            ).withValues(alpha: 0.15),
                            border: Border.all(
                              color: const Color(
                                0xFFEF4444,
                              ).withValues(alpha: 0.30),
                              width: 1.5,
                            ),
                          ),
                        ),
                        // Inner Pin
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              colors: [Color(0xFFFF4D4D), Color(0xFFDC2626)],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(
                                  0xFFEF4444,
                                ).withValues(alpha: 0.55),
                                blurRadius: 16,
                                spreadRadius: 3,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.location_on_rounded,
                            color: Colors.white,
                            size: 25,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Top-Right "Google Maps" Badge
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.18),
                          width: 0.8,
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.map_rounded,
                            size: 11,
                            color: Colors.white,
                          ),
                          SizedBox(width: 4),
                          Text(
                            "Google Maps",
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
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

            // 2. Location Info & Action Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title Row
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: currentTheme.accentColor.withValues(
                            alpha: 0.15,
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.place_rounded,
                          size: 14,
                          color: currentTheme.accentColor,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          locationName.isNotEmpty
                              ? locationName
                              : "Shared Location",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.1,
                            color: textColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (address.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      address,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: subTextColor,
                        height: 1.3,
                      ),
                    ),
                  ],
                  if (latitude != null && longitude != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      "${latitude.toStringAsFixed(4)}, ${longitude.toStringAsFixed(4)}",
                      style: TextStyle(
                        fontSize: 10.5,
                        fontFamily: 'monospace',
                        color: subTextColor.withValues(alpha: 0.65),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),

                  // "Tap to view on Maps" Button
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 6.5),
                    decoration: BoxDecoration(
                      color: currentTheme.accentColor.withValues(
                        alpha: isMe ? 0.22 : 0.14,
                      ),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: currentTheme.accentColor.withValues(alpha: 0.3),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.directions_rounded,
                          size: 14,
                          color: currentTheme.accentColor,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          "Tap to view on Maps",
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: currentTheme.accentColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),

                  // SINGLE Bottom Timestamp & Delivery Status Ticks (No duplicate)
                  Align(
                    alignment: Alignment.bottomRight,
                    child: _buildTimestampAndStatus(isMe, timeStr),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 🚫 WhatsApp Style Deleted Message Content
  Widget _buildDeletedMessageContent(bool isMe, String timeStr) {
    final currentTheme = _effectiveTheme;
    final deletedText = isMe
        ? "You deleted this message"
        : "This message was deleted";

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
    _springAnim =
        Tween<double>(begin: 0.0, end: 0.0).animate(
          CurvedAnimation(
            parent: _springController,
            curve: Curves.easeOutCubic,
          ),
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
        clamped =
            _triggerThresholdRight +
            (excess * 0.35).clamp(
              0.0,
              _maxAllowedDragRight - _triggerThresholdRight,
            );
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
        clamped =
            _triggerThresholdLeft +
            (excess * 0.35).clamp(
              _maxAllowedDragLeft - _triggerThresholdLeft,
              0.0,
            );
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

    final progressRight = (_dragOffset / _triggerThresholdRight).clamp(
      0.0,
      1.0,
    );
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
                                color: AppColors.primaryLight.withValues(
                                  alpha: 0.5,
                                ),
                                blurRadius: 12,
                                spreadRadius: 2,
                              ),
                            ]
                          : null,
                    ),
                    child: Icon(
                      Icons.reply_rounded,
                      size: 20,
                      color: isTriggeredRight
                          ? Colors.black
                          : AppColors.primaryLight,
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
                                color: const Color(
                                  0xFF38BDF8,
                                ).withValues(alpha: 0.5),
                                blurRadius: 12,
                                spreadRadius: 2,
                              ),
                            ]
                          : null,
                    ),
                    child: Icon(
                      Icons.info_outline_rounded,
                      size: 20,
                      color: isTriggeredLeft
                          ? Colors.black
                          : const Color(0xFF38BDF8),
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

class _MapGridPainter extends CustomPainter {
  final Color lineColor;
  const _MapGridPainter({required this.lineColor});

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = lineColor
      ..strokeWidth = 1.0;

    const step = 22.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Stylized arterial & secondary roads
    final roadPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round;

    final roadPaintSecondary = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      Offset(0, size.height * 0.72),
      Offset(size.width, size.height * 0.28),
      roadPaint,
    );

    canvas.drawLine(
      Offset(size.width * 0.28, 0),
      Offset(size.width * 0.72, size.height),
      roadPaintSecondary,
    );
  }

  @override
  bool shouldRepaint(covariant _MapGridPainter oldDelegate) => false;
}

class _InteractiveAnimatedEmoji extends StatefulWidget {
  final String assetPath;
  final String fallbackText;

  const _InteractiveAnimatedEmoji({
    required this.assetPath,
    required this.fallbackText,
  });

  @override
  State<_InteractiveAnimatedEmoji> createState() =>
      _InteractiveAnimatedEmojiState();
}

class _InteractiveAnimatedEmojiState extends State<_InteractiveAnimatedEmoji>
    with TickerProviderStateMixin {
  late AnimationController _entranceController;
  late Animation<double> _entranceScale;
  late Animation<double> _entranceFade;

  late AnimationController _bounceController;
  late Animation<double> _bounceScale;

  @override
  void initState() {
    super.initState();
    // 🌟 1. Telegram Pop-in Entrance Transition when sent or received
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _entranceScale = Tween<double>(begin: 0.2, end: 1.0).animate(
      CurvedAnimation(parent: _entranceController, curve: Curves.elasticOut),
    );
    _entranceFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _entranceController, curve: Curves.easeIn),
    );
    _entranceController.forward();

    // 🌟 2. Interactive Tap Bounce Transition
    _bounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _bounceScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: 1.25,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.25,
          end: 0.95,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 30,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 0.95,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.bounceOut)),
        weight: 25,
      ),
    ]).animate(_bounceController);
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _bounceController.dispose();
    super.dispose();
  }

  void _onTap() {
    HapticFeedback.lightImpact();
    _bounceController.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _onTap,
      behavior: HitTestBehavior.opaque,
      child: FadeTransition(
        opacity: _entranceFade,
        child: ScaleTransition(
          scale: _entranceScale,
          child: ScaleTransition(
            scale: _bounceScale,
            child: widget.assetPath.startsWith('assets/')
                ? Image.asset(
                    widget.assetPath,
                    fit: BoxFit.contain,
                    width: 125,
                    height: 125,
                    errorBuilder: (context, error, stackTrace) => Text(
                      widget.fallbackText,
                      style: const TextStyle(fontSize: 48),
                    ),
                  )
                : CachedNetworkImage(
                    imageUrl: widget.assetPath,
                    fit: BoxFit.contain,
                    width: 125,
                    height: 125,
                    placeholder: (context, url) => Center(
                      child: Text(
                        widget.fallbackText,
                        style: const TextStyle(fontSize: 48),
                      ),
                    ),
                    errorWidget: (context, url, error) => Text(
                      widget.fallbackText,
                      style: const TextStyle(fontSize: 48),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

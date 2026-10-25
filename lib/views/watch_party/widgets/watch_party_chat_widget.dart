import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../../models/watch_party_message_model.dart';
import '../../../providers/watch_party_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../utils/constants.dart';

class WatchPartyChatWidget extends StatefulWidget {
  final WatchPartyProvider provider;
  final VoidCallback? onClose;

  const WatchPartyChatWidget({
    super.key,
    required this.provider,
    this.onClose,
  });

  @override
  State<WatchPartyChatWidget> createState() => _WatchPartyChatWidgetState();
}

class _WatchPartyChatWidgetState extends State<WatchPartyChatWidget> with SingleTickerProviderStateMixin {
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  late AnimationController _pulseController;

  final List<String> _quickEmojis = ['😂', '🔥', '❤️', '🍿', '👏', '😱', '🎉'];

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _scrollToBottom();
  }

  @override
  void didUpdateWidget(WatchPartyChatWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.provider.messages.length != oldWidget.provider.messages.length) {
      _scrollToBottom();
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _textController.dispose();
    _scrollController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  bool _isSending = false;

  void _handleSend() {
    final text = _textController.text.trim();
    if (text.isEmpty || _isSending) return;
    _isSending = true;
    _textController.clear();
    widget.provider.sendChatMessage(text);
    _scrollToBottom();
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) _isSending = false;
    });
  }

  String _formatTime(DateTime time) {
    return DateFormat('hh:mm a').format(time);
  }

  @override
  Widget build(BuildContext context) {
    final messages = widget.provider.messages;
    final currentUserId = widget.provider.currentUser?.uid ?? '';
    final hostId = widget.provider.currentRoom?.hostId ?? '';
    final isTalking = widget.provider.isPushToTalkTalking;

    return LayoutBuilder(
      builder: (context, constraints) {
        final double maxH = constraints.maxHeight;
        final bool isCompact = maxH < 240;
        final bool isUltraCompact = maxH < 140;

        return Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.glassBorder),
            boxShadow: [
              BoxShadow(
                color: ThemeProvider.isCurrentLight
                    ? Colors.black.withValues(alpha: 0.05)
                    : Colors.black.withValues(alpha: 0.35),
                blurRadius: 18,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              // 1. Single Clean Header Row
              if (!isUltraCompact)
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: isCompact ? 6 : 9,
                  ),
                  decoration: BoxDecoration(
                    color: ThemeProvider.isCurrentLight
                        ? const Color(0xFFF8FAFC)
                        : Colors.black.withValues(alpha: 0.25),
                    border: Border(bottom: BorderSide(color: AppColors.glassBorder)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.chat_bubble_rounded,
                          size: 13,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Party Chat',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.glassBorder, width: 0.6),
                        ),
                        child: Text(
                          '${messages.where((m) => m.type == MessageType.chat).length}',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const Spacer(),

                      // Close (X) button if inside fullscreen / overlay
                      if (widget.onClose != null)
                        InkWell(
                          onTap: widget.onClose,
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceLight,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.close_rounded, color: AppColors.textSecondary, size: 15),
                          ),
                        ),
                    ],
                  ),
                ),

              // 2. Messages List
              Expanded(
                child: messages.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.1),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.forum_outlined,
                                size: 26,
                                color: AppColors.primary.withValues(alpha: 0.7),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'No messages yet. Say hi! 👋',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        itemCount: messages.length,
                        itemBuilder: (context, index) {
                          final msg = messages[index];
                          if (msg.type == MessageType.system) {
                            return _buildSystemMessage(msg);
                          }
                          final isMe = msg.senderId == currentUserId;
                          final isSenderHost = msg.senderId == hostId;

                          return _buildMessageItem(msg, isMe: isMe, isHost: isSenderHost);
                        },
                      ),
              ),

              // 3. Quick Emoji Reactions
              if (!isCompact)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _quickEmojis.map((emoji) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: InkWell(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              widget.provider.sendEmojiReaction(emoji);
                            },
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceLight,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: AppColors.glassBorder),
                              ),
                              child: Text(emoji, style: const TextStyle(fontSize: 15)),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),

              // 4. Input Row + Push-to-Talk Mic
              Padding(
                padding: EdgeInsets.fromLTRB(10, 3, 10, isCompact ? 6 : 8),
                child: Row(
                  children: [
                    // Text Input
                    Expanded(
                      child: Container(
                        height: 38,
                        decoration: BoxDecoration(
                          color: ThemeProvider.isCurrentLight
                              ? const Color(0xFFF1F5F9)
                              : Colors.black.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isTalking ? AppColors.success : AppColors.glassBorder,
                            width: isTalking ? 1.5 : 0.8,
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: isTalking
                            ? Row(
                                children: [
                                  AnimatedBuilder(
                                    animation: _pulseController,
                                    builder: (context, child) {
                                      return Container(
                                        width: 8,
                                        height: 8,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Colors.redAccent.withValues(alpha: 0.4 + (_pulseController.value * 0.6)),
                                        ),
                                      );
                                    },
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    "🎙️ Transmitting voice...",
                                    style: TextStyle(color: AppColors.success, fontSize: 12, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              )
                            : TextField(
                                focusNode: _focusNode,
                                controller: _textController,
                                style: TextStyle(color: AppColors.textPrimary, fontSize: 12.5),
                                decoration: InputDecoration(
                                  hintText: 'Type a message...',
                                  hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(vertical: 9),
                                ),
                                onSubmitted: (_) => _handleSend(),
                              ),
                      ),
                    ),
                    const SizedBox(width: 6),

                    // Mic Push-To-Talk Button (Hold to Speak)
                    GestureDetector(
                      onTapDown: (_) {
                        HapticFeedback.heavyImpact();
                        widget.provider.setPushToTalkActive(true);
                      },
                      onTapUp: (_) {
                        HapticFeedback.lightImpact();
                        widget.provider.setPushToTalkActive(false);
                      },
                      onTapCancel: () {
                        widget.provider.setPushToTalkActive(false);
                      },
                      onLongPressStart: (_) {
                        HapticFeedback.heavyImpact();
                        widget.provider.setPushToTalkActive(true);
                      },
                      onLongPressEnd: (_) {
                        HapticFeedback.lightImpact();
                        widget.provider.setPushToTalkActive(false);
                      },
                      onLongPressCancel: () {
                        widget.provider.setPushToTalkActive(false);
                      },
                      child: AnimatedBuilder(
                        animation: _pulseController,
                        builder: (context, child) {
                          final isMicActive = !widget.provider.isAudioMuted || isTalking;
                          return Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: isMicActive
                                  ? const LinearGradient(colors: [Color(0xFF10B981), Color(0xFF059669)])
                                  : null,
                              color: isMicActive ? null : AppColors.surfaceLight,
                              border: Border.all(
                                color: isMicActive ? AppColors.success : AppColors.glassBorder,
                                width: isMicActive ? 2 : 0.8,
                              ),
                              boxShadow: isMicActive
                                  ? [
                                      BoxShadow(
                                        color: AppColors.success.withValues(alpha: 0.4 + (_pulseController.value * 0.4)),
                                        blurRadius: 10,
                                        spreadRadius: 1.5,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Icon(
                              isMicActive ? Icons.mic_rounded : Icons.mic_off_rounded,
                              color: isMicActive ? Colors.white : AppColors.textSecondary,
                              size: 17,
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 6),

                    // Send Message Button
                    InkWell(
                      onTap: _handleSend,
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: AppColors.primaryGradient,
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.35),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Icon(Icons.send_rounded, color: Colors.white, size: 16),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSystemMessage(WatchPartyMessageModel msg) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
        decoration: BoxDecoration(
          color: AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.glassBorder),
        ),
        child: Text(
          msg.text,
          style: TextStyle(
            color: ThemeProvider.isCurrentLight ? const Color(0xFFD97706) : Colors.amberAccent,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
          ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Widget _buildMessageItem(
    WatchPartyMessageModel msg, {
    required bool isMe,
    required bool isHost,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Profile Avatar for other users
          if (!isMe) ...[
            CircleAvatar(
              radius: 13,
              backgroundColor: isHost ? const Color(0xFFF59E0B) : AppColors.primary,
              backgroundImage: msg.senderPhoto.isNotEmpty ? NetworkImage(msg.senderPhoto) : null,
              child: msg.senderPhoto.isEmpty
                  ? Text(
                      msg.senderName.isNotEmpty ? msg.senderName[0].toUpperCase() : 'U',
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                    )
                  : null,
            ),
            const SizedBox(width: 7),
          ],

          // Message Bubble
          Flexible(
            child: Column(
              crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                // Sender Name & Role Header
                Padding(
                  padding: const EdgeInsets.only(bottom: 2, left: 2, right: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        isMe ? 'You' : msg.senderName,
                        style: TextStyle(
                          color: isMe
                              ? AppColors.primary
                              : (isHost
                                  ? (ThemeProvider.isCurrentLight ? const Color(0xFFD97706) : const Color(0xFFFBBF24))
                                  : AppColors.textPrimary),
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (isHost) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF59E0B).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            "👑 Host",
                            style: TextStyle(
                              color: ThemeProvider.isCurrentLight ? const Color(0xFFB45309) : const Color(0xFFFBBF24),
                              fontSize: 8,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 5),
                      Text(
                        _formatTime(msg.timestamp),
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 9,
                        ),
                      ),
                    ],
                  ),
                ),

                // Message Bubble
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  decoration: BoxDecoration(
                    gradient: isMe
                        ? AppColors.primaryGradient
                        : null,
                    color: isMe
                        ? null
                        : (ThemeProvider.isCurrentLight
                            ? const Color(0xFFF1F5F9)
                            : Colors.white.withValues(alpha: 0.08)),
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(14),
                      topRight: const Radius.circular(14),
                      bottomLeft: Radius.circular(isMe ? 14 : 2),
                      bottomRight: Radius.circular(isMe ? 2 : 14),
                    ),
                    border: Border.all(
                      color: isMe
                          ? Colors.transparent
                          : AppColors.glassBorder,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: isMe
                            ? AppColors.primary.withValues(alpha: 0.2)
                            : (ThemeProvider.isCurrentLight ? Colors.black.withValues(alpha: 0.03) : Colors.transparent),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Text(
                    msg.text,
                    style: TextStyle(
                      color: isMe ? Colors.white : AppColors.textPrimary,
                      fontSize: 12.5,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Profile Avatar for Me (Current User)
          if (isMe) ...[
            const SizedBox(width: 7),
            CircleAvatar(
              radius: 13,
              backgroundColor: AppColors.primary,
              backgroundImage: msg.senderPhoto.isNotEmpty ? NetworkImage(msg.senderPhoto) : null,
              child: msg.senderPhoto.isEmpty
                  ? Text(
                      msg.senderName.isNotEmpty ? msg.senderName[0].toUpperCase() : 'Y',
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                    )
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}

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

class _WatchPartyChatWidgetState extends State<WatchPartyChatWidget>
    with SingleTickerProviderStateMixin {
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  late AnimationController _pulseController;
  bool _hasText = false;
  bool _isSending = false;

  final List<String> _quickEmojis = ['😂', '🔥', '❤️', '🍿', '👏', '😱', '🎉', '🥳'];

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );

    _textController.addListener(_onTextChanged);
    _focusNode.addListener(_onFocusChanged);
    _scrollToBottom();
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  void _onTextChanged() {
    final hasContent = _textController.text.trim().isNotEmpty;
    if (_hasText != hasContent) {
      setState(() {
        _hasText = hasContent;
      });
    }
  }

  @override
  void didUpdateWidget(WatchPartyChatWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.provider.messages.length != oldWidget.provider.messages.length) {
      _scrollToBottom();
    }
    // Only animate pulse ticker when talking to conserve CPU & battery!
    if (widget.provider.isPushToTalkTalking) {
      if (!_pulseController.isAnimating) {
        _pulseController.repeat(reverse: true);
      }
    } else {
      if (_pulseController.isAnimating) {
        _pulseController.stop();
        _pulseController.reset();
      }
    }
  }

  @override
  void dispose() {
    _textController.removeListener(_onTextChanged);
    _focusNode.removeListener(_onFocusChanged);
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
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _handleSend() {
    final text = _textController.text.trim();
    if (text.isEmpty || _isSending) return;
    _isSending = true;
    _textController.clear();
    widget.provider.sendChatMessage(text);
    _scrollToBottom();
    Future.delayed(const Duration(milliseconds: 200), () {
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
        final bool isCompact = maxH < 260;
        final bool isUltraCompact = maxH < 150;

        return Container(
          decoration: BoxDecoration(
            color: ThemeProvider.isCurrentLight
                ? const Color(0xFFFFFFFF)
                : const Color(0xFF0F121C),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: ThemeProvider.isCurrentLight
                  ? Colors.black.withValues(alpha: 0.08)
                  : Colors.white.withValues(alpha: 0.09),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: ThemeProvider.isCurrentLight
                    ? Colors.black.withValues(alpha: 0.04)
                    : Colors.black.withValues(alpha: 0.4),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              // 1. Structured Modern Header
              if (!isUltraCompact)
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: isCompact ? 7 : 10,
                  ),
                  decoration: BoxDecoration(
                    color: ThemeProvider.isCurrentLight
                        ? const Color(0xFFF8FAFC)
                        : const Color(0xFF151824),
                    border: Border(
                      bottom: BorderSide(
                        color: ThemeProvider.isCurrentLight
                            ? Colors.black.withValues(alpha: 0.06)
                            : Colors.white.withValues(alpha: 0.06),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(5.5),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.forum_rounded,
                          size: 14,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Party Chat',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: ThemeProvider.isCurrentLight
                              ? const Color(0xFFE2E8F0)
                              : Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${messages.where((m) => m.type == MessageType.chat).length}',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const Spacer(),

                      // Close button if inside overlay / fullscreen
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
                            child: Icon(Icons.close_rounded, color: AppColors.textSecondary, size: 16),
                          ),
                        ),
                    ],
                  ),
                ),

              // 2. High-Performance Messages List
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
                                Icons.chat_bubble_outline_rounded,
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
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        itemCount: messages.length,
                        itemBuilder: (context, index) {
                          final msg = messages[index];
                          if (msg.type == MessageType.system) {
                            return _buildSystemMessage(msg);
                          }
                          final isMe = msg.senderId == currentUserId;
                          final isSenderHost = msg.senderId == hostId;

                          // Check if previous message is from same sender within 2 min
                          bool isFirstInGroup = true;
                          if (index > 0) {
                            final prevMsg = messages[index - 1];
                            if (prevMsg.type == MessageType.chat &&
                                prevMsg.senderId == msg.senderId &&
                                msg.timestamp.difference(prevMsg.timestamp).inMinutes.abs() < 2) {
                              isFirstInGroup = false;
                            }
                          }

                          return _buildMessageItem(
                            msg,
                            isMe: isMe,
                            isHost: isSenderHost,
                            isFirstInGroup: isFirstInGroup,
                            maxWidth: constraints.maxWidth,
                          );
                        },
                      ),
              ),

              // 3. Modern Systematic Bottom Action Area
              Container(
                decoration: BoxDecoration(
                  color: ThemeProvider.isCurrentLight
                      ? const Color(0xFFF8FAFC)
                      : const Color(0xFF131622),
                  border: Border(
                    top: BorderSide(
                      color: ThemeProvider.isCurrentLight
                          ? Colors.black.withValues(alpha: 0.05)
                          : Colors.white.withValues(alpha: 0.06),
                      width: 1,
                    ),
                  ),
                ),
                padding: EdgeInsets.fromLTRB(
                  10,
                  isCompact ? 4 : 6,
                  10,
                  isCompact ? 6 : 10,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Quick Emoji Reactions Bar
                    if (!isCompact)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          child: Row(
                            children: _quickEmojis.map((emoji) {
                              return Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: InkWell(
                                  onTap: () {
                                    HapticFeedback.lightImpact();
                                    widget.provider.sendEmojiReaction(emoji);
                                  },
                                  borderRadius: BorderRadius.circular(16),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 9, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: ThemeProvider.isCurrentLight
                                          ? const Color(0xFFEDF2F7)
                                          : const Color(0xFF1A1D2B),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: ThemeProvider.isCurrentLight
                                            ? Colors.black.withValues(alpha: 0.05)
                                            : Colors.white.withValues(alpha: 0.07),
                                      ),
                                    ),
                                    child: Text(
                                      emoji,
                                      style: const TextStyle(fontSize: 15),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),

                    // Modern Structured Input Box + Morphing Mic/Send Action Button
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // Typing Box Container
                        Expanded(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            height: 44,
                            decoration: BoxDecoration(
                              color: isTalking
                                  ? AppColors.success.withValues(alpha: 0.12)
                                  : (ThemeProvider.isCurrentLight
                                      ? const Color(0xFFFFFFFF)
                                      : const Color(0xFF181C2A)),
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: isTalking
                                    ? AppColors.success
                                    : (_focusNode.hasFocus
                                        ? AppColors.primary.withValues(alpha: 0.6)
                                        : (ThemeProvider.isCurrentLight
                                            ? Colors.black.withValues(alpha: 0.09)
                                            : Colors.white.withValues(alpha: 0.1))),
                                width: (isTalking || _focusNode.hasFocus) ? 1.4 : 1.0,
                              ),
                              boxShadow: [
                                if (isTalking)
                                  BoxShadow(
                                    color: AppColors.success.withValues(alpha: 0.25),
                                    blurRadius: 8,
                                    spreadRadius: 1,
                                  )
                                else if (_focusNode.hasFocus)
                                  BoxShadow(
                                    color: AppColors.primary.withValues(alpha: 0.15),
                                    blurRadius: 6,
                                  ),
                              ],
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            alignment: Alignment.centerLeft,
                            child: isTalking
                                ? Row(
                                    children: [
                                      AnimatedBuilder(
                                        animation: _pulseController,
                                        builder: (context, child) {
                                          return Container(
                                            width: 9,
                                            height: 9,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: AppColors.success.withValues(
                                                alpha: 0.4 +
                                                    (_pulseController.value * 0.6),
                                              ),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: AppColors.success
                                                      .withValues(alpha: 0.5),
                                                  blurRadius: 6,
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                      ),
                                      const SizedBox(width: 9),
                                      Expanded(
                                        child: Text(
                                          "Transmitting voice • Release to mute",
                                          style: TextStyle(
                                            color: AppColors.success,
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  )
                                : Row(
                                    children: [
                                      Icon(
                                        Icons.chat_bubble_outline_rounded,
                                        size: 16,
                                        color: _focusNode.hasFocus
                                            ? AppColors.primary
                                            : AppColors.textMuted,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: TextField(
                                          focusNode: _focusNode,
                                          controller: _textController,
                                          style: TextStyle(
                                            color: AppColors.textPrimary,
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                          textInputAction: TextInputAction.send,
                                          decoration: InputDecoration(
                                            hintText: 'Type a message...',
                                            hintStyle: TextStyle(
                                              color: AppColors.textMuted,
                                              fontSize: 12.5,
                                            ),
                                            border: InputBorder.none,
                                            isDense: true,
                                            contentPadding:
                                                const EdgeInsets.symmetric(
                                                    vertical: 10),
                                          ),
                                          onSubmitted: (_) => _handleSend(),
                                        ),
                                      ),
                                      if (_hasText)
                                        GestureDetector(
                                          onTap: () {
                                            _textController.clear();
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.only(
                                                left: 4, right: 2),
                                            child: Icon(
                                              Icons.close_rounded,
                                              size: 17,
                                              color: AppColors.textMuted,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                          ),
                        ),
                        const SizedBox(width: 8),

                        // Action Button (Mic converts to Send on typing at the same position)
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          switchInCurve: Curves.easeOutBack,
                          switchOutCurve: Curves.easeIn,
                          transitionBuilder: (child, animation) {
                            return ScaleTransition(
                              scale: animation,
                              child: FadeTransition(
                                opacity: animation,
                                child: child,
                              ),
                            );
                          },
                          child: _hasText
                              ? _buildSendButton()
                              : _buildMicButton(isTalking: isTalking),
                        ),
                      ],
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

  Widget _buildMicButton({required bool isTalking}) {
    return Listener(
      key: const ValueKey('mic_action_button'),
      onPointerDown: (_) {
        HapticFeedback.mediumImpact();
        widget.provider.setPushToTalkActive(true);
      },
      onPointerUp: (_) {
        HapticFeedback.lightImpact();
        widget.provider.setPushToTalkActive(false);
      },
      onPointerCancel: (_) {
        widget.provider.setPushToTalkActive(false);
      },
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("🎙️ Hold to talk (Press & hold to speak)"),
              duration: Duration(milliseconds: 1400),
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: isTalking
                ? const LinearGradient(
                    colors: [Color(0xFF10B981), Color(0xFF059669)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            color: isTalking
                ? null
                : (ThemeProvider.isCurrentLight
                    ? const Color(0xFFF1F5F9)
                    : const Color(0xFF1E2235)),
            border: Border.all(
              color: isTalking
                  ? AppColors.success
                  : (ThemeProvider.isCurrentLight
                      ? Colors.black.withValues(alpha: 0.08)
                      : Colors.white.withValues(alpha: 0.1)),
              width: isTalking ? 1.6 : 1,
            ),
            boxShadow: isTalking
                ? [
                    BoxShadow(
                      color: AppColors.success.withValues(alpha: 0.5),
                      blurRadius: 10,
                      spreadRadius: 2,
                    ),
                  ]
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
          ),
          child: Icon(
            Icons.mic_rounded,
            color: isTalking
                ? Colors.white
                : (ThemeProvider.isCurrentLight
                    ? AppColors.textPrimary
                    : Colors.white70),
            size: 21,
          ),
        ),
      ),
    );
  }

  Widget _buildSendButton() {
    return Material(
      key: const ValueKey('send_action_button'),
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.mediumImpact();
          _handleSend();
        },
        borderRadius: BorderRadius.circular(22),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: AppColors.primaryGradient,
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.45),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: const Icon(
            Icons.send_rounded,
            color: Colors.white,
            size: 19,
          ),
        ),
      ),
    );
  }

  Widget _buildSystemMessage(WatchPartyMessageModel msg) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
        decoration: BoxDecoration(
          color: ThemeProvider.isCurrentLight
              ? const Color(0xFFFEF3C7)
              : Colors.amber.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: ThemeProvider.isCurrentLight
                ? const Color(0xFFFCD34D)
                : Colors.amber.withValues(alpha: 0.3),
            width: 0.7,
          ),
        ),
        child: Text(
          msg.text,
          style: TextStyle(
            color: ThemeProvider.isCurrentLight
                ? const Color(0xFFB45309)
                : Colors.amberAccent,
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
    required bool isFirstInGroup,
    required double maxWidth,
  }) {
    final bubbleMaxWidth = (maxWidth * 0.78).clamp(160.0, 320.0);

    return Padding(
      padding: EdgeInsets.only(top: isFirstInGroup ? 5 : 2, bottom: 2),
      child: Row(
        mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Profile Avatar for Other Users (Only on first in group)
          if (!isMe) ...[
            if (isFirstInGroup)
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
              )
            else
              const SizedBox(width: 26),
            const SizedBox(width: 6),
          ],

          // Message Content
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: bubbleMaxWidth),
            child: Column(
              crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                // Sender Name Header (Only for others and only on first in group)
                if (!isMe && isFirstInGroup)
                  Padding(
                    padding: const EdgeInsets.only(left: 3, bottom: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          msg.senderName,
                          style: TextStyle(
                            color: isHost
                                ? (ThemeProvider.isCurrentLight ? const Color(0xFFD97706) : const Color(0xFFFBBF24))
                                : (ThemeProvider.isCurrentLight ? const Color(0xFF0284C7) : const Color(0xFF38BDF8)),
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (isHost) ...[
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0.5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF59E0B).withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              "HOST",
                              style: TextStyle(
                                color: Color(0xFFFBBF24),
                                fontSize: 7.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                // Sleek Speech Bubble
                Container(
                  padding: const EdgeInsets.fromLTRB(11, 7, 11, 6),
                  decoration: BoxDecoration(
                    gradient: isMe
                        ? const LinearGradient(
                            colors: [Color(0xFF0284C7), Color(0xFF0369A1)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : null,
                    color: isMe
                        ? null
                        : (ThemeProvider.isCurrentLight
                            ? const Color(0xFFF1F5F9)
                            : const Color(0xFF1B1F2E)),
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(15),
                      topRight: const Radius.circular(15),
                      bottomLeft: Radius.circular(isMe ? 15 : (isFirstInGroup ? 4 : 15)),
                      bottomRight: Radius.circular(isMe ? (isFirstInGroup ? 4 : 15) : 15),
                    ),
                    border: Border.all(
                      color: isMe
                          ? Colors.white.withValues(alpha: 0.15)
                          : (ThemeProvider.isCurrentLight
                              ? Colors.black.withValues(alpha: 0.05)
                              : Colors.white.withValues(alpha: 0.07)),
                      width: 0.8,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: isMe
                            ? const Color(0xFF0284C7).withValues(alpha: 0.2)
                            : (ThemeProvider.isCurrentLight
                                ? Colors.black.withValues(alpha: 0.03)
                                : Colors.black.withValues(alpha: 0.15)),
                        blurRadius: 4,
                        offset: const Offset(0, 1.5),
                      ),
                    ],
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    spacing: 8,
                    runSpacing: 2,
                    children: [
                      Text(
                        msg.text,
                        style: TextStyle(
                          color: isMe
                              ? Colors.white
                              : (ThemeProvider.isCurrentLight ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9)),
                          fontSize: 12.8,
                          height: 1.35,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          _formatTime(msg.timestamp),
                          style: TextStyle(
                            color: isMe
                                ? Colors.white.withValues(alpha: 0.7)
                                : AppColors.textMuted,
                            fontSize: 9,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

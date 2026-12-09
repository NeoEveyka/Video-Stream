import 'dart:async';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../models/direct_connection_model.dart';
import '../../models/direct_chat_message_model.dart';
import '../../models/call_session_model.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/direct_chat_provider.dart';
import '../../providers/direct_call_provider.dart';
import '../../providers/link_provider.dart';
import '../../providers/watch_party_provider.dart';
import '../../utils/constants.dart';
import '../watch_party/watch_party_room_screen.dart';
import 'sub_screens/direct_call_screen.dart';
import 'sub_screens/chat_profile_detail_screen.dart';
import 'widgets/chat_background_wallpaper.dart';
import 'widgets/chat_date_pill_widget.dart';
import 'widgets/chat_emoji_picker_panel.dart';
import 'widgets/chat_message_bubble_widget.dart';
import 'widgets/chat_theme_picker_sheet.dart';
import 'widgets/chat_typing_indicator_widget.dart';
import 'widgets/chat_input_bar_widget.dart';
import 'widgets/chat_reaction_bar_widget.dart';
import 'widgets/chat_header_status_ticker.dart';
import 'widgets/chat_privacy_settings_sheet.dart';
import 'widgets/guest_chat_lock_widget.dart';
import '../../services/chat_theme_service.dart';
import '../../services/direct_chat_service.dart';

class DirectChatScreen extends StatefulWidget {
  final DirectConnectionModel connection;
  final bool isEmbedded;

  const DirectChatScreen({
    super.key,
    required this.connection,
    this.isEmbedded = false,
  });

  @override
  State<DirectChatScreen> createState() => _DirectChatScreenState();
}

class _DirectChatScreenState extends State<DirectChatScreen>
    with WidgetsBindingObserver {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _inputFocusNode = FocusNode();
  final ValueNotifier<bool> _showScrollToBottomBtn = ValueNotifier<bool>(false);
  bool _showEmojiPicker = false;

  final TextEditingController _searchController = TextEditingController();
  bool _isSearching = false;
  String _searchQuery = '';

  final Set<String> _animatedMessageIds = {};
  bool _isFirstLoad = true;
  bool _isCurrentlyViewingLatest = true;

  String? _highlightedMessageId;
  Timer? _highlightTimer;
  Timer? _presenceProbeTimer;
  bool _smoothedIsOtherOnline = false;
  bool _hasInitializedOnlineStatus = false;
  Timer? _onlineDebounceTimer;

  void _syncSmoothedOnlineStatus(bool rawIsOnline) {
    if (!_hasInitializedOnlineStatus) {
      _hasInitializedOnlineStatus = true;
      _smoothedIsOtherOnline = rawIsOnline;
      return;
    }
    if (_smoothedIsOtherOnline == rawIsOnline) {
      _onlineDebounceTimer?.cancel();
      _onlineDebounceTimer = null;
      return;
    }
    if (rawIsOnline) {
      _onlineDebounceTimer?.cancel();
      _onlineDebounceTimer = null;
      _smoothedIsOtherOnline = true;
    } else {
      _onlineDebounceTimer ??= Timer(const Duration(milliseconds: 1000), () {
        if (mounted && _smoothedIsOtherOnline != rawIsOnline) {
          setState(() {
            _smoothedIsOtherOnline = rawIsOnline;
            _onlineDebounceTimer = null;
          });
        }
      });
    }
  }

  DirectChatProvider? _chatProvider;
  AuthProvider? _authProvider;

  int _lastMessagesHash = 0;
  List<_ChatDisplayGroup> _cachedReversedGroups = [];

  List<_ChatDisplayGroup> _getReversedDisplayGroups(List<DirectChatMessageModel> messages) {
    int contentHash = 17;
    for (int k = 0; k < messages.length; k++) {
      final m = messages[k];
      contentHash = 37 * contentHash +
          m.id.hashCode +
          (m.status.index << 2) +
          m.reactions.length +
          m.text.hashCode +
          (m.mediaUrl?.hashCode ?? 0) +
          (m.localFilePath?.hashCode ?? 0) +
          (m.isDeleted ? 1 : 0);
    }
    final currentHash = Object.hash(messages.length, contentHash);
    if (_lastMessagesHash == currentHash && _cachedReversedGroups.isNotEmpty) {
      return _cachedReversedGroups;
    }
    _lastMessagesHash = currentHash;

    final List<_ChatDisplayGroup> displayGroups = [];
    int i = 0;
    while (i < messages.length) {
      final msg = messages[i];
      final albumId = msg.extraData?['albumId'];

      if (msg.isDeleted) {
        displayGroups.add(_ChatDisplayGroup(
          primaryMessage: msg,
        ));
        i++;
        continue;
      }

      // 🛡️ CRITICAL: ONLY group standard photos into an album collage!
      // NEVER group stickers or GIFs into an album! Every sticker must be rendered individually!
      final bool isStickerOrGif = msg.isSticker ||
          msg.extraData?['isSticker'] == true ||
          msg.extraData?['format'] == 'sticker' ||
          msg.extraData?['format'] == 'gif' ||
          (msg.mediaUrl != null &&
              (msg.mediaUrl!.toLowerCase().endsWith('.gif') ||
                  msg.mediaUrl!.toLowerCase().endsWith('.webp')));

      if (msg.type == DirectMessageType.image && !isStickerOrGif) {
        final List<DirectChatMessageModel> albumList = [msg];
        int j = i + 1;
        while (j < messages.length &&
            !messages[j].isDeleted &&
            messages[j].type == DirectMessageType.image &&
            !messages[j].isSticker &&
            messages[j].extraData?['isSticker'] != true &&
            messages[j].extraData?['format'] != 'sticker' &&
            messages[j].extraData?['format'] != 'gif' &&
            messages[j].senderId == msg.senderId &&
            ((albumId != null && messages[j].extraData?['albumId'] == albumId) ||
             (albumId == null && messages[j].extraData?['albumId'] == null &&
              messages[j].timestamp.difference(messages[j - 1].timestamp).abs().inSeconds <= 5)) &&
            albumList.length < 10) {
          albumList.add(messages[j]);
          j++;
        }
        if (albumList.length > 1) {
          displayGroups.add(_ChatDisplayGroup(
            primaryMessage: albumList.last,
            albumMessages: albumList,
          ));
          i = j;
        } else {
          displayGroups.add(_ChatDisplayGroup(
            primaryMessage: msg,
          ));
          i++;
        }
      } else {
        displayGroups.add(_ChatDisplayGroup(
          primaryMessage: msg,
        ));
        i++;
      }
    }

    _cachedReversedGroups = displayGroups.reversed.toList();
    return _cachedReversedGroups;
  }

  ChatThemeModel get _screenTheme =>
      ChatThemeService.instance.getEffectiveTheme(widget.connection.connectionId);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scrollController.addListener(_onScroll);
    _inputFocusNode.addListener(_onInputFocusChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      final myUid = auth.userModel.uid;
      final peerId = widget.connection.getOtherUserId(myUid);
      final canonicalConnId = (myUid.isNotEmpty && peerId.isNotEmpty && myUid != peerId)
          ? DirectConnectionModel.getCanonicalId(myUid, peerId)
          : DirectConnectionModel.canonicalize(widget.connection.connectionId);
      final isUser1 = widget.connection.user1Id == myUid;
      final chatProvider = context.read<DirectChatProvider>();
      chatProvider.openChat(
            canonicalConnId,
            isUser1: isUser1,
            user: auth.userModel,
          );
      DirectChatService.instance.setAppInForeground(true);
      chatProvider.setViewingLatestMessages(true, canonicalConnId);
      chatProvider.markConversationAsRead(canonicalConnId);
      if (widget.connection.connectionId != canonicalConnId) {
        chatProvider.markConversationAsRead(widget.connection.connectionId);
      }

      final initialMsgs = chatProvider.activeMessages;
      for (final m in initialMsgs) {
        _animatedMessageIds.add(m.id);
      }
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted) {
          final msgs = context.read<DirectChatProvider>().activeMessages;
          for (final m in msgs) {
            _animatedMessageIds.add(m.id);
          }
          _isFirstLoad = false;
        }
      });

      // Immediate presence probe for instant accuracy upon opening chat
      if (peerId.isNotEmpty) {
        DirectChatService.instance.probePeerPresence(peerId);
      }
      DirectChatService.instance.syncPendingMessageStatuses(specificChatId: canonicalConnId);
      if (myUid.isNotEmpty) {
        unawaited(DirectChatService.instance.syncPendingMessagesFromCloud(myUid));
        unawaited(DirectChatService.instance.syncMessagesForChat(canonicalConnId, myUid));
      }

      // Periodically probe peer presence, refresh last-seen time, and sync delivery status in real-time
      _presenceProbeTimer?.cancel();
      _presenceProbeTimer = Timer.periodic(const Duration(seconds: 10), (_) {
        if (!mounted || !DirectChatService.instance.isAppInForeground) return;
        final auth = _authProvider ?? context.read<AuthProvider>();
        final myUid = auth.userModel.uid;
        final currentPeerId = widget.connection.getOtherUserId(myUid);
        if (currentPeerId.isNotEmpty) {
          DirectChatService.instance.probePeerPresence(currentPeerId);
        }
        DirectChatService.instance.syncPendingMessageStatuses(specificChatId: widget.connection.connectionId);
      });

      final customPath = ChatThemeService.instance.getEffectiveWallpaperPath(widget.connection.connectionId);
      if (customPath != null && customPath.isNotEmpty) {
        final provider = ChatThemeService.instance.getOptimizedImageProvider(customPath);
        if (provider != null) {
          precacheImage(provider, context);
        }
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _chatProvider = context.read<DirectChatProvider>();
    _authProvider = context.read<AuthProvider>();
  }

  @override
  void didUpdateWidget(covariant DirectChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.connection.connectionId != widget.connection.connectionId) {
      final auth = context.read<AuthProvider>();
      final isUser1 = widget.connection.user1Id == auth.userModel.uid;
      final chatProvider = context.read<DirectChatProvider>();
      chatProvider.openChat(
            widget.connection.connectionId,
            isUser1: isUser1,
            user: auth.userModel,
          );
      chatProvider.setViewingLatestMessages(true, widget.connection.connectionId);
      chatProvider.markConversationAsRead(widget.connection.connectionId);
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final isViewingLatest = _scrollController.offset <= 80;
    if (_isCurrentlyViewingLatest != isViewingLatest) {
      _isCurrentlyViewingLatest = isViewingLatest;
      _chatProvider?.setViewingLatestMessages(isViewingLatest, widget.connection.connectionId);

      if (isViewingLatest) {
        final auth = _authProvider ?? context.read<AuthProvider>();
        final myUid = auth.userModel.uid;
        final msgs = _chatProvider?.activeMessages ?? [];
        final hasUnread = msgs.any((m) =>
            ((m.receiverId == myUid) || (myUid.isNotEmpty && m.senderId != myUid)) &&
            m.status != MessageDeliveryStatus.read);
        if (hasUnread) {
          _chatProvider?.markConversationAsRead(widget.connection.connectionId);
        }
      }
    }

    final shouldShow = _scrollController.offset > 240;
    if (shouldShow != _showScrollToBottomBtn.value) {
      _showScrollToBottomBtn.value = shouldShow;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    final chatProvider = _chatProvider ?? context.read<DirectChatProvider>();
    final auth = _authProvider ?? context.read<AuthProvider>();
    final isUser1 = widget.connection.user1Id == auth.userModel.uid;
    if (state == AppLifecycleState.resumed) {
      final peerId = widget.connection.getOtherUserId(auth.userModel.uid);
      if (peerId.isNotEmpty) {
        DirectChatService.instance.probePeerPresence(peerId);
      }
      final isViewingLatest = !_scrollController.hasClients || _scrollController.offset <= 80;
      chatProvider.setViewingLatestMessages(isViewingLatest, widget.connection.connectionId);
      if (isViewingLatest) {
        chatProvider.markConversationAsRead(widget.connection.connectionId);
      }
      final myUid = auth.userModel.uid;
      final canonicalConnId = (myUid.isNotEmpty && peerId.isNotEmpty && myUid != peerId)
          ? DirectConnectionModel.getCanonicalId(myUid, peerId)
          : DirectConnectionModel.canonicalize(widget.connection.connectionId);
      chatProvider.refreshActiveMessages(canonicalConnId);
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      chatProvider.setViewingLatestMessages(false, widget.connection.connectionId);
      chatProvider.setTyping(widget.connection.connectionId, false, isUser1: isUser1);
    }
  }

  void _cleanupChatSession() {
    try {
      final myUid = _authProvider?.userModel.uid ?? '';
      final peerId = widget.connection.getOtherUserId(myUid);
      final canonicalConnId = (myUid.isNotEmpty && peerId.isNotEmpty && myUid != peerId)
          ? DirectConnectionModel.getCanonicalId(myUid, peerId)
          : DirectConnectionModel.canonicalize(widget.connection.connectionId);

      _chatProvider?.setTyping(widget.connection.connectionId, false);
      _chatProvider?.markConversationAsRead(widget.connection.connectionId);
      if (canonicalConnId != widget.connection.connectionId) {
        _chatProvider?.markConversationAsRead(canonicalConnId);
      }
      _chatProvider?.setViewingLatestMessages(false, widget.connection.connectionId);
      _chatProvider?.closeChat();
    } catch (_) {}
    DirectChatService.instance.setViewingLatestMessages(false);
    DirectChatService.instance.setActiveChat(null);
  }

  bool _wasKeyboardOpen = false;

  void _onInputFocusChanged() {
    // Only close emoji picker when user specifically taps the message input field to type
    if (_inputFocusNode.hasFocus && _showEmojiPicker) {
      setState(() {
        _showEmojiPicker = false;
      });
    }
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    final bottomInset =
        WidgetsBinding.instance.platformDispatcher.views.first.viewInsets.bottom;
    final isKeyboardOpen = bottomInset > 100;
    if (isKeyboardOpen != _wasKeyboardOpen) {
      _wasKeyboardOpen = isKeyboardOpen;
      if (isKeyboardOpen) {
        if (_scrollController.hasClients && _scrollController.offset <= 40.0) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _scrollController.hasClients) {
              _scrollController.animateTo(
                0.0,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
              );
            }
          });
        }
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.removeListener(_onScroll);
    _inputFocusNode.removeListener(_onInputFocusChanged);
    _showScrollToBottomBtn.dispose();
    _highlightTimer?.cancel();
    _presenceProbeTimer?.cancel();
    _onlineDebounceTimer?.cancel();
    _cleanupChatSession();
    _textController.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    _inputFocusNode.dispose();
    super.dispose();
  }

  void _scrollToAndHighlightMessage(String targetMessageId) {
    if (targetMessageId.isEmpty) return;

    final messages = _chatProvider?.activeMessages ?? [];
    final reversedGroups = _getReversedDisplayGroups(messages);

    int targetGroupIdx = -1;
    for (int i = 0; i < reversedGroups.length; i++) {
      final grp = reversedGroups[i];
      if (grp.primaryMessage.id == targetMessageId ||
          (grp.albumMessages != null &&
              grp.albumMessages!.any((m) => m.id == targetMessageId))) {
        targetGroupIdx = i;
        break;
      }
    }

    if (targetGroupIdx == -1) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: const [
                Icon(Icons.info_outline_rounded, color: Colors.white, size: 18),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "Original message is no longer available in this chat",
                    style: TextStyle(color: Colors.white, fontSize: 12.5),
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF1E293B),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            duration: const Duration(milliseconds: 2000),
          ),
        );
      }
      return;
    }

    void triggerHighlight() {
      if (!mounted) return;
      setState(() {
        _highlightedMessageId = targetMessageId;
      });
      _highlightTimer?.cancel();
      _highlightTimer = Timer(const Duration(milliseconds: 2000), () {
        if (mounted) {
          setState(() {
            _highlightedMessageId = null;
          });
        }
      });
    }

    if (_scrollController.hasClients) {
      final myUid = _authProvider?.userModel.uid ?? '';
      final currentConn = _chatProvider?.connections.firstWhere(
        (c) => c.connectionId == widget.connection.connectionId,
        orElse: () => widget.connection,
      );
      final isTyping = currentConn?.isOtherUserTyping(myUid) == true;
      final actualListViewIndex = targetGroupIdx + (isTyping ? 1 : 0);
      final estimatedOffset = (actualListViewIndex * 75.0).clamp(
        0.0,
        _scrollController.position.maxScrollExtent,
      );

      _scrollController.animateTo(
        estimatedOffset,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      ).then((_) => triggerHighlight());
    } else {
      triggerHighlight();
    }
  }

  void _scrollToBottom({bool smooth = true}) {
    if (_scrollController.hasClients) {
      if (smooth) {
        _scrollController.animateTo(
          0.0,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      } else {
        _scrollController.jumpTo(0.0);
      }
    }
    _chatProvider?.setViewingLatestMessages(true, widget.connection.connectionId);
    _chatProvider?.markConversationAsRead(widget.connection.connectionId);
  }

  void _openEmojiPicker() async {
    final isKeyboardOpen =
        MediaQuery.viewInsetsOf(context).bottom > 50;

    _inputFocusNode.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();
    SystemChannels.textInput.invokeMethod('TextInput.hide');

    if (isKeyboardOpen) {
      await Future.delayed(const Duration(milliseconds: 230));
      if (!mounted) return;
    }

    setState(() {
      _showEmojiPicker = true;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scrollToBottom(smooth: true);
    });

    Future.delayed(const Duration(milliseconds: 240), () {
      if (!mounted) return;
      _scrollToBottom(smooth: true);
    });
  }

  void _closeEmojiPicker({bool requestKeyboardFocus = false}) {
    if (!_showEmojiPicker) {
      if (requestKeyboardFocus) {
        _inputFocusNode.requestFocus();
      }
      return;
    }

    setState(() {
      _showEmojiPicker = false;
    });

    if (requestKeyboardFocus) {
      Future.delayed(const Duration(milliseconds: 60), () {
        if (mounted) _inputFocusNode.requestFocus();
      });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scrollToBottom(smooth: true);
    });
  }

  void _handleSendText(String otherUid, String text) {
    if (text.trim().isEmpty) return;

    final myUid = _authProvider?.userModel.uid ?? '';
    final canonicalConnId = (myUid.isNotEmpty && otherUid.isNotEmpty && myUid != otherUid)
        ? DirectConnectionModel.getCanonicalId(myUid, otherUid)
        : DirectConnectionModel.canonicalize(widget.connection.connectionId);

    _chatProvider?.setViewingLatestMessages(true, canonicalConnId);
    context.read<DirectChatProvider>().sendTextMessage(
          connectionId: canonicalConnId,
          receiverId: otherUid,
          text: text,
        );
    // Smooth 0ms anchor to bottom without jarring jumps
    if (_scrollController.hasClients && _scrollController.offset > 40) {
      _scrollController.animateTo(
        0.0,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
      );
    }
  }

  void _handleSendLocation(
    String otherUid,
    double latitude,
    double longitude, {
    String? address,
    String? locationName,
  }) {
    final myUid = _authProvider?.userModel.uid ?? '';
    final canonicalConnId = (myUid.isNotEmpty && otherUid.isNotEmpty && myUid != otherUid)
        ? DirectConnectionModel.getCanonicalId(myUid, otherUid)
        : DirectConnectionModel.canonicalize(widget.connection.connectionId);

    _chatProvider?.setViewingLatestMessages(true, canonicalConnId);
    context.read<DirectChatProvider>().sendLocationMessage(
          connectionId: canonicalConnId,
          receiverId: otherUid,
          latitude: latitude,
          longitude: longitude,
          address: address,
          locationName: locationName,
        );
    if (_scrollController.hasClients && _scrollController.offset > 40) {
      _scrollController.animateTo(
        0.0,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
      );
    }
  }

  void _startCall(BuildContext context, String otherUid, String otherName,
      String otherPhoto, DirectCallType type) async {
    final callProvider = context.read<DirectCallProvider>();
    final call = await callProvider.makeCall(
      receiverId: otherUid,
      receiverName: otherName,
      receiverPhoto: otherPhoto,
      callType: type,
    );

    if (call != null && context.mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => DirectCallScreen(call: call),
        ),
      );
    }
  }



  void _showDisappearingMessagesSheet(
      BuildContext context, DirectConnectionModel connection) {
    HapticFeedback.selectionClick();
    final theme = _screenTheme;
    final isLight = theme.isLight;
    final currentTimer = connection.disappearingTimerHours;

    showModalBottomSheet(
      context: context,
      backgroundColor: isLight ? Colors.white : const Color(0xFF131A26),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isLight ? Colors.black26 : Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.timer_outlined,
                          color: Color(0xFFF59E0B), size: 22),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      "Disappearing Messages",
                      style: TextStyle(
                        color: theme.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  "New messages sent in this chat will automatically disappear for both users after the chosen duration.",
                  style: TextStyle(
                    color: theme.textSecondary,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 18),
                _buildTimerSheetOption(ctx, "Off", 0, currentTimer, connection),
                _buildTimerSheetOption(ctx, "24 Hours", 24, currentTimer, connection),
                _buildTimerSheetOption(ctx, "7 Days", 168, currentTimer, connection),
                _buildTimerSheetOption(ctx, "90 Days", 2160, currentTimer, connection),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTimerSheetOption(
    BuildContext ctx,
    String label,
    int hours,
    int currentSelected,
    DirectConnectionModel connection,
  ) {
    final isSelected = hours == currentSelected;
    final theme = _screenTheme;

    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        Navigator.pop(ctx);
        DirectChatService.instance.setDisappearingTimer(
          connectionId: connection.connectionId,
          timerHours: hours,
        );
      },
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: isSelected ? const Color(0xFF2563EB) : theme.textPrimary,
                  fontSize: 15,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
            if (isSelected)
              const Icon(Icons.check_circle_rounded,
                  color: Color(0xFF2563EB), size: 20),
          ],
        ),
      ),
    );
  }

  void _showMuteOptionsSheet(BuildContext context, String connectionId) {
    final chatProvider = context.read<DirectChatProvider>();
    final isMuted = chatProvider.isChatMuted(connectionId);
    final currentTheme = _screenTheme;
    final isLight = currentTheme.isLight;

    showModalBottomSheet(
      context: context,
      backgroundColor: currentTheme.podBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isLight ? Colors.black26 : Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    isMuted ? "Notifications Muted" : "Mute Notifications",
                    style: TextStyle(
                      color: currentTheme.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (isMuted) ...[
                  ListTile(
                    leading: const Icon(Icons.notifications_active_rounded,
                        color: Color(0xFF10B981)),
                    title: Text("Unmute",
                        style: TextStyle(
                            color: currentTheme.textPrimary, fontWeight: FontWeight.w600)),
                    onTap: () {
                      chatProvider.unmuteChat(connectionId);
                      Navigator.of(ctx).pop();
                    },
                  ),
                ] else ...[
                  ListTile(
                    leading: Icon(Icons.access_time_rounded,
                        color: currentTheme.accentColor),
                    title: Text("Mute for 1 hour",
                        style: TextStyle(color: currentTheme.textPrimary)),
                    onTap: () {
                      chatProvider.muteChat(connectionId,
                          duration: const Duration(hours: 1));
                      Navigator.of(ctx).pop();
                    },
                  ),
                  ListTile(
                    leading: Icon(Icons.access_time_rounded,
                        color: currentTheme.accentColor),
                    title: Text("Mute for 8 hours",
                        style: TextStyle(color: currentTheme.textPrimary)),
                    onTap: () {
                      chatProvider.muteChat(connectionId,
                          duration: const Duration(hours: 8));
                      Navigator.of(ctx).pop();
                    },
                  ),
                  ListTile(
                    leading: Icon(Icons.calendar_today_rounded,
                        color: currentTheme.accentColor),
                    title: Text("Mute for 2 days",
                        style: TextStyle(color: currentTheme.textPrimary)),
                    onTap: () {
                      chatProvider.muteChat(connectionId,
                          duration: const Duration(days: 2));
                      Navigator.of(ctx).pop();
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.notifications_off_rounded,
                        color: Colors.amber),
                    title: Text("Disable sound (Forever)",
                        style: TextStyle(color: currentTheme.textPrimary)),
                    onTap: () {
                      chatProvider.muteChat(connectionId);
                      Navigator.of(ctx).pop();
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  void _showClearHistoryDialog(BuildContext context, String connectionId) {
    final currentTheme = _screenTheme;
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: currentTheme.isLight ? Colors.white : currentTheme.podBackground,
          shape:
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: currentTheme.podBorder),
              ),
          title: Text("Clear history?",
              style: TextStyle(
                  color: currentTheme.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 17)),
          content: Text(
            "Are you sure you want to clear chat history? This action cannot be undone.",
            style: TextStyle(color: currentTheme.textSecondary, fontSize: 13.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text("Cancel",
                  style: TextStyle(
                      color: currentTheme.textSecondary, fontWeight: FontWeight.bold)),
            ),
            TextButton(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                Navigator.of(ctx).pop();
                await context
                    .read<DirectChatProvider>()
                    .clearChatHistory(connectionId);
                messenger.showSnackBar(
                  SnackBar(
                    content: const Text("Chat history cleared"),
                    duration: const Duration(seconds: 1),
                    backgroundColor: currentTheme.podBackground,
                  ),
                );
              },
              child: const Text("Clear History",
                  style: TextStyle(
                      color: Color(0xFFEF4444), fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  void _showDeleteChatDialog(
      BuildContext context, String connectionId, String otherName) {
    final currentTheme = _screenTheme;
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: currentTheme.isLight ? Colors.white : currentTheme.podBackground,
          shape:
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: currentTheme.podBorder),
              ),
          title: Text("Delete chat with $otherName?",
              style: TextStyle(
                  color: currentTheme.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 17)),
          content: Text(
            "Are you sure you want to delete this chat and all of its messages?",
            style: TextStyle(color: currentTheme.textSecondary, fontSize: 13.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text("Cancel",
                  style: TextStyle(
                      color: currentTheme.textSecondary, fontWeight: FontWeight.bold)),
            ),
            TextButton(
              onPressed: () async {
                final navigator = Navigator.of(context);
                Navigator.of(ctx).pop();
                await context
                    .read<DirectChatProvider>()
                    .deleteChatConnection(connectionId);
                navigator.pop();
              },
              child: const Text("Delete Chat",
                  style: TextStyle(
                      color: Color(0xFFEF4444), fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  /// 🎬 Open "Watch Video Together" Sheet
  void _showWatchTogetherSheet(
      BuildContext context, String otherUid, String otherName) {
    final linkProvider = context.read<LinkProvider>();
    final partyProvider = context.read<WatchPartyProvider>();
    final chatProvider = context.read<DirectChatProvider>();
    final auth = context.read<AuthProvider>();

    final customUrlController = TextEditingController();
    final customTitleController = TextEditingController();

    final availableLinks = linkProvider.savedLinks.isNotEmpty
        ? linkProvider.savedLinks
        : (linkProvider.uploadedLinks.isNotEmpty
            ? linkProvider.uploadedLinks
            : linkProvider.publicLinks);

    int selectedTab = availableLinks.isNotEmpty ? 0 : 1;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
            final hasUrl = customUrlController.text.trim().isNotEmpty;

            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.88,
              ),
              decoration: const BoxDecoration(
                color: Color(0xFF131823),
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                border: Border(
                  top: BorderSide(color: Color(0xFF232D3F), width: 1.2),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black54,
                    blurRadius: 25,
                    offset: Offset(0, -6),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: EdgeInsets.only(
                    left: 20,
                    right: 20,
                    top: 12,
                    bottom: bottomInset + 16,
                  ),
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Top Drag Handle Bar
                        Center(
                          child: Container(
                            width: 38,
                            height: 4.5,
                            decoration: BoxDecoration(
                              color: Colors.white24,
                              borderRadius: BorderRadius.circular(2.5),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Header with Icon, Title, and Close Button
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: const LinearGradient(
                                  colors: [Color(0xFFA855F7), Color(0xFF6366F1)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFFA855F7).withValues(alpha: 0.35),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: const Icon(Icons.live_tv_rounded,
                                  color: Colors.white, size: 22),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "Watch Video with $otherName 🎬",
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  const Text(
                                    "Synchronized real-time playback in chat",
                                    style: TextStyle(
                                      color: Color(0xFF94A3B8),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close_rounded,
                                  color: Colors.white60, size: 20),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: () => Navigator.of(ctx).pop(),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        // Segmented Switcher Pill
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F141C),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFF222B3A)),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setSheetState(() => selectedTab = 0);
                                  },
                                  borderRadius: BorderRadius.circular(10),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    padding: const EdgeInsets.symmetric(vertical: 9),
                                    decoration: BoxDecoration(
                                      color: selectedTab == 0
                                          ? const Color(0xFF7C3AED)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
                                      boxShadow: selectedTab == 0
                                          ? [
                                              BoxShadow(
                                                color: const Color(0xFF7C3AED).withValues(alpha: 0.35),
                                                blurRadius: 8,
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.video_library_rounded,
                                          size: 15,
                                          color: selectedTab == 0
                                              ? Colors.white
                                              : const Color(0xFF94A3B8),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          "My Videos (${availableLinks.length})",
                                          style: TextStyle(
                                            color: selectedTab == 0
                                                ? Colors.white
                                                : const Color(0xFF94A3B8),
                                            fontSize: 12.5,
                                            fontWeight: selectedTab == 0
                                                ? FontWeight.bold
                                                : FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: InkWell(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setSheetState(() => selectedTab = 1);
                                  },
                                  borderRadius: BorderRadius.circular(10),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    padding: const EdgeInsets.symmetric(vertical: 9),
                                    decoration: BoxDecoration(
                                      color: selectedTab == 1
                                          ? const Color(0xFF7C3AED)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
                                      boxShadow: selectedTab == 1
                                          ? [
                                              BoxShadow(
                                                color: const Color(0xFF7C3AED).withValues(alpha: 0.35),
                                                blurRadius: 8,
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.link_rounded,
                                          size: 16,
                                          color: selectedTab == 1
                                              ? Colors.white
                                              : const Color(0xFF94A3B8),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          "Paste Link",
                                          style: TextStyle(
                                            color: selectedTab == 1
                                                ? Colors.white
                                                : const Color(0xFF94A3B8),
                                            fontSize: 12.5,
                                            fontWeight: selectedTab == 1
                                                ? FontWeight.bold
                                                : FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // TAB CONTENT
                        if (selectedTab == 0) ...[
                          if (availableLinks.isNotEmpty) ...[
                            SizedBox(
                              height: 165,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                physics: const BouncingScrollPhysics(),
                                itemCount: availableLinks.length,
                                separatorBuilder: (context, index) => const SizedBox(width: 12),
                                itemBuilder: (context, idx) {
                                  final item = availableLinks[idx];
                                  final hasThumb = item.thumbnailUrl.trim().isNotEmpty;

                                  return InkWell(
                                    onTap: () {
                                      HapticFeedback.lightImpact();
                                      Navigator.of(ctx).pop();
                                      _launchWatchParty(
                                        context: context,
                                        partyProvider: partyProvider,
                                        chatProvider: chatProvider,
                                        user: auth.userModel,
                                        otherUid: otherUid,
                                        videoTitle: item.title,
                                        videoUrl: (item.extractedMp4Url != null &&
                                                item.extractedMp4Url!.isNotEmpty)
                                            ? item.extractedMp4Url!
                                            : item.originalUrl,
                                      );
                                    },
                                    borderRadius: BorderRadius.circular(14),
                                    child: Container(
                                      width: 165,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0F141C),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: const Color(0xFF222B3A),
                                          width: 1.2,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          // Video Thumbnail Area
                                          Stack(
                                            children: [
                                              ClipRRect(
                                                borderRadius: const BorderRadius.vertical(
                                                    top: Radius.circular(13)),
                                                child: SizedBox(
                                                  height: 94,
                                                  width: double.infinity,
                                                  child: hasThumb
                                                      ? CachedNetworkImage(
                                                          imageUrl: item.thumbnailUrl,
                                                          fit: BoxFit.cover,
                                                          placeholder: (context, url) => Container(
                                                            color: const Color(0xFF1E293B),
                                                            child: const Center(
                                                              child: Icon(Icons.movie_rounded,
                                                                  color: Colors.white24, size: 28),
                                                            ),
                                                          ),
                                                          errorWidget: (context, url, error) => Container(
                                                            color: const Color(0xFF1E293B),
                                                            child: const Center(
                                                              child: Icon(Icons.movie_rounded,
                                                                  color: Colors.white24, size: 28),
                                                            ),
                                                          ),
                                                        )
                                                      : Container(
                                                          decoration: const BoxDecoration(
                                                            gradient: LinearGradient(
                                                              colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
                                                              begin: Alignment.topLeft,
                                                              end: Alignment.bottomRight,
                                                            ),
                                                          ),
                                                          child: const Center(
                                                            child: Icon(Icons.play_circle_outline_rounded,
                                                                color: Colors.white30, size: 36),
                                                          ),
                                                        ),
                                                ),
                                              ),
                                              // Play Badge Center Overlay
                                              Positioned.fill(
                                                child: Center(
                                                  child: Container(
                                                    padding: const EdgeInsets.all(6),
                                                    decoration: BoxDecoration(
                                                      color: Colors.black.withValues(alpha: 0.55),
                                                      shape: BoxShape.circle,
                                                      border: Border.all(
                                                        color: Colors.white.withValues(alpha: 0.3),
                                                        width: 1,
                                                      ),
                                                    ),
                                                    child: const Icon(
                                                      Icons.play_arrow_rounded,
                                                      color: Colors.white,
                                                      size: 18,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              // Duration badge
                                              if (item.duration != null && item.duration!.isNotEmpty)
                                                Positioned(
                                                  right: 6,
                                                  bottom: 6,
                                                  child: Container(
                                                    padding: const EdgeInsets.symmetric(
                                                        horizontal: 5, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: Colors.black87,
                                                      borderRadius: BorderRadius.circular(4),
                                                    ),
                                                    child: Text(
                                                      item.duration!,
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 9.5,
                                                        fontWeight: FontWeight.bold,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),

                                          // Video Title & Action
                                          Padding(
                                            padding: const EdgeInsets.all(8),
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  item.title,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                const SizedBox(height: 5),
                                                Row(
                                                  children: const [
                                                    Icon(Icons.live_tv_rounded,
                                                        color: Color(0xFFA855F7), size: 12),
                                                    SizedBox(width: 4),
                                                    Text(
                                                      "Start Watch Party",
                                                      style: TextStyle(
                                                        color: Color(0xFFA855F7),
                                                        fontSize: 10.5,
                                                        fontWeight: FontWeight.bold,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 12),
                            Center(
                              child: Text(
                                "💡 Tap any video to start an instant Watch Party with $otherName",
                                style: const TextStyle(
                                  color: Color(0xFF64748B),
                                  fontSize: 11.5,
                                ),
                              ),
                            ),
                          ] else ...[
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0F141C),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFF222B3A)),
                              ),
                              child: Column(
                                children: [
                                  const Icon(Icons.video_library_outlined,
                                      size: 38, color: Color(0xFF64748B)),
                                  const SizedBox(height: 10),
                                  const Text(
                                    "No saved videos in library",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    "Paste a video URL below to stream together",
                                    style: TextStyle(
                                      color: Color(0xFF94A3B8),
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  TextButton.icon(
                                    onPressed: () {
                                      setSheetState(() => selectedTab = 1);
                                    },
                                    icon: const Icon(Icons.link_rounded, size: 16),
                                    label: const Text("Paste a Link"),
                                    style: TextButton.styleFrom(
                                      foregroundColor: const Color(0xFFA855F7),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ] else ...[
                          // TAB 1: PASTE LINK
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0F141C),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: const Color(0xFF222B3A)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Title Field
                                TextField(
                                  controller: customTitleController,
                                  style: const TextStyle(color: Colors.white, fontSize: 13.5),
                                  decoration: InputDecoration(
                                    prefixIcon: const Icon(Icons.movie_outlined,
                                        color: Color(0xFFA855F7), size: 18),
                                    hintText: "Video Title (e.g. Movie / Lecture)",
                                    hintStyle: const TextStyle(
                                      color: Color(0xFF64748B),
                                      fontSize: 12.5,
                                    ),
                                    filled: true,
                                    fillColor: const Color(0xFF131823),
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 12),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(color: Color(0xFF2A3649)),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                          color: Color(0xFFA855F7), width: 1.5),
                                    ),
                                    isDense: true,
                                  ),
                                ),
                                const SizedBox(height: 10),

                                // URL Field with Quick Paste Button
                                TextField(
                                  controller: customUrlController,
                                  onChanged: (_) => setSheetState(() {}),
                                  style: const TextStyle(color: Colors.white, fontSize: 13.5),
                                  decoration: InputDecoration(
                                    prefixIcon: const Icon(Icons.link_rounded,
                                        color: Color(0xFFA855F7), size: 18),
                                    suffixIcon: InkWell(
                                      onTap: () async {
                                        final data = await Clipboard.getData(Clipboard.kTextPlain);
                                        if (data?.text != null && data!.text!.trim().isNotEmpty) {
                                          final pastedText = data.text!.trim();
                                          customUrlController.text = pastedText;
                                          if (customTitleController.text.trim().isEmpty) {
                                            // Suggest a clean title from filename or domain
                                            final uri = Uri.tryParse(pastedText);
                                            if (uri != null && uri.pathSegments.isNotEmpty) {
                                              final last = uri.pathSegments.last;
                                              customTitleController.text = last.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
                                            }
                                          }
                                          setSheetState(() {});
                                          HapticFeedback.lightImpact();
                                        }
                                      },
                                      borderRadius: BorderRadius.circular(8),
                                      child: Container(
                                        margin: const EdgeInsets.only(right: 6),
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: const [
                                            Icon(Icons.content_paste_rounded,
                                                size: 14, color: Color(0xFFA855F7)),
                                            SizedBox(width: 4),
                                            Text(
                                              "Paste",
                                              style: TextStyle(
                                                color: Color(0xFFA855F7),
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    hintText: "Paste Video MP4 / M3U8 / Stream URL",
                                    hintStyle: const TextStyle(
                                      color: Color(0xFF64748B),
                                      fontSize: 12.5,
                                    ),
                                    filled: true,
                                    fillColor: const Color(0xFF131823),
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 12),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(color: Color(0xFF2A3649)),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                          color: Color(0xFFA855F7), width: 1.5),
                                    ),
                                    isDense: true,
                                  ),
                                ),
                                const SizedBox(height: 12),

                                // Supported Formats Chips
                                Row(
                                  children: [
                                    _buildFormatBadge("MP4"),
                                    const SizedBox(width: 6),
                                    _buildFormatBadge("M3U8 / HLS"),
                                    const SizedBox(width: 6),
                                    _buildFormatBadge("Web Stream"),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Launch Button with Gradient
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: hasUrl
                                    ? const LinearGradient(
                                        colors: [Color(0xFF7C3AED), Color(0xFFA855F7)],
                                        begin: Alignment.centerLeft,
                                        end: Alignment.centerRight,
                                      )
                                    : const LinearGradient(
                                        colors: [Color(0xFF334155), Color(0xFF1E293B)],
                                      ),
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: hasUrl
                                    ? [
                                        BoxShadow(
                                          color: const Color(0xFFA855F7).withValues(alpha: 0.35),
                                          blurRadius: 12,
                                          offset: const Offset(0, 4),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.transparent,
                                  shadowColor: Colors.transparent,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                icon: const Icon(Icons.live_tv_rounded, size: 20),
                                label: const Text(
                                  "Launch Watch Party & Invite",
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                                onPressed: hasUrl
                                    ? () {
                                        final title = customTitleController.text.trim().isNotEmpty
                                            ? customTitleController.text.trim()
                                            : "Watch Party";
                                        final url = customUrlController.text.trim();
                                        if (url.isEmpty) return;

                                        HapticFeedback.lightImpact();
                                        Navigator.of(ctx).pop();
                                        _launchWatchParty(
                                          context: context,
                                          partyProvider: partyProvider,
                                          chatProvider: chatProvider,
                                          user: auth.userModel,
                                          otherUid: otherUid,
                                          videoTitle: title,
                                          videoUrl: url,
                                        );
                                      }
                                    : null,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildFormatBadge(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF334155), width: 0.8),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Color(0xFF94A3B8),
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Future<void> _launchWatchParty({
    required BuildContext context,
    required WatchPartyProvider partyProvider,
    required DirectChatProvider chatProvider,
    required UserModel user,
    required String otherUid,
    required String videoTitle,
    required String videoUrl,
  }) async {
    final success = await partyProvider.createRoom(
      hostUser: user,
      customTitle: videoTitle,
      rawUrl: videoUrl,
    );

    if (success && partyProvider.currentRoom != null) {
      final room = partyProvider.currentRoom!;
      await chatProvider.sendWatchPartyInvite(
        connectionId: widget.connection.connectionId,
        receiverId: otherUid,
        roomCode: room.roomCode,
        videoTitle: videoTitle,
        videoUrl: videoUrl,
      );

      if (context.mounted) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const WatchPartyRoomScreen(),
          ),
        );
      }
    }
  }

  bool _isDifferentDay(DateTime date1, DateTime date2) {
    return date1.year != date2.year ||
        date1.month != date2.month ||
        date1.day != date2.day;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (auth.isGuest) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: widget.isEmbedded
              ? null
              : IconButton(
                  icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
                  onPressed: () => Navigator.pop(context),
                ),
          title: Text(
            "Chat Locked",
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        body: SafeArea(
          child: GuestChatLockWidget(isEmbedded: widget.isEmbedded),
        ),
      );
    }
    final myUid = auth.userModel.uid;

    final chatProvider = context.watch<DirectChatProvider>();
    var messages = chatProvider.activeMessages;

    final bool shouldShowEmoji = _showEmojiPicker;


    final initialOtherUid = widget.connection.getOtherUserId(myUid);
    final canonicalConnId = (myUid.isNotEmpty && initialOtherUid.isNotEmpty && myUid != initialOtherUid)
        ? DirectConnectionModel.getCanonicalId(myUid, initialOtherUid)
        : DirectConnectionModel.canonicalize(widget.connection.connectionId);

    final currentConn = chatProvider.getConnection(canonicalConnId) ??
        chatProvider.getConnection(widget.connection.connectionId) ??
        chatProvider.connections.firstWhere(
          (c) =>
              c.connectionId == canonicalConnId ||
              c.connectionId == widget.connection.connectionId ||
              DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id) == canonicalConnId ||
              (initialOtherUid.isNotEmpty && (c.user1Id == initialOtherUid || c.user2Id == initialOtherUid)),
          orElse: () => widget.connection,
        );

    // Systematic structured dimensions to guarantee the last message sits cleanly above the input bar without excess gap
    final double bottomSafeArea = MediaQuery.paddingOf(context).bottom;
    final double inputBarBaseHeight = currentConn.isPending
        ? 88.0
        : (chatProvider.replyingToMessage != null ? 114.0 : 64.0);
    final double disappearingBannerHeight = (currentConn.hasDisappearingMessages ? 38.0 : 0.0);
    final double emojiPanelHeight = (shouldShowEmoji ? 310.0 : 0.0);
    const double extraBreathingRoom = 6.0;

    final double totalBottomPadding = inputBarBaseHeight +
        disappearingBannerHeight +
        emojiPanelHeight +
        bottomSafeArea +
        extraBreathingRoom;

    final otherUid = currentConn.getOtherUserId(myUid);
    final otherName = currentConn.getOtherUserName(myUid);
    final otherPhoto = currentConn.getOtherUserPhoto(myUid);
    final isGroupChat = currentConn.connectionId.contains('party') ||
        currentConn.connectionId.contains('group') ||
        otherName.toLowerCase().contains('watch party');
    final isOtherTyping = currentConn.isOtherUserTyping(myUid);
    final isOtherOnline = currentConn.isOtherUserOnline(myUid);
    _syncSmoothedOnlineStatus(isOtherOnline);

    if (_isSearching && _searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.trim().toLowerCase();
      messages = messages.where((m) {
        return m.text.toLowerCase().contains(q) ||
            m.senderName.toLowerCase().contains(q);
      }).toList();
    }

    return PopScope(
      canPop: !shouldShowEmoji,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          _cleanupChatSession();
        } else if (_showEmojiPicker) {
          _closeEmojiPicker();
        }
      },
      child: AnimatedBuilder(
        animation: ChatThemeService.instance,
        builder: (context, _) {
          final currentTheme = ChatThemeService.instance.getEffectiveTheme(currentConn.connectionId);
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: currentTheme.isLight ? Brightness.dark : Brightness.light,
              statusBarBrightness: currentTheme.isLight ? Brightness.light : Brightness.dark,
              systemNavigationBarColor: currentTheme.isLight
                  ? currentTheme.podBackground
                  : currentTheme.gradientColors.last,
              systemNavigationBarIconBrightness: currentTheme.isLight ? Brightness.dark : Brightness.light,
            ),
            child: Scaffold(
              backgroundColor: currentTheme.gradientColors.first,
              extendBodyBehindAppBar: true,
              extendBody: true,
              resizeToAvoidBottomInset: true,
              body: ChatBackgroundWallpaper(
                chatId: currentConn.connectionId,
                child: Stack(
          children: [
            // 1. Full Screen Messages List (Scrolls completely behind top header island and bottom input island!)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () {
                  _closeEmojiPicker();
                  FocusManager.instance.primaryFocus?.unfocus();
                  SystemChannels.textInput.invokeMethod('TextInput.hide');
                },
                child: messages.isEmpty
                    ? _buildEmptyChatState(otherName)
                    : Builder(
                        builder: (ctx) {
                          final reversedGroups = _getReversedDisplayGroups(messages);
                          final hasTyping = isOtherTyping;
                          final totalCount = reversedGroups.length + (hasTyping ? 1 : 0);

                          return ListView.builder(
                            controller: _scrollController,
                            reverse: true,
                            physics: Platform.isIOS
                                ? const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics())
                                : const ClampingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                            // ignore: deprecated_member_use
                            cacheExtent: 1500.0,
                            addRepaintBoundaries: true,
                            addAutomaticKeepAlives: true,
                            padding: EdgeInsets.only(
                              top: MediaQuery.paddingOf(context).top + 62,
                              bottom: totalBottomPadding,
                              left: 12,
                              right: 12,
                            ),
                            itemCount: totalCount,
                            itemBuilder: (ctx, idx) {
                              if (hasTyping && idx == 0) {
                                return ChatTypingIndicatorWidget(
                                  userName: otherName,
                                  userPhoto: otherPhoto,
                                  chatId: currentConn.connectionId,
                                  currentTheme: currentTheme,
                                );
                              }

                              final actualIdx = hasTyping ? idx - 1 : idx;
                              final group = reversedGroups[actualIdx];
                              final msg = group.primaryMessage;
                              final isMe = (myUid.isNotEmpty && msg.senderId == myUid) ||
                                  (otherUid.isNotEmpty && msg.senderId != otherUid && (msg.receiverId == otherUid || msg.senderId == currentConn.user1Id || msg.senderId == currentConn.user2Id) && msg.senderId == myUid);
                              final isBrandNew = actualIdx == 0 &&
                                  !_isFirstLoad &&
                                  !_animatedMessageIds.contains(msg.id) &&
                                  DateTime.now().difference(msg.timestamp).inSeconds.abs() <= 8;
                              _animatedMessageIds.add(msg.id);

                              final showDate =
                                  actualIdx == reversedGroups.length - 1 ||
                                      _isDifferentDay(
                                          reversedGroups[actualIdx + 1]
                                              .primaryMessage
                                              .timestamp,
                                          msg.timestamp);

                              final isMsgHighlighted = _highlightedMessageId == msg.id ||
                                  (group.albumMessages != null &&
                                      group.albumMessages!.any((m) => m.id == _highlightedMessageId));

                              return RepaintBoundary(
                                key: ValueKey("group_${msg.id}"),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (showDate)
                                      ChatDatePillWidget(
                                          date: msg.timestamp, currentTheme: currentTheme),
                                    ChatMessageBubbleWidget(
                                      key: ValueKey("bubble_${msg.id}_${msg.status.name}_${msg.extraData?['isConsumed']}_${msg.extraData?['timerExpiresAt']}"),
                                      message: msg,
                                      albumMessages: group.albumMessages,
                                      isMe: isMe,
                                      myUid: myUid,
                                      isGroupChat: isGroupChat,
                                      currentTheme: currentTheme,
                                      fallbackSenderPhoto: !isMe ? otherPhoto : '',
                                      animateEntrance: isBrandNew,
                                      isHighlighted: isMsgHighlighted,
                                      onQuotedReplyTap: _scrollToAndHighlightMessage,
                                      onReact: (emoji) {
                                        chatProvider.reactToMessage(
                                          connectionId:
                                              currentConn.connectionId,
                                          messageId: msg.id,
                                          emoji: emoji,
                                        );
                                      },
                                      onReply: () {
                                        chatProvider.setReplyingTo(msg);
                                      },
                                      onDelete: () {
                                        ChatReactionBarWidget.showDeleteDialog(
                                          context: context,
                                          isMe: isMe,
                                          messageTimestamp: msg.timestamp,
                                          isAlreadyDeleted: msg.isDeleted,
                                          onDeleteForEveryone: () {
                                            if (group.albumMessages != null) {
                                              for (final m
                                                  in group.albumMessages!) {
                                                chatProvider
                                                    .deleteMessageForEveryone(
                                                  connectionId:
                                                      currentConn.connectionId,
                                                  messageId: m.id,
                                                );
                                              }
                                            } else {
                                              chatProvider
                                                  .deleteMessageForEveryone(
                                                connectionId:
                                                    currentConn.connectionId,
                                                messageId: msg.id,
                                              );
                                            }
                                          },
                                          onDeleteForMe: () {
                                            if (group.albumMessages != null) {
                                              for (final m
                                                  in group.albumMessages!) {
                                                chatProvider.deleteMessageForMe(
                                                  connectionId:
                                                      currentConn.connectionId,
                                                  messageId: m.id,
                                                );
                                              }
                                            } else {
                                              chatProvider.deleteMessageForMe(
                                                connectionId:
                                                    currentConn.connectionId,
                                                messageId: msg.id,
                                              );
                                            }
                                          },
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              );
                            },
                          );
                        },
                      ),
              ),
            ),

            // 2. Floating Top Header Island Pods (Frosted Glass Dynamic Island)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _isSearching
                  ? _buildSearchAppBar()
                  : _buildAppBar(
                      context,
                      currentConn,
                      myUid,
                      otherUid,
                      otherName,
                      otherPhoto,
                      _smoothedIsOtherOnline,
                      isOtherTyping,
                    ),
            ),

            // 3. Floating Bottom Island (Typing Bar, Reply Preview, Emoji Panel)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Disappearing Messages Active Alert Pill
                    if (currentConn.hasDisappearingMessages)
                      GestureDetector(
                        onTap: () => _showDisappearingMessagesSheet(context, currentConn),
                        child: Container(
                          margin: const EdgeInsets.only(top: 8, bottom: 4),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.amber.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: Colors.amber.withValues(alpha: 0.35)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.timer_outlined,
                                  color: Colors.amber, size: 13),
                              const SizedBox(width: 5),
                              Text(
                                "Disappearing messages on (${currentConn.disappearingTimerHours == 24 ? '24h' : (currentConn.disappearingTimerHours == 168 ? '7d' : (currentConn.disappearingTimerHours == 2160 ? '90d' : '${currentConn.disappearingTimerHours}h'))}) • Tap to change",
                                style: const TextStyle(
                                    color: Colors.amber, fontSize: 11.0, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      ),

                    // Blocked Banner, Connection Request Action Bar, or Normal Chat Input + Emoji Panel
                    if (currentConn.isBlockedByMe(myUid))
                      _buildBlockedByMeBottomBanner(
                          context, currentConn, otherUid, otherName)
                    else if (currentConn.isBlockedByOther(myUid))
                      _buildBlockedByOtherBottomBanner(context, otherName)
                    else if (currentConn.isPending)
                      _buildConnectionRequestBottomBanner(
                          context, currentConn, myUid, otherName)
                    else
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ChatInputBarWidget(
                            chatId: currentConn.connectionId,
                            currentTheme: currentTheme,
                            controller: _textController,
                            focusNode: _inputFocusNode,
                            replyMessage: chatProvider.replyingToMessage,
                            onCancelReply: () => chatProvider.clearReplyingTo(),
                            onTapReply: chatProvider.replyingToMessage != null
                                ? () => _scrollToAndHighlightMessage(
                                    chatProvider.replyingToMessage!.id)
                                : null,
                            isEmojiPickerOpen: shouldShowEmoji,
                            onCloseEmojiPicker: () => _closeEmojiPicker(),
                            onToggleEmojiPicker: () {
                              if (_showEmojiPicker) {
                                _closeEmojiPicker(requestKeyboardFocus: true);
                              } else {
                                _openEmojiPicker();
                              }
                            },
                            onWatchTogether: () => _showWatchTogetherSheet(
                                context, otherUid, otherName),
                            onSendText: (text) =>
                                _handleSendText(otherUid, text),
                            onSendLocation: (lat, lng, {address, locationName}) =>
                                _handleSendLocation(otherUid, lat, lng,
                                    address: address, locationName: locationName),
                            onSendAudio: (audioBytes, durationSecs, {caption}) {
                              final myUid = auth.userModel.uid;
                              final canonicalConnId = (myUid.isNotEmpty && otherUid.isNotEmpty && myUid != otherUid)
                                  ? DirectConnectionModel.getCanonicalId(myUid, otherUid)
                                  : DirectConnectionModel.canonicalize(currentConn.connectionId);
                              chatProvider.sendAudioMessage(
                                connectionId: canonicalConnId,
                                receiverId: otherUid,
                                audioBytes: audioBytes,
                                durationSeconds: durationSecs,
                                caption: caption,
                              );
                              Future.delayed(
                                  const Duration(milliseconds: 100),
                                  _scrollToBottom);
                            },
                            onSendMediaBatch: (paths, caption, {ephemeralViewSeconds}) {
                              final myUid = auth.userModel.uid;
                              final canonicalConnId = (myUid.isNotEmpty && otherUid.isNotEmpty && myUid != otherUid)
                                  ? DirectConnectionModel.getCanonicalId(myUid, otherUid)
                                  : DirectConnectionModel.canonicalize(currentConn.connectionId);
                              chatProvider.sendMultipleImages(
                                connectionId: canonicalConnId,
                                receiverId: otherUid,
                                filePaths: paths,
                                caption: caption,
                                ephemeralViewSeconds: ephemeralViewSeconds,
                              );
                              Future.delayed(
                                  const Duration(milliseconds: 100),
                                  _scrollToBottom);
                            },
                            onContentInserted: (content) async {
                              Uint8List? bytes = content.data;
                              if (bytes == null || bytes.isEmpty) {
                                if (content.uri.isNotEmpty) {
                                  try {
                                    final uri = Uri.tryParse(content.uri);
                                    if (uri != null && uri.scheme == 'file') {
                                      bytes = await File(uri.toFilePath()).readAsBytes();
                                    } else if (File(content.uri).existsSync()) {
                                      bytes = await File(content.uri).readAsBytes();
                                    }
                                  } catch (e) {
                                    debugPrint("Error reading keyboard content: $e");
                                  }
                                }
                              }

                              if (bytes != null && bytes.isNotEmpty) {
                                HapticFeedback.lightImpact();
                                chatProvider.sendStickerOrRichContent(
                                  connectionId: canonicalConnId,
                                  receiverId: otherUid,
                                  bytes: bytes,
                                  mimeType: content.mimeType,
                                );
                                Future.delayed(
                                    const Duration(milliseconds: 100),
                                    _scrollToBottom);
                              }
                            },
                            onPickGalleryImage: () {
                              chatProvider.sendImage(
                                connectionId: canonicalConnId,
                                receiverId: otherUid,
                                source: ImageSource.gallery,
                              );
                            },
                            onPickCameraImage: () {
                              chatProvider.sendImage(
                                connectionId: canonicalConnId,
                                receiverId: otherUid,
                                source: ImageSource.camera,
                              );
                            },
                            onPickVideo: () async {
                              final err = await chatProvider.sendVideo(
                                connectionId: canonicalConnId,
                                receiverId: otherUid,
                                source: ImageSource.gallery,
                              );
                              if (err != null && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    backgroundColor: AppColors.danger,
                                    content: Text(err),
                                  ),
                                );
                              }
                            },
                            onTypingChanged: (isTyping) {
                              chatProvider.setTyping(
                                canonicalConnId,
                                isTyping,
                                isUser1: currentConn.user1Id == myUid,
                              );
                            },
                          ),
                          AnimatedSize(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            child: shouldShowEmoji
                                ? ChatEmojiPickerPanel(
                                    controller: _textController,
                                    onStickerSelected: (sticker) {
                                      HapticFeedback.lightImpact();
                                      chatProvider.sendStickerMedia(
                                        connectionId: canonicalConnId,
                                        receiverId: otherUid,
                                        stickerUrl: sticker.url,
                                        stickerName: sticker.name,
                                        isAnimated: sticker.isAnimated,
                                      );
                                      Future.delayed(
                                          const Duration(milliseconds: 100),
                                          _scrollToBottom);
                                    },
                                    onGifSelected: (gif) {
                                      HapticFeedback.lightImpact();
                                      chatProvider.sendGifMedia(
                                        connectionId: canonicalConnId,
                                        receiverId: otherUid,
                                        gifUrl: gif.url,
                                        gifTitle: gif.title,
                                      );
                                      Future.delayed(
                                          const Duration(milliseconds: 100),
                                          _scrollToBottom);
                                    },
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),

            // 4. Floating Scroll-To-Bottom (Recent Chats) Button
            Positioned(
              right: 16,
              bottom: (currentConn.isPending ? 104.0 : 80.0) +
                  (chatProvider.replyingToMessage != null ? 52.0 : 0.0) +
                  (currentConn.hasDisappearingMessages ? 42.0 : 0.0) +
                  (shouldShowEmoji ? 310.0 : 0.0) +
                  bottomSafeArea +
                  8.0,
              child: ValueListenableBuilder<bool>(
                valueListenable: _showScrollToBottomBtn,
                builder: (context, show, child) {
                  if (!show) return const SizedBox.shrink();
                  return child!;
                },
                child: _buildScrollToBottomFloatingButton(),
              ),
            ),
          ],
        ),
      ),
    ),
  );
},
),
);
  }

  Widget _buildScrollToBottomFloatingButton() {
    return AnimatedBuilder(
      animation: ChatThemeService.instance,
      builder: (context, _) {
        final currentTheme = _screenTheme;
        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _scrollToBottom,
            borderRadius: BorderRadius.circular(24),
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [
                    currentTheme.podBackground,
                    currentTheme.isLight ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(
                  color: currentTheme.accentColor.withValues(alpha: 0.5),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: currentTheme.isLight
                        ? const Color(0x180A1128)
                        : Colors.black.withValues(alpha: 0.5),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                  BoxShadow(
                    color: currentTheme.accentColor.withValues(alpha: 0.3),
                    blurRadius: 10,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: Center(
                child: Icon(
                  Icons.keyboard_double_arrow_down_rounded,
                  color: currentTheme.accentColor,
                  size: 24,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildConnectionRequestBottomBanner(
    BuildContext context,
    DirectConnectionModel currentConn,
    String myUid,
    String otherName,
  ) {
    final currentTheme = _screenTheme;
    final isIncoming = currentConn.isIncomingRequest(myUid);

    if (isIncoming) {
      return Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: currentTheme.podBackground,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.35)),
          boxShadow: [
            BoxShadow(
              color: currentTheme.isLight
                  ? const Color(0x120A1128)
                  : const Color(0xFF6366F1).withValues(alpha: 0.15),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.person_add_rounded, color: Color(0xFF818CF8), size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Connection Request from $otherName",
                        style: TextStyle(
                          color: currentTheme.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "Accept to enable encrypted messaging and calling.",
                        style: TextStyle(color: currentTheme.textSecondary, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      elevation: 0,
                    ),
                    onPressed: () async {
                      await context.read<DirectChatProvider>().acceptConnectionRequest(currentConn.connectionId);
                    },
                    icon: const Icon(Icons.check_circle_rounded, size: 18),
                    label: const Text(
                      "Accept Request",
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFEF4444),
                    side: BorderSide(color: const Color(0xFFEF4444).withValues(alpha: 0.5)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 16),
                  ),
                  onPressed: () async {
                    await context.read<DirectChatProvider>().declineConnectionRequest(currentConn.connectionId);
                    if (context.mounted) Navigator.of(context).pop();
                  },
                  child: const Text(
                    "Decline",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: currentTheme.podBackground,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: currentTheme.podBorder),
        boxShadow: [
          BoxShadow(
            color: currentTheme.isLight
                ? const Color(0x120A1128)
                : Colors.black.withValues(alpha: 0.25),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.hourglass_top_rounded, color: Color(0xFFF59E0B), size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Connection Request Pending",
                  style: TextStyle(color: currentTheme.textPrimary, fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  "Waiting for $otherName to accept your request.",
                  style: TextStyle(color: currentTheme.textSecondary, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildSearchAppBar() {
    return PreferredSize(
      preferredSize: const Size.fromHeight(60),
      child: AnimatedBuilder(
        animation: ChatThemeService.instance,
        builder: (context, _) {
          final currentTheme = _screenTheme;
          final isLight = currentTheme.isLight;
          return Container(
            decoration: BoxDecoration(
              color: isLight
                  ? const Color(0xFFFAF7F2)
                  : currentTheme.podBackground,
              border: Border(
                bottom: BorderSide(
                  color: isLight
                      ? const Color(0xFFEDE8DE)
                      : currentTheme.podBorder.withValues(alpha: 0.6),
                  width: 0.8,
                ),
              ),
              boxShadow: [
                BoxShadow(
                  color: isLight
                      ? const Color(0x0A000000)
                      : Colors.black.withValues(alpha: 0.25),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: SafeArea(
              bottom: false,
              child: Container(
                height: 56,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: isLight
                        ? const Color(0xFFF1F5F9)
                        : currentTheme.podBackground,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: currentTheme.podBorder,
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: Icon(Icons.arrow_back_rounded,
                            color: currentTheme.textPrimary, size: 22),
                        onPressed: () {
                          setState(() {
                            _isSearching = false;
                            _searchQuery = '';
                            _searchController.clear();
                          });
                        },
                      ),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          autofocus: true,
                          style: TextStyle(
                              color: currentTheme.textPrimary, fontSize: 14.5),
                          cursorColor: currentTheme.accentColor,
                          decoration: InputDecoration(
                            hintText: "Search messages...",
                            hintStyle: TextStyle(
                                color: currentTheme.textSecondary, fontSize: 14.5),
                            border: InputBorder.none,
                          ),
                          onChanged: (val) {
                            setState(() {
                              _searchQuery = val;
                            });
                          },
                        ),
                      ),
                      if (_searchQuery.isNotEmpty)
                        IconButton(
                          icon: Icon(Icons.clear_rounded,
                              color: currentTheme.textSecondary, size: 20),
                          onPressed: () {
                            setState(() {
                              _searchQuery = '';
                              _searchController.clear();
                            });
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  PreferredSizeWidget _buildScreenshotStyleAppBar({
    required BuildContext context,
    required DirectConnectionModel currentConn,
    required String myUid,
    required String otherUid,
    required String otherName,
    required String otherPhoto,
    required bool isOnline,
    required bool isTyping,
    required bool isMuted,
  }) {
    final currentTheme = _screenTheme;
    final isLight = currentTheme.isLight;

    return PreferredSize(
      preferredSize: const Size.fromHeight(64),
      child: Container(
        decoration: BoxDecoration(
          color: isLight
              ? const Color(0xFFFAF7F2).withValues(alpha: 0.96)
              : currentTheme.podBackground.withValues(alpha: 0.96),
          border: Border(
            bottom: BorderSide(
              color: isLight
                  ? const Color(0xFFEDE8DE)
                  : currentTheme.podBorder.withValues(alpha: 0.6),
              width: 0.8,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: isLight
                  ? const Color(0x0A000000)
                  : Colors.black.withValues(alpha: 0.25),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: SafeArea(
          bottom: false,
          child: Container(
            height: 60,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                // 1. Back Arrow
                if (!widget.isEmbedded)
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        child: Icon(Icons.arrow_back_rounded,
                            color: currentTheme.textPrimary, size: 22),
                      ),
                    ),
                  ),
                if (!widget.isEmbedded) const SizedBox(width: 4),

                // 2. Avatar with Online Green Dot & Active Typing Ring
                GestureDetector(
                  onTap: () {
                    ChatProfileDetailScreen.show(
                      context,
                      connection: currentConn,
                      myUid: myUid,
                      onOpenWatchParty: () =>
                          _showWatchTogetherSheet(context, otherUid, otherName),
                    );
                  },
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: isLight
                            ? const Color(0xFFE5E7EB)
                            : currentTheme.accentColor.withValues(alpha: 0.2),
                        backgroundImage: (otherPhoto.trim().isNotEmpty &&
                                (otherPhoto.trim().startsWith('http://') ||
                                    otherPhoto.trim().startsWith('https://')))
                            ? CachedNetworkImageProvider(otherPhoto.trim())
                            : null,
                        child: (!otherPhoto.trim().isNotEmpty ||
                                (!otherPhoto.trim().startsWith('http://') &&
                                    !otherPhoto.trim().startsWith('https://')))
                            ? Text(
                                otherName.isNotEmpty ? otherName[0].toUpperCase() : 'U',
                                style: TextStyle(
                                  color: isLight
                                      ? const Color(0xFF374151)
                                      : currentTheme.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              )
                            : null,
                      ),
                      if (isOnline)
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            width: 11,
                            height: 11,
                            decoration: BoxDecoration(
                              color: const Color(0xFF22C55E),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isLight
                                    ? Colors.white
                                    : currentTheme.podBackground,
                                width: 2.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF22C55E).withValues(alpha: 0.6),
                                  blurRadius: 4,
                                  spreadRadius: 0.5,
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),

                // 3. Name & Status Column
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      ChatProfileDetailScreen.show(
                        context,
                        connection: currentConn,
                        myUid: myUid,
                        onOpenWatchParty: () =>
                            _showWatchTogetherSheet(context, otherUid, otherName),
                      );
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                otherName,
                                style: TextStyle(
                                  color: currentTheme.textPrimary,
                                  fontSize: 16.0,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (isMuted) ...[
                              const SizedBox(width: 4),
                              Icon(Icons.volume_off_rounded,
                                  size: 13, color: currentTheme.textSecondary),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        ChatHeaderStatusTicker(
                          isOnline: isOnline,
                          isTyping: isTyping,
                          formattedLastSeen: currentConn.getFormattedLastSeen(myUid),
                          onlineColor: const Color(0xFF22C55E),
                          typingColor: currentTheme.accentColor,
                          textSecondaryColor: isLight ? const Color(0xFF64748B) : currentTheme.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),

                // 4. Structured Actions Cluster: Voice Call, Video Call, 3-Dots Menu
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildHeaderStructuredButton(
                      context: context,
                      icon: Icons.call_rounded,
                      iconSize: 18.5,
                      tooltip: "Voice Call",
                      currentTheme: currentTheme,
                      onTap: () {
                        if (currentConn.isBlockedByMe(myUid) ||
                            currentConn.isBlockedByOther(myUid)) {
                          return;
                        }
                        _startCall(context, otherUid, otherName, otherPhoto,
                            DirectCallType.audio);
                      },
                    ),
                    const SizedBox(width: 6),
                    _buildHeaderStructuredButton(
                      context: context,
                      icon: Icons.videocam_rounded,
                      iconSize: 20.5,
                      tooltip: "Video Call",
                      currentTheme: currentTheme,
                      onTap: () {
                        if (currentConn.isBlockedByMe(myUid) ||
                            currentConn.isBlockedByOther(myUid)) {
                          return;
                        }
                        _startCall(context, otherUid, otherName, otherPhoto,
                            DirectCallType.video);
                      },
                    ),
                    const SizedBox(width: 6),
                    Theme(
                      data: Theme.of(context).copyWith(
                        dividerColor: currentTheme.podBorder,
                      ),
                      child: PopupMenuButton<String>(
                        tooltip: "More options",
                        offset: const Offset(0, 48),
                        color: isLight ? Colors.white : currentTheme.podBackground,
                        elevation: 8,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(
                            color: isLight
                                ? const Color(0xFFE5E7EB)
                                : currentTheme.podBorder,
                          ),
                        ),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: isLight
                                ? const Color(0xFFF1F5F9).withValues(alpha: 0.85)
                                : currentTheme.podBorder.withValues(alpha: 0.28),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: isLight
                                  ? const Color(0xFFE2E8F0)
                                  : Colors.white.withValues(alpha: 0.08),
                              width: 0.9,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.more_vert_rounded,
                            color: currentTheme.textPrimary,
                            size: 19,
                          ),
                        ),
                        onSelected: (value) {
                          switch (value) {
                            case 'search':
                              setState(() => _isSearching = true);
                              break;
                            case 'wallpaper':
                              ChatThemePickerSheet.show(context, chatId: currentConn.connectionId, chatName: otherName);
                              break;
                            case 'privacy':
                              ChatPrivacySettingsSheet.show(context);
                              break;
                            case 'disappearing':
                              _showDisappearingMessagesSheet(
                                  context, currentConn);
                              break;
                            case 'watch_party':
                              _showWatchTogetherSheet(
                                  context, otherUid, otherName);
                              break;
                            case 'mute':
                              _showMuteOptionsSheet(
                                  context, currentConn.connectionId);
                              break;
                            case 'clear_history':
                              _showClearHistoryDialog(
                                  context, currentConn.connectionId);
                              break;
                            case 'block_user':
                              _showBlockUserDialog(context, currentConn,
                                  otherUid, otherName);
                              break;
                            case 'unblock_user':
                              _showUnblockUserDialog(context, currentConn,
                                  otherUid, otherName);
                              break;
                            case 'delete_chat':
                              _showDeleteChatDialog(context,
                                  currentConn.connectionId, otherName);
                              break;
                          }
                        },
                        itemBuilder: (ctx) => [
                          PopupMenuItem<String>(
                            value: 'search',
                            height: 44,
                            child: Row(
                              children: [
                                Icon(Icons.search_rounded,
                                    color: currentTheme.textSecondary, size: 20),
                                const SizedBox(width: 12),
                                Text("Search in chat",
                                    style: TextStyle(
                                        color: currentTheme.textPrimary,
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w500)),
                              ],
                            ),
                          ),
                          PopupMenuItem<String>(
                            value: 'disappearing',
                            height: 44,
                            child: Row(
                              children: [
                                const Icon(Icons.timer_outlined,
                                    color: Color(0xFFF59E0B), size: 20),
                                const SizedBox(width: 12),
                                Text(
                                  currentConn.hasDisappearingMessages
                                      ? "Disappearing messages (${currentConn.disappearingTimerHours == 24 ? '24h' : (currentConn.disappearingTimerHours == 168 ? '7d' : '${currentConn.disappearingTimerHours}h')})"
                                      : "Disappearing messages",
                                  style: TextStyle(
                                      color: currentTheme.textPrimary,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w500),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuItem<String>(
                            value: 'privacy',
                            height: 44,
                            child: Row(
                              children: [
                                const Icon(Icons.security_rounded,
                                    color: Color(0xFF38BDF8), size: 20),
                                const SizedBox(width: 12),
                                Text("Privacy & Online Status",
                                    style: TextStyle(
                                        color: currentTheme.textPrimary,
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w500)),
                              ],
                            ),
                          ),
                          PopupMenuItem<String>(
                            value: 'wallpaper',
                            height: 44,
                            child: Row(
                              children: [
                                Icon(Icons.wallpaper_rounded,
                                    color: currentTheme.accentColor, size: 20),
                                const SizedBox(width: 12),
                                Text("Theme & Wallpaper",
                                    style: TextStyle(
                                        color: currentTheme.textPrimary,
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w500)),
                              ],
                            ),
                          ),
                          PopupMenuItem<String>(
                            value: 'watch_party',
                            height: 44,
                            child: Row(
                              children: [
                                Icon(Icons.movie_creation_outlined,
                                    color: currentTheme.accentColor, size: 20),
                                const SizedBox(width: 12),
                                Text("Watch Party 🎬",
                                    style: TextStyle(
                                        color: currentTheme.accentColor,
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                          PopupMenuItem<String>(
                            value: 'mute',
                            height: 44,
                            child: Row(
                              children: [
                                Icon(
                                    isMuted
                                        ? Icons.notifications_active_rounded
                                        : Icons.notifications_off_rounded,
                                    color: currentTheme.textSecondary,
                                    size: 20),
                                const SizedBox(width: 12),
                                Text(isMuted ? "Unmute" : "Mute notifications",
                                    style: TextStyle(
                                        color: currentTheme.textPrimary,
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w500)),
                              ],
                            ),
                          ),
                          PopupMenuItem<String>(
                            value: 'clear_history',
                            height: 44,
                            child: Row(
                              children: [
                                Icon(Icons.cleaning_services_rounded,
                                    color: currentTheme.textSecondary, size: 20),
                                const SizedBox(width: 12),
                                Text("Clear chat",
                                    style: TextStyle(
                                        color: currentTheme.textPrimary,
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w500)),
                              ],
                            ),
                          ),
                          const PopupMenuDivider(height: 1),
                          if (currentConn.isBlockedByMe(myUid))
                            const PopupMenuItem<String>(
                              value: 'unblock_user',
                              height: 44,
                              child: Row(
                                children: [
                                  Icon(Icons.lock_open_rounded,
                                      color: Color(0xFF10B981), size: 20),
                                  SizedBox(width: 12),
                                  Text("Unblock Contact",
                                      style: TextStyle(
                                          color: Color(0xFF10B981),
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w500)),
                                ],
                              ),
                            )
                          else
                            const PopupMenuItem<String>(
                              value: 'block_user',
                              height: 44,
                              child: Row(
                                children: [
                                  Icon(Icons.block_rounded,
                                      color: Color(0xFFEF4444), size: 20),
                                  SizedBox(width: 12),
                                  Text("Block Contact",
                                      style: TextStyle(
                                          color: Color(0xFFEF4444),
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w500)),
                                ],
                              ),
                            ),
                          const PopupMenuItem<String>(
                            value: 'delete_chat',
                            height: 44,
                            child: Row(
                              children: [
                                Icon(Icons.delete_outline_rounded,
                                    color: Color(0xFFEF4444), size: 20),
                                SizedBox(width: 12),
                                Text("Delete Chat",
                                    style: TextStyle(
                                        color: Color(0xFFEF4444),
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w500)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderStructuredButton({
    required BuildContext context,
    required IconData icon,
    required double iconSize,
    required String tooltip,
    required ChatThemeModel currentTheme,
    required VoidCallback onTap,
  }) {
    final isLight = currentTheme.isLight;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        borderRadius: BorderRadius.circular(11),
        child: Tooltip(
          message: tooltip,
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: isLight
                  ? const Color(0xFFF1F5F9).withValues(alpha: 0.85)
                  : currentTheme.podBorder.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: isLight
                    ? const Color(0xFFE2E8F0)
                    : Colors.white.withValues(alpha: 0.08),
                width: 0.9,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              icon,
              color: currentTheme.textPrimary,
              size: iconSize,
            ),
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    DirectConnectionModel currentConn,
    String myUid,
    String otherUid,
    String otherName,
    String otherPhoto,
    bool isOnline,
    bool isTyping,
  ) {
    final chatProvider = context.watch<DirectChatProvider>();
    final isMuted = chatProvider.isChatMuted(currentConn.connectionId);

    return _buildScreenshotStyleAppBar(
      context: context,
      currentConn: currentConn,
      myUid: myUid,
      otherUid: otherUid,
      otherName: otherName,
      otherPhoto: otherPhoto,
      isOnline: isOnline,
      isTyping: isTyping,
      isMuted: isMuted,
    );
  }

  Widget _buildBlockedByMeBottomBanner(
    BuildContext context,
    DirectConnectionModel currentConn,
    String otherUid,
    String otherName,
  ) {
    final currentTheme = _screenTheme;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: currentTheme.podBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.35)),
        boxShadow: [
          BoxShadow(
            color: currentTheme.isLight
                ? const Color(0x140A1128)
                : Colors.black.withValues(alpha: 0.3),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFEF4444).withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.block_rounded, color: Color(0xFFEF4444), size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "You blocked this contact",
                  style: TextStyle(
                    color: currentTheme.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                  ),
                ),
                Text(
                  "Unblock to send messages or calls",
                  style: TextStyle(
                    color: currentTheme.textSecondary,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            ),
            onPressed: () => _showUnblockUserDialog(
                context, currentConn, otherUid, otherName),
            child: const Text("Unblock",
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          ),
        ],
      ),
    );
  }

  Widget _buildBlockedByOtherBottomBanner(
    BuildContext context,
    String otherName,
  ) {
    final currentTheme = _screenTheme;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: currentTheme.podBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: currentTheme.podBorder),
        boxShadow: [
          BoxShadow(
            color: currentTheme.isLight
                ? const Color(0x140A1128)
                : Colors.black.withValues(alpha: 0.3),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.lock_outline_rounded, color: currentTheme.textSecondary, size: 18),
          const SizedBox(width: 8),
          Text(
            "You cannot reply to this conversation",
            style: TextStyle(
              color: currentTheme.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  void _showBlockUserDialog(BuildContext context,
      DirectConnectionModel currentConn, String otherUid, String otherName) {
    final currentTheme = _screenTheme;
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: currentTheme.isLight ? Colors.white : const Color(0xFF1E293B),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.block_rounded,
                    color: Color(0xFFEF4444), size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text("Block $otherName?",
                    style: TextStyle(
                        color: currentTheme.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 16.5)),
              ),
            ],
          ),
          content: Text(
            "Blocked contacts will no longer be able to call you or send you messages. They won't be notified that you blocked them.",
            style: TextStyle(color: currentTheme.textSecondary, fontSize: 13.5, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text("Cancel",
                  style: TextStyle(
                      color: currentTheme.textSecondary, fontWeight: FontWeight.bold)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () async {
                Navigator.of(ctx).pop();
                final success = await context
                    .read<DirectChatProvider>()
                    .blockUser(
                      connectionId: currentConn.connectionId,
                      otherUid: otherUid,
                    );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: success
                          ? const Color(0xFFEF4444)
                          : AppColors.danger,
                      content: Text(success
                          ? "🚫 $otherName has been blocked"
                          : "Failed to block user"),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                }
              },
              child: const Text("Block",
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  void _showUnblockUserDialog(BuildContext context,
      DirectConnectionModel currentConn, String otherUid, String otherName) {
    final currentTheme = _screenTheme;
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: currentTheme.isLight ? Colors.white : const Color(0xFF1E293B),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.lock_open_rounded,
                    color: Color(0xFF10B981), size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text("Unblock $otherName?",
                    style: TextStyle(
                        color: currentTheme.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 16.5)),
              ),
            ],
          ),
          content: Text(
            "$otherName will be able to send you messages and make calls again.",
            style: TextStyle(color: currentTheme.textSecondary, fontSize: 13.5, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text("Cancel",
                  style: TextStyle(
                      color: currentTheme.textSecondary, fontWeight: FontWeight.bold)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () async {
                Navigator.of(ctx).pop();
                final success = await context
                    .read<DirectChatProvider>()
                    .unblockUser(
                      connectionId: currentConn.connectionId,
                      otherUid: otherUid,
                    );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: success
                          ? const Color(0xFF10B981)
                          : AppColors.danger,
                      content: Text(success
                          ? "🔓 $otherName unblocked"
                          : "Failed to unblock user"),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                }
              },
              child: const Text("Unblock",
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  Widget _buildEmptyChatState(String otherName) {
    return AnimatedBuilder(
      animation: ChatThemeService.instance,
      builder: (context, _) {
        final currentTheme = _screenTheme;
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                        blurRadius: 20,
                      ),
                    ],
                  ),
                  child: const Icon(Icons.lock_rounded, color: Colors.white, size: 32),
                ),
                const SizedBox(height: 16),
                Text(
                  "Chat with $otherName is\nEnd-to-End Encrypted 🔒",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: currentTheme.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  "Messages and calls are secured with AES-256 encryption. No one outside of this chat can read or listen to them.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: currentTheme.textSecondary,
                    fontSize: 11.5,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ChatDisplayGroup {
  final DirectChatMessageModel primaryMessage;
  final List<DirectChatMessageModel>? albumMessages;

  const _ChatDisplayGroup({
    required this.primaryMessage,
    this.albumMessages,
  });
}

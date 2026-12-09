import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import '../../../services/voice_recorder_service.dart';
import '../../../services/chat_theme_service.dart';
import '../../../models/direct_chat_message_model.dart';
import 'chat_attachment_picker_sheet.dart';
import 'chat_reply_preview_bar.dart';

class ChatInputBarWidget extends StatefulWidget {
  final TextEditingController controller;
  final Function(String text) onSendText;
  final Function(List<int> audioBytes, int durationSeconds, {String? caption}) onSendAudio;
  final VoidCallback onPickGalleryImage;
  final VoidCallback onPickCameraImage;
  final VoidCallback onPickVideo;
  final Function(bool isTyping) onTypingChanged;
  final FocusNode? focusNode;
  final VoidCallback? onCloseEmojiPicker;
  final bool isEmojiPickerOpen;
  final VoidCallback? onToggleEmojiPicker;
  final VoidCallback? onWatchTogether;
  final Function(List<String> paths, String caption, {int? ephemeralViewSeconds})? onSendMediaBatch;
  final Function(double latitude, double longitude, {String? address, String? locationName})? onSendLocation;
  final Function(KeyboardInsertedContent content)? onContentInserted;
  final DirectChatMessageModel? replyMessage;
  final VoidCallback? onCancelReply;
  final VoidCallback? onTapReply;
  final String? chatId;
  final ChatThemeModel? currentTheme;

  const ChatInputBarWidget({
    super.key,
    required this.controller,
    required this.onSendText,
    required this.onSendAudio,
    required this.onPickGalleryImage,
    required this.onPickCameraImage,
    required this.onPickVideo,
    required this.onTypingChanged,
    this.focusNode,
    this.onCloseEmojiPicker,
    this.isEmojiPickerOpen = false,
    this.onToggleEmojiPicker,
    this.onWatchTogether,
    this.onSendMediaBatch,
    this.onSendLocation,
    this.onContentInserted,
    this.replyMessage,
    this.onCancelReply,
    this.onTapReply,
    this.chatId,
    this.currentTheme,
  });

  @override
  State<ChatInputBarWidget> createState() => _ChatInputBarWidgetState();
}

class _ChatInputBarWidgetState extends State<ChatInputBarWidget>
    with TickerProviderStateMixin {
  bool _hasText = false;
  bool _isCurrentlyTyping = false;
  bool _isSendPressed = false;
  Timer? _typingDebounceTimer;
  DateTime? _lastTypingSignalSentTime;

  // 🎙️ Voice Recording State
  bool _isRecordingVoice = false;
  bool _isLocked = false;
  bool _isPaused = false;
  bool _isCancelHovered = false;
  int _recordMs = 0;
  Timer? _recordTimer;
  double _dragOffsetX = 0.0;
  Offset _pointerDownPos = Offset.zero;
  DateTime? _pointerDownTime;

  // 🎵 Attached Voice Note State (WhatsApp/Telegram style)
  List<int>? _attachedAudioBytes;
  int _attachedAudioDurationSecs = 0;
  String? _attachedAudioPath;
  VideoPlayerController? _previewPlayerController;
  bool _isPreviewPlaying = false;
  Duration _previewCurrentPosition = Duration.zero;

  // Animations
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  late AnimationController _rippleController;
  late Animation<double> _rippleScaleAnimation;
  late Animation<double> _rippleOpacityAnimation;

  late AnimationController _lockChevronController;
  late Animation<double> _lockChevronAnimation;

  late AnimationController _sendAnimController;
  late Animation<double> _sendScaleAnim;
  late Animation<Offset> _sendOffsetAnim;

  late final FocusNode _inputFocusNode;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
    widget.controller.addListener(_handleTextChange);

    // Desktop/Physical Keyboard: Enter to Send, Shift+Enter for Newline
    _inputFocusNode = widget.focusNode ?? FocusNode(onKeyEvent: (node, event) {
      if (event is KeyDownEvent &&
          (event.logicalKey == LogicalKeyboardKey.enter ||
              event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
        final isShiftPressed = HardwareKeyboard.instance.isShiftPressed;
        final isCtrlPressed = HardwareKeyboard.instance.isControlPressed;

        if (!isShiftPressed && !isCtrlPressed) {
          if (widget.controller.text.trim().isNotEmpty || _attachedAudioBytes != null) {
            _handleSend();
            return KeyEventResult.handled;
          }
          return KeyEventResult.handled;
        } else {
          // Insert newline at cursor
          final val = widget.controller.value;
          final text = val.text;
          final sel = val.selection;
          final start = sel.start >= 0 ? sel.start : text.length;
          final end = sel.end >= 0 ? sel.end : text.length;
          final newText = text.replaceRange(start, end, '\n');
          widget.controller.value = TextEditingValue(
            text: newText,
            selection: TextSelection.collapsed(offset: start + 1),
          );
          return KeyEventResult.handled;
        }
      }
      return KeyEventResult.ignored;
    });
    _inputFocusNode.addListener(() {
      if (_inputFocusNode.hasFocus) {
        widget.onCloseEmojiPicker?.call();
      }
    });

    // Blinking live red dot (started on record)
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );

    _pulseAnimation = Tween<double>(begin: 0.8, end: 1.25).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    // Expanding blue ripples behind mic button (started on hold)
    _rippleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    _rippleScaleAnimation = Tween<double>(begin: 1.0, end: 2.3).animate(
      CurvedAnimation(parent: _rippleController, curve: Curves.easeOutCubic),
    );

    _rippleOpacityAnimation = Tween<double>(begin: 0.65, end: 0.0).animate(
      CurvedAnimation(parent: _rippleController, curve: Curves.easeOutCubic),
    );

    // Bouncing chevron for lock hint (started on hold)
    _lockChevronController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    _lockChevronAnimation = Tween<double>(begin: 0.0, end: -6.0).animate(
      CurvedAnimation(parent: _lockChevronController, curve: Curves.easeInOut),
    );

    // 🚀 Send transaction micro-animation
    _sendAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );

    _sendScaleAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 0.72).chain(CurveTween(curve: Curves.easeInQuad)),
        weight: 35,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.72, end: 1.0).chain(CurveTween(curve: Curves.elasticOut)),
        weight: 65,
      ),
    ]).animate(_sendAnimController);

    _sendOffsetAnim = TweenSequence<Offset>([
      TweenSequenceItem(
        tween: Tween<Offset>(begin: Offset.zero, end: const Offset(3.5, -3.5)).chain(CurveTween(curve: Curves.easeOut)),
        weight: 40,
      ),
      TweenSequenceItem(
        tween: Tween<Offset>(begin: const Offset(3.5, -3.5), end: Offset.zero).chain(CurveTween(curve: Curves.elasticOut)),
        weight: 60,
      ),
    ]).animate(_sendAnimController);

    // ⚡ Pre-warm attachment picker media in background so tapping '+' is 0ms instant
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(ChatAttachmentPickerSheet.preloadMedia());
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleTextChange);
    if (widget.focusNode == null) {
      _inputFocusNode.dispose();
    }
    _typingDebounceTimer?.cancel();
    _recordTimer?.cancel();
    _pulseController.dispose();
    _rippleController.dispose();
    _lockChevronController.dispose();
    _sendAnimController.dispose();
    _disposePreviewPlayer();
    if (_isRecordingVoice) {
      VoiceRecorderService.cancelRecording();
    }
    super.dispose();
  }

  void _disposePreviewPlayer() {
    _previewPlayerController?.removeListener(_previewPlayerListener);
    _previewPlayerController?.pause();
    _previewPlayerController?.dispose();
    _previewPlayerController = null;
    _isPreviewPlaying = false;
    _previewCurrentPosition = Duration.zero;
  }

  void _previewPlayerListener() {
    if (!mounted || _previewPlayerController == null) return;
    final pos = _previewPlayerController!.value.position;
    final dur = _previewPlayerController!.value.duration;
    final isPlaying = _previewPlayerController!.value.isPlaying;

    if (pos >= dur && dur > Duration.zero) {
      _previewPlayerController?.seekTo(Duration.zero);
      _previewPlayerController?.pause();
      setState(() {
        _isPreviewPlaying = false;
        _previewCurrentPosition = Duration.zero;
      });
      return;
    }

    if (isPlaying != _isPreviewPlaying || pos != _previewCurrentPosition) {
      setState(() {
        _isPreviewPlaying = isPlaying;
        _previewCurrentPosition = pos;
      });
    }
  }

  void _handleTextChange() {
    final text = widget.controller.text.trim();
    final hasNow = text.isNotEmpty;

    if (hasNow != _hasText) {
      setState(() {
        _hasText = hasNow;
      });
    }

    if (hasNow) {
      final now = DateTime.now();
      final shouldSendHeartbeat = !_isCurrentlyTyping ||
          _lastTypingSignalSentTime == null ||
          now.difference(_lastTypingSignalSentTime!).inMilliseconds > 1500;

      if (shouldSendHeartbeat) {
        _isCurrentlyTyping = true;
        _lastTypingSignalSentTime = now;
        widget.onTypingChanged(true);
      }

      _typingDebounceTimer?.cancel();
      _typingDebounceTimer = Timer(const Duration(milliseconds: 2500), () {
        if (mounted) {
          _isCurrentlyTyping = false;
          _lastTypingSignalSentTime = null;
          widget.onTypingChanged(false);
        }
      });
    } else {
      _typingDebounceTimer?.cancel();
      if (_isCurrentlyTyping) {
        _isCurrentlyTyping = false;
        _lastTypingSignalSentTime = null;
        widget.onTypingChanged(false);
      }
    }
  }

  void _handleSend() {
    final text = widget.controller.text.trim();
    final attachedBytes = _attachedAudioBytes;
    final attachedDuration = _attachedAudioDurationSecs;

    // Case 1: Voice Note Attached in Input Bar (with optional text caption)
    if (attachedBytes != null && attachedBytes.isNotEmpty) {
      HapticFeedback.mediumImpact();
      _sendAnimController.forward(from: 0.0);

      _disposePreviewPlayer();
      _attachedAudioBytes = null;
      _attachedAudioDurationSecs = 0;
      _attachedAudioPath = null;

      widget.controller.clear();
      _typingDebounceTimer?.cancel();
      _isCurrentlyTyping = false;
      _lastTypingSignalSentTime = null;
      widget.onTypingChanged(false);

      widget.onSendAudio(
        attachedBytes,
        attachedDuration,
        caption: text.isNotEmpty ? text : null,
      );
      setState(() {});
      return;
    }

    // Case 2: Plain Text Send
    if (text.isNotEmpty) {
      HapticFeedback.mediumImpact();
      _typingDebounceTimer?.cancel();
      _isCurrentlyTyping = false;
      _lastTypingSignalSentTime = null;
      widget.onTypingChanged(false);

      _sendAnimController.forward(from: 0.0);

      widget.controller.clear();
      widget.onSendText(text);
    }
  }

  // 🎙️ Voice Recording Gestures: Pointer Listener for 100% Reliable Drag & Lock Tracking
  Future<void> _startRecording() async {
    final hasPerm = await VoiceRecorderService.hasPermission();
    if (!hasPerm) {
      await VoiceRecorderService.requestPermission();
      final nowHas = await VoiceRecorderService.hasPermission();
      if (!nowHas) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Microphone permission is required to record voice notes."),
              backgroundColor: Colors.redAccent,
            ),
          );
        }
        return;
      }
    }

    // Stop any existing attached preview audio before new recording
    _clearAttachedAudio();

    final ok = await VoiceRecorderService.startRecording();
    if (ok && mounted) {
      HapticFeedback.mediumImpact();
      _rippleController.repeat();
      _pulseController.repeat(reverse: true);
      _lockChevronController.repeat(reverse: true);
      setState(() {
        _isRecordingVoice = true;
        _isLocked = false;
        _isPaused = false;
        _isCancelHovered = false;
        _recordMs = 0;
        _dragOffsetX = 0.0;
      });

      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(milliseconds: 100), (timer) {
        if (mounted && _isRecordingVoice && !_isPaused) {
          setState(() {
            _recordMs += 100;
          });
        }
      });
    }
  }

  void _onMicPointerDown(PointerDownEvent event) {
    if (_isRecordingVoice) return;
    _pointerDownPos = event.position;
    _pointerDownTime = DateTime.now();
    _startRecording();
  }

  void _onMicPointerMove(PointerMoveEvent event) {
    if (!_isRecordingVoice || _isLocked) return;
    final dx = event.position.dx - _pointerDownPos.dx;
    final dy = event.position.dy - _pointerDownPos.dy;

    // Check slide up to lock (dy < -45)
    if (dy < -45) {
      HapticFeedback.heavyImpact();
      _rippleController.stop();
      _lockChevronController.stop();
      setState(() {
        _isLocked = true;
        _isCancelHovered = false;
        _dragOffsetX = 0.0;
      });
      return;
    }

    // Check slide left to cancel (dx < -55)
    final isCancel = dx < -55;
    if (isCancel != _isCancelHovered) {
      HapticFeedback.selectionClick();
      setState(() {
        _isCancelHovered = isCancel;
      });
    }
    setState(() {
      _dragOffsetX = dx.clamp(-160.0, 0.0);
    });
  }

  void _onMicPointerUp(PointerUpEvent event) {
    if (!_isRecordingVoice) return;
    if (_isLocked) {
      // User locked the recording and released finger; keep running hands-free
      return;
    }

    if (_isCancelHovered) {
      _cancelRecording();
      return;
    }

    final elapsedMs = _pointerDownTime != null
        ? DateTime.now().difference(_pointerDownTime!).inMilliseconds
        : _recordMs;

    if (elapsedMs < 350) {
      // Quick tap instead of hold -> cancel quietly and show instruction toast
      _cancelRecording(silent: true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("🎙️ Hold to record voice, slide left to cancel, slide up to lock"),
          duration: Duration(seconds: 2),
          backgroundColor: Color(0xFF1E293B),
        ),
      );
      return;
    }

    // Release finger to attach voice note inside input bar with preview & text caption!
    _stopAndAttachRecording();
  }

  void _onMicPointerCancel(PointerCancelEvent event) {
    if (_isRecordingVoice && !_isLocked) {
      _cancelRecording();
    }
  }

  Future<void> _togglePauseRecording() async {
    if (!_isRecordingVoice) return;
    if (_isPaused) {
      final ok = await VoiceRecorderService.resumeRecording();
      if (ok && mounted) {
        HapticFeedback.selectionClick();
        setState(() => _isPaused = false);
        _pulseController.repeat(reverse: true);
      }
    } else {
      final ok = await VoiceRecorderService.pauseRecording();
      if (ok && mounted) {
        HapticFeedback.selectionClick();
        setState(() => _isPaused = true);
        _pulseController.stop();
      }
    }
  }

  Future<void> _cancelRecording({bool silent = false}) async {
    if (!_isRecordingVoice) return;
    _recordTimer?.cancel();
    _rippleController.stop();
    _pulseController.stop();
    _lockChevronController.stop();
    setState(() {
      _isRecordingVoice = false;
      _isLocked = false;
      _isPaused = false;
      _isCancelHovered = false;
      _dragOffsetX = 0.0;
    });
    if (!silent) HapticFeedback.lightImpact();
    await VoiceRecorderService.cancelRecording();
    if (!silent && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("🗑️ Voice recording discarded"),
          duration: Duration(seconds: 1),
          backgroundColor: Color(0xFF1E293B),
        ),
      );
    }
  }

  /// Stops recording and systematically attaches it into the input bar preview island
  Future<void> _stopAndAttachRecording() async {
    if (!_isRecordingVoice) return;
    _recordTimer?.cancel();
    _rippleController.stop();
    _pulseController.stop();
    _lockChevronController.stop();

    final isCancel = _isCancelHovered;
    final durationSecs = (_recordMs / 1000).ceil().clamp(1, 1800);

    setState(() {
      _isRecordingVoice = false;
      _isLocked = false;
      _isPaused = false;
      _isCancelHovered = false;
      _dragOffsetX = 0.0;
    });

    if (isCancel) {
      HapticFeedback.lightImpact();
      await VoiceRecorderService.cancelRecording();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("🗑️ Voice recording discarded"),
            duration: Duration(seconds: 1),
            backgroundColor: Color(0xFF1E293B),
          ),
        );
      }
      return;
    }

    final res = await VoiceRecorderService.stopRecording();
    if (res != null && res.bytes.isNotEmpty) {
      HapticFeedback.heavyImpact();
      final actualDuration = res.durationSeconds > 0 ? res.durationSeconds : durationSecs;

      setState(() {
        _attachedAudioBytes = res.bytes;
        _attachedAudioDurationSecs = actualDuration;
        _attachedAudioPath = res.filePath;
      });

      _initPreviewPlayer(res.filePath);
      if (!_inputFocusNode.hasFocus) {
        _inputFocusNode.requestFocus();
      }
    }
  }

  void _initPreviewPlayer(String filePath) {
    _disposePreviewPlayer();
    try {
      final file = File(filePath);
      if (file.existsSync()) {
        _previewPlayerController = VideoPlayerController.file(file)
          ..initialize().then((_) {
            if (mounted) setState(() {});
          })
          ..addListener(_previewPlayerListener);
      }
    } catch (e) {
      debugPrint("Preview player init error: $e");
    }
  }

  void _togglePreviewPlayback() {
    if (_previewPlayerController == null || !_previewPlayerController!.value.isInitialized) {
      if (_attachedAudioPath != null) {
        _initPreviewPlayer(_attachedAudioPath!);
      }
      return;
    }

    HapticFeedback.selectionClick();
    if (_previewPlayerController!.value.isPlaying) {
      _previewPlayerController?.pause();
    } else {
      _previewPlayerController?.play();
    }
  }

  void _clearAttachedAudio() {
    if (_attachedAudioBytes == null) return;
    HapticFeedback.lightImpact();
    _disposePreviewPlayer();
    setState(() {
      _attachedAudioBytes = null;
      _attachedAudioDurationSecs = 0;
      _attachedAudioPath = null;
    });
  }

  /// Format tenths timer: 0:04,7
  String _formatTenthsTimer(int totalMs) {
    final totalSecs = totalMs ~/ 1000;
    final mins = totalSecs ~/ 60;
    final secs = totalSecs % 60;
    final tenths = (totalMs % 1000) ~/ 100;
    return "$mins:${secs.toString().padLeft(2, '0')},$tenths";
  }

  String _formatSeconds(int secs) {
    final mins = secs ~/ 60;
    final remainingSecs = secs % 60;
    return "$mins:${remainingSecs.toString().padLeft(2, '0')}";
  }

  void _showAttachmentSheet(BuildContext context) {
    ChatAttachmentPickerSheet.show(
      context: context,
      onPickGallery: widget.onPickGalleryImage,
      onPickCamera: widget.onPickCameraImage,
      onPickVideo: widget.onPickVideo,
      onWatchTogether: () => widget.onWatchTogether?.call(),
      onSendMediaBatch: widget.onSendMediaBatch,
      onSendText: widget.onSendText,
      onSendLocation: widget.onSendLocation,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ChatThemeService.instance,
      builder: (context, _) {
        final theme = widget.currentTheme ??
            ChatThemeService.instance.getEffectiveTheme(widget.chatId);

        return Container(
          color: Colors.transparent,
          padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              // 1. Permanent Main Typing Bar (Enxures TextField always stays mounted & focused)
              _buildNormalInputBar(theme),

              // 2. Overlay Locked Recording Console Island
              if (_isLocked)
                Positioned.fill(
                  child: _buildLockedRecordingBar(theme),
                ),

              // 3. Overlay Holding RecordingBar Island (Floats directly above TextField without unmounting it!)
              if (_isRecordingVoice && !_isLocked)
                Positioned.fill(
                  child: _buildHoldingRecordingBar(theme),
                ),

              // 4. Floating "Slide up to lock recording" Glass Island Pod (Above mic during active hold)
              if (_isRecordingVoice && !_isLocked)
                Positioned(
                  bottom: 60,
                  right: 2,
                  child: _buildFloatingLockHintPod(theme),
                ),
            ],
          ),
        );
      },
    );
  }

  /// 🔒 Floating "Slide up to lock recording ^" Glass Island Hint Pod
  Widget _buildFloatingLockHintPod(ChatThemeModel theme) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.heavyImpact();
        _rippleController.stop();
        _lockChevronController.stop();
        setState(() {
          _isLocked = true;
          _isCancelHovered = false;
          _dragOffsetX = 0.0;
        });
      },
      child: AnimatedBuilder(
        animation: _lockChevronAnimation,
        builder: (context, child) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: theme.podBackground,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: theme.podBorder,
                width: 0.8,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  "Slide up to lock recording",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(width: 4),
                Transform.translate(
                  offset: Offset(0, _lockChevronAnimation.value),
                  child: const Icon(
                    Icons.keyboard_arrow_up_rounded,
                    color: Colors.white70,
                    size: 20,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// 💬 Normal Typing Bar Island with Attached Voice Preview & Mic/Send switcher
  Widget _buildNormalInputBar(ChatThemeModel theme) {
    final bool canSend = _hasText || (_attachedAudioBytes != null && _attachedAudioBytes!.isNotEmpty);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // 1. Plus (+) Attachment Button on left
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: theme.isLight ? Colors.transparent : theme.podBackground,
                border: Border.all(
                  color: theme.isLight ? const Color(0xFFD1D5DB) : theme.podBorder,
                  width: 1.2,
                ),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(21),
                  onTap: () => _showAttachmentSheet(context),
                  child: Center(
                    child: Icon(
                      Icons.add_rounded,
                      color: theme.isLight ? const Color(0xFF111827) : Colors.white,
                      size: 24,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),

          // 2. Pill Input Container with Embedded Voice Note Preview + Reply + Text Field
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              constraints: const BoxConstraints(minHeight: 46, maxHeight: 220),
              decoration: BoxDecoration(
                color: theme.isLight ? const Color(0xFFF3F4F6) : theme.podBackground,
                borderRadius: BorderRadius.circular(
                    (widget.replyMessage != null || _attachedAudioBytes != null) ? 18 : 24),
                border: Border.all(
                  color: _inputFocusNode.hasFocus
                      ? theme.accentColor.withValues(alpha: 0.55)
                      : (theme.isLight ? const Color(0xFFE2E8F0) : theme.podBorder),
                  width: _inputFocusNode.hasFocus ? 1.2 : 0.9,
                ),
                boxShadow: [
                  BoxShadow(
                    color: _inputFocusNode.hasFocus
                        ? theme.accentColor.withValues(alpha: theme.isLight ? 0.12 : 0.18)
                        : Colors.black.withValues(alpha: theme.isLight ? 0.04 : 0.25),
                    blurRadius: _inputFocusNode.hasFocus ? 12 : 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(
                    (widget.replyMessage != null || _attachedAudioBytes != null) ? 18 : 24),
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.bottomCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                    // Embedded Quoted Reply Header (if replying to a message)
                    if (widget.replyMessage != null)
                      ChatReplyPreviewBar(
                        replyMessage: widget.replyMessage!,
                        onCancel: widget.onCancelReply ?? () {},
                        onTap: widget.onTapReply,
                        isEmbedded: true,
                      ),

                    // 🎙️ ATTACHED VOICE NOTE PREVIEW POD (Systematic Attachment Island)
                    if (_attachedAudioBytes != null)
                      _buildAttachedVoicePreviewPod(theme),

                    // Main Text Field + Emoji Button Row
                    Padding(
                      padding: const EdgeInsets.only(left: 14, right: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: widget.controller,
                              focusNode: _inputFocusNode,
                              onTap: () {
                                widget.onCloseEmojiPicker?.call();
                              },
                              maxLines: 5,
                              minLines: 1,
                              textCapitalization: TextCapitalization.sentences,
                              textInputAction: TextInputAction.send,
                              keyboardType: TextInputType.multiline,
                              onSubmitted: (_) => _handleSend(),
                              style: TextStyle(
                                color: theme.isLight ? const Color(0xFF111827) : theme.textPrimary,
                                fontSize: 15,
                              ),
                              cursorColor: theme.accentColor,
                              contentInsertionConfiguration: ContentInsertionConfiguration(
                                allowedMimeTypes: const <String>[
                                  'image/png',
                                  'image/webp',
                                  'image/gif',
                                  'image/jpeg',
                                  'image/jpg',
                                  'image/bmp',
                                  'image/*',
                                ],
                                onContentInserted: (KeyboardInsertedContent data) {
                                  widget.onContentInserted?.call(data);
                                },
                              ),
                              decoration: InputDecoration(
                                hintText: _attachedAudioBytes != null
                                    ? "Add a caption with voice note..."
                                    : "Type a message...",
                                hintStyle: TextStyle(
                                  color: theme.isLight ? const Color(0xFF9CA3AF) : theme.textSecondary,
                                  fontSize: 14.5,
                                ),
                                filled: false,
                                fillColor: Colors.transparent,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                            ),
                          ),

                          // Emoji Smile Icon Button inside pill
                          Padding(
                            padding: const EdgeInsets.only(bottom: 2),
                            child: IconButton(
                              tooltip: "Emojis",
                              icon: Icon(
                                widget.isEmojiPickerOpen
                                    ? Icons.keyboard_alt_outlined
                                    : Icons.sentiment_satisfied_alt_outlined,
                                color: theme.isLight ? const Color(0xFF4B5563) : theme.textSecondary,
                                size: 22,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 32, minHeight: 40),
                              onPressed: () {
                                HapticFeedback.lightImpact();
                                widget.onToggleEmojiPicker?.call();
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ),
          ),
          const SizedBox(width: 8),

          // 3. Dynamic Action Button: Send button when text/voice is attached; Mic Button otherwise
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              switchInCurve: Curves.easeOutBack,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, anim) => ScaleTransition(
                scale: anim,
                child: FadeTransition(opacity: anim, child: child),
              ),
              child: canSend
                  ? KeyedSubtree(
                      key: const ValueKey('send_btn'),
                      child: _buildSendActionButton(theme),
                    )
                  : KeyedSubtree(
                      key: const ValueKey('mic_btn'),
                      child: _buildMicActionButton(theme),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  /// 🎵 Attached Voice Note Preview Pod inside Input Box
  Widget _buildAttachedVoicePreviewPod(ChatThemeModel theme) {
    final durSecs = _attachedAudioDurationSecs;
    final totalDuration = Duration(seconds: durSecs);
    final pos = _previewCurrentPosition;
    final progress = totalDuration.inMilliseconds > 0
        ? (pos.inMilliseconds / totalDuration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;
    final displayTime = _isPreviewPlaying || pos > Duration.zero
        ? _formatSeconds(pos.inSeconds)
        : _formatSeconds(durSecs);

    return Container(
      margin: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: theme.isLight
            ? const Color(0xFFE5E7EB)
            : const Color(0xFF1E293B).withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.accentColor.withValues(alpha: 0.35),
          width: 1.0,
        ),
      ),
      child: Row(
        children: [
          // Play / Pause Preview Button
          GestureDetector(
            onTap: _togglePreviewPlayback,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: theme.accentColor,
                boxShadow: [
                  BoxShadow(
                    color: theme.accentColor.withValues(alpha: 0.35),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Center(
                child: Icon(
                  _isPreviewPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Waveform & Time Indicator
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.mic_rounded,
                      size: 14,
                      color: theme.accentColor,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        "Voice Note Attached",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: theme.isLight ? const Color(0xFF1F2937) : Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      displayTime,
                      style: TextStyle(
                        color: theme.isLight ? const Color(0xFF4B5563) : Colors.white70,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),

                // Simulated progress waveform track
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: progress > 0 ? progress : 0.0,
                    minHeight: 4,
                    backgroundColor: theme.isLight
                        ? Colors.black.withValues(alpha: 0.1)
                        : Colors.white.withValues(alpha: 0.15),
                    valueColor: AlwaysStoppedAnimation<Color>(theme.accentColor),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // Delete / Remove Attached Voice Note Button
          IconButton(
            tooltip: "Remove voice note",
            icon: const Icon(
              Icons.close_rounded,
              color: Color(0xFFEF4444),
              size: 20,
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: _clearAttachedAudio,
          ),
        ],
      ),
    );
  }

  /// 🚀 Send Action Button (Appears when text is typed or voice note is attached)
  Widget _buildSendActionButton(ChatThemeModel theme) {
    return Tooltip(
      message: "Send",
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isSendPressed = true),
        onTapUp: (_) => setState(() => _isSendPressed = false),
        onTapCancel: () => setState(() => _isSendPressed = false),
        onTap: _handleSend,
        child: AnimatedScale(
          scale: _isSendPressed ? 0.88 : 1.0,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutBack,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [theme.accentColor, theme.secondaryGlow],
              ),
              boxShadow: [
                BoxShadow(
                  color: theme.accentColor.withValues(alpha: 0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Center(
              child: AnimatedBuilder(
                animation: _sendAnimController,
                builder: (context, child) {
                  return Transform.scale(
                    scale: _sendScaleAnim.value,
                    child: Transform.translate(
                      offset: _sendOffsetAnim.value,
                      child: child,
                    ),
                  );
                },
                child: const Icon(
                  Icons.send_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 🎙️ Mic Action Button (Normal state: Hold to record, slide left to cancel, slide up to lock)
  Widget _buildMicActionButton(ChatThemeModel theme) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onMicPointerDown,
      onPointerMove: _onMicPointerMove,
      onPointerUp: _onMicPointerUp,
      onPointerCancel: _onMicPointerCancel,
      child: Tooltip(
        message: "Hold to record voice note",
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: theme.accentColor,
            boxShadow: [
              BoxShadow(
                color: theme.accentColor.withValues(alpha: 0.35),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: const Center(
            child: Icon(
              Icons.mic_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
        ),
      ),
    );
  }

  /// 🎙️ Holding Recording Bar Island (Live Timer + Slide to cancel + Ripples)
  Widget _buildHoldingRecordingBar(ChatThemeModel theme) {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: theme.podBackground,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: theme.podBorder,
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          const SizedBox(width: 14),

          // Pulsing Live Red Dot
          ScaleTransition(
            scale: _pulseAnimation,
            child: Container(
              width: 11,
              height: 11,
              decoration: const BoxDecoration(
                color: Color(0xFFEF4444),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Color(0xFFEF4444),
                    blurRadius: 8,
                    spreadRadius: 2,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Live Tenths-of-a-Second Timer: 0:04,7
          Text(
            _formatTenthsTimer(_recordMs),
            style: TextStyle(
              color: theme.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),

          const Spacer(),

          // Slide to Cancel Hint (moves with horizontal drag)
          AnimatedContainer(
            duration: const Duration(milliseconds: 60),
            transform: Matrix4.translationValues(_dragOffsetX, 0, 0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _isCancelHovered
                      ? Icons.delete_forever_rounded
                      : Icons.chevron_left_rounded,
                  color: _isCancelHovered
                      ? const Color(0xFFEF4444)
                      : theme.textSecondary,
                  size: _isCancelHovered ? 20 : 18,
                ),
                const SizedBox(width: 2),
                Text(
                  _isCancelHovered ? "Release to cancel" : "< < Slide to cancel",
                  style: TextStyle(
                    color: _isCancelHovered
                        ? const Color(0xFFEF4444)
                        : theme.textSecondary,
                    fontSize: 13.5,
                    fontWeight: _isCancelHovered
                        ? FontWeight.bold
                        : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 12),

          // Expanding Accent Ripples + Active Mic Button with persistent pointer listener
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onMicPointerDown,
              onPointerMove: _onMicPointerMove,
              onPointerUp: _onMicPointerUp,
              onPointerCancel: _onMicPointerCancel,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  // Ripple Rings
                  AnimatedBuilder(
                    animation: _rippleController,
                    builder: (context, child) {
                      return Container(
                        width: 44 * _rippleScaleAnimation.value,
                        height: 44 * _rippleScaleAnimation.value,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: theme.accentColor.withValues(
                              alpha: _rippleOpacityAnimation.value),
                        ),
                      );
                    },
                  ),
                  // Main Active Mic Button
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _isCancelHovered
                          ? const Color(0xFFEF4444)
                          : theme.accentColor,
                      boxShadow: [
                        BoxShadow(
                          color: (_isCancelHovered
                                  ? const Color(0xFFEF4444)
                                  : theme.accentColor)
                              .withValues(alpha: 0.5),
                          blurRadius: 10,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: Center(
                      child: Icon(
                        _isCancelHovered
                            ? Icons.delete_outline_rounded
                            : Icons.mic_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 🔒 Locked Hands-Free Recording Console Island (Delete + Timer + Waveform + Pause/Resume + Send/Attach Button)
  Widget _buildLockedRecordingBar(ChatThemeModel theme) {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: theme.podBackground,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: theme.accentColor.withValues(alpha: 0.5),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          // 1. Delete / Trash Button (Left)
          IconButton(
            tooltip: "Delete recording",
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: Color(0xFFEF4444),
              size: 24,
            ),
            onPressed: () => _cancelRecording(),
          ),

          // 2. Pulsing Live Dot + Live Tenths Timer
          ScaleTransition(
            scale: _pulseAnimation,
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: _isPaused ? const Color(0xFFF59E0B) : const Color(0xFFEF4444),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: (_isPaused ? const Color(0xFFF59E0B) : const Color(0xFFEF4444))
                        .withValues(alpha: 0.6),
                    blurRadius: 8,
                    spreadRadius: 2,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),

          Text(
            _formatTenthsTimer(_recordMs),
            style: TextStyle(
              color: theme.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),

          const SizedBox(width: 8),

          // 3. Audio Wave Visualizer Simulation
          Expanded(
            child: _buildAudioWaveformVisualizer(theme),
          ),

          // 4. Pause / Resume Button
          IconButton(
            tooltip: _isPaused ? "Resume recording" : "Pause recording",
            icon: Icon(
              _isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              color: _isPaused ? const Color(0xFFF59E0B) : theme.textPrimary,
              size: 26,
            ),
            onPressed: _togglePauseRecording,
          ),

          // 5. Send / Attach Button (Right)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: InkWell(
              onTap: _stopAndAttachRecording,
              borderRadius: BorderRadius.circular(22),
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: theme.accentColor,
                  boxShadow: [
                    BoxShadow(
                      color: theme.accentColor.withValues(alpha: 0.5),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Center(
                  child: Icon(
                    Icons.arrow_upward_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 🌊 Animated Audio Waveform Bars Simulation
  Widget _buildAudioWaveformVisualizer(ChatThemeModel theme) {
    if (_isPaused) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(12, (index) {
          return Container(
            width: 2.5,
            height: (index % 3 == 0) ? 14.0 : 8.0,
            margin: const EdgeInsets.symmetric(horizontal: 1.5),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(2),
            ),
          );
        }),
      );
    }

    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, child) {
        final val = _pulseController.value;
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(12, (index) {
            final phase = (index * 0.45) % 1.0;
            final height = 6.0 + 16.0 * (0.5 + 0.5 * (val + phase) % 1.0);
            return Container(
              width: 2.5,
              height: height,
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              decoration: BoxDecoration(
                color: theme.accentColor.withValues(alpha: 0.8),
                borderRadius: BorderRadius.circular(2),
              ),
            );
          }),
        );
      },
    );
  }
}

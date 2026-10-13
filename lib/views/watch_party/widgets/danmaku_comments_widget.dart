import 'dart:math';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/watch_party_message_model.dart';
import '../../../utils/constants.dart';

class DanmakuCommentsWidget extends StatefulWidget {
  final List<WatchPartyMessageModel> messages;
  final bool isEnabled;

  const DanmakuCommentsWidget({
    super.key,
    required this.messages,
    this.isEnabled = true,
  });

  @override
  State<DanmakuCommentsWidget> createState() => _DanmakuCommentsWidgetState();
}

class _DanmakuCommentsWidgetState extends State<DanmakuCommentsWidget> {
  final List<_DanmakuItem> _activeItems = [];
  final Random _random = Random();
  int _lastSeenMessageCount = 0;

  @override
  void initState() {
    super.initState();
    _lastSeenMessageCount = widget.messages.length;
  }

  @override
  void didUpdateWidget(covariant DanmakuCommentsWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isEnabled) {
      if (_activeItems.isNotEmpty) {
        setState(() => _activeItems.clear());
      }
      return;
    }

    if (widget.messages.length > _lastSeenMessageCount) {
      final newMessages = widget.messages.sublist(_lastSeenMessageCount);
      _lastSeenMessageCount = widget.messages.length;
      for (final msg in newMessages) {
        if (msg.type == MessageType.chat && msg.text.trim().isNotEmpty) {
          _spawnDanmaku(msg);
        }
      }
    }
  }

  void _spawnDanmaku(WatchPartyMessageModel msg) {
    if (!mounted || !widget.isEnabled) return;
    final lane = _random.nextInt(3); // 3 lanes (Top, Middle, Lower-Middle)
    final item = _DanmakuItem(
      id: UniqueKey().toString(),
      message: msg,
      lane: lane,
      durationMs: 4500 + _random.nextInt(1500),
    );

    setState(() {
      _activeItems.add(item);
    });
  }

  void _removeItem(String id) {
    if (mounted) {
      setState(() {
        _activeItems.removeWhere((item) => item.id == id);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isEnabled || _activeItems.isEmpty) {
      return const SizedBox.shrink();
    }

    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final laneHeight = (constraints.maxHeight * 0.22).clamp(32.0, 48.0);

          return Stack(
            children: _activeItems.map((item) {
              final topOffset = 18.0 + (item.lane * (laneHeight + 8.0));
              return Positioned(
                top: topOffset,
                left: 0,
                right: 0,
                child: _DanmakuBullet(
                  key: ValueKey(item.id),
                  item: item,
                  screenWidth: constraints.maxWidth > 0 ? constraints.maxWidth : 400.0,
                  onComplete: () => _removeItem(item.id),
                ),
              );
            }).toList(),
          );
        },
      ),
    );
  }
}

class _DanmakuItem {
  final String id;
  final WatchPartyMessageModel message;
  final int lane;
  final int durationMs;

  _DanmakuItem({
    required this.id,
    required this.message,
    required this.lane,
    required this.durationMs,
  });
}

class _DanmakuBullet extends StatefulWidget {
  final _DanmakuItem item;
  final double screenWidth;
  final VoidCallback onComplete;

  const _DanmakuBullet({
    super.key,
    required this.item,
    required this.screenWidth,
    required this.onComplete,
  });

  @override
  State<_DanmakuBullet> createState() => _DanmakuBulletState();
}

class _DanmakuBulletState extends State<_DanmakuBullet> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.item.durationMs),
    );

    _animation = Tween<double>(begin: 1.0, end: -0.6).animate(
      CurvedAnimation(parent: _controller, curve: Curves.linear),
    );

    _controller.forward().then((_) => widget.onComplete());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final msg = widget.item.message;

    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        final leftPos = _animation.value * widget.screenWidth;

        return Transform.translate(
          offset: Offset(leftPos, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black45,
                    blurRadius: 8,
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (msg.senderPhoto.isNotEmpty) ...[
                    CircleAvatar(
                      radius: 8,
                      backgroundImage: CachedNetworkImageProvider(msg.senderPhoto),
                      onBackgroundImageError: (_, _) {},
                    ),
                    const SizedBox(width: 5),
                  ],
                  Text(
                    "${msg.senderName}: ",
                    style: TextStyle(
                      color: AppColors.primaryLight,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                  Flexible(
                    child: Text(
                      msg.text,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

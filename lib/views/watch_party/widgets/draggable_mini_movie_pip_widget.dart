import 'package:flutter/material.dart';
import '../../../models/watch_party_room_model.dart';
import '../../../providers/watch_party_provider.dart';
import '../../../utils/constants.dart';
import 'sync_video_player_widget.dart';
import 'watch_party_change_video_sheet.dart';

class DraggableMiniMoviePipWidget extends StatefulWidget {
  final WatchPartyProvider provider;
  final WatchPartyRoomModel room;
  final VoidCallback onExpandMovie;

  const DraggableMiniMoviePipWidget({
    super.key,
    required this.provider,
    required this.room,
    required this.onExpandMovie,
  });

  @override
  State<DraggableMiniMoviePipWidget> createState() => _DraggableMiniMoviePipWidgetState();
}

class _DraggableMiniMoviePipWidgetState extends State<DraggableMiniMoviePipWidget> {
  Offset _offset = const Offset(16, 75);

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final clampedX = _offset.dx.clamp(8.0, screenSize.width - 205.0);
    final clampedY = _offset.dy.clamp(40.0, screenSize.height - 150.0);

    return Positioned(
      left: clampedX,
      top: clampedY,
      child: GestureDetector(
        onPanUpdate: (details) {
          setState(() {
            _offset += details.delta;
          });
        },
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: 215,
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A).withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.primaryLight.withValues(alpha: 0.7),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.45),
                  blurRadius: 18,
                  offset: const Offset(0, 4),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.6),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top Mini Header with Drag & Expand action
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  color: Colors.black45,
                  child: Row(
                    children: [
                      const Icon(Icons.drag_indicator_rounded, color: Colors.white54, size: 14),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          widget.room.videoTitle.isNotEmpty ? widget.room.videoTitle : "Movie 🎬",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (widget.provider.isHost) ...[
                        InkWell(
                          onTap: () => showWatchPartyChangeVideoSheet(context, widget.provider),
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.video_library_rounded, color: Colors.white, size: 10),
                                SizedBox(width: 2),
                                Text("Change", style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                      ],
                      InkWell(
                        onTap: widget.onExpandMovie,
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Icon(
                            Icons.open_in_full_rounded,
                            color: Colors.white,
                            size: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Mini Synced Video Player
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: SyncVideoPlayerWidget(
                    provider: widget.provider,
                    room: widget.room,
                    isFullscreen: false,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

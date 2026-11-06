import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import '../../../models/call_session_model.dart';
import '../../../models/direct_chat_message_model.dart';
import '../../../models/direct_connection_model.dart';
import '../../../models/link_model.dart';
import '../../../providers/direct_chat_provider.dart';
import '../../../providers/direct_call_provider.dart';
import '../../player/video_player_screen.dart';
import '../sub_screens/direct_call_screen.dart';
import 'chat_media_viewer_dialog.dart';
import 'chat_theme_picker_sheet.dart';

class ChatSharedMediaSheet extends StatelessWidget {
  final DirectConnectionModel connection;
  final String myUid;
  final VoidCallback? onOpenWatchParty;

  const ChatSharedMediaSheet({
    super.key,
    required this.connection,
    required this.myUid,
    this.onOpenWatchParty,
  });

  static void show(
    BuildContext context, {
    required DirectConnectionModel connection,
    required String myUid,
    VoidCallback? onOpenWatchParty,
  }) {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => ChatSharedMediaSheet(
        connection: connection,
        myUid: myUid,
        onOpenWatchParty: onOpenWatchParty,
      ),
    );
  }

  void _showDisappearingMessagesDialog(BuildContext context) {
    final chatProvider = context.read<DirectChatProvider>();
    final currentTimer = connection.disappearingTimerHours;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E293B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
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
                        color: Colors.amber.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.timer_outlined, color: Colors.amber, size: 20),
                    ),
                    const SizedBox(width: 10),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Disappearing Messages",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          "Messages will automatically vanish after timer expires",
                          style: TextStyle(color: Colors.white54, fontSize: 11),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _buildTimerOptionTile(ctx, "Off", "Messages stay permanently", 0, currentTimer, chatProvider),
                _buildTimerOptionTile(ctx, "24 Hours", "Disappear after 1 day", 24, currentTimer, chatProvider),
                _buildTimerOptionTile(ctx, "7 Days", "Disappear after 1 week", 168, currentTimer, chatProvider),
                _buildTimerOptionTile(ctx, "90 Days", "Disappear after 3 months", 2160, currentTimer, chatProvider),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTimerOptionTile(
    BuildContext ctx,
    String label,
    String subtitle,
    int hours,
    int currentTimer,
    DirectChatProvider chatProvider,
  ) {
    final isSelected = currentTimer == hours;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isSelected
            ? const Color(0xFF6366F1).withValues(alpha: 0.15)
            : const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isSelected
              ? const Color(0xFF6366F1)
              : Colors.white.withValues(alpha: 0.06),
          width: isSelected ? 1.5 : 1.0,
        ),
      ),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(label,
            style: TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            )),
        subtitle: Text(subtitle,
            style: const TextStyle(color: Colors.white54, fontSize: 11.5)),
        trailing: isSelected
            ? const Icon(Icons.check_circle_rounded, color: Color(0xFF6366F1), size: 22)
            : const Icon(Icons.radio_button_unchecked_rounded, color: Colors.white30, size: 20),
        onTap: () {
          HapticFeedback.selectionClick();
          chatProvider.setDisappearingTimer(
            connectionId: connection.connectionId,
            timerHours: hours,
          );
          Navigator.of(ctx).pop();
        },
      ),
    );
  }

  Future<void> _startDirectCall(BuildContext context, bool isVideo) async {
    final callProvider = context.read<DirectCallProvider>();
    final otherUid = connection.getOtherUserId(myUid);
    final otherName = connection.getOtherUserName(myUid);
    final otherPhoto = connection.getOtherUserPhoto(myUid);

    final call = await callProvider.makeCall(
      receiverId: otherUid,
      receiverName: otherName,
      receiverPhoto: otherPhoto,
      callType: isVideo ? DirectCallType.video : DirectCallType.audio,
    );

    if (call != null && context.mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => DirectCallScreen(call: call),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final otherName = connection.getOtherUserName(myUid);
    final otherPhoto = connection.getOtherUserPhoto(myUid);
    final isOnline = connection.isOtherUserOnline(myUid);

    final chatProvider = context.watch<DirectChatProvider>();
    final messages = chatProvider.activeMessages;

    final photos = messages
        .where((m) => m.type == DirectMessageType.image && !m.isDeleted && !m.isViewOnce)
        .toList();
    final videos = messages
        .where((m) => m.type == DirectMessageType.video && !m.isDeleted && !m.isViewOnce)
        .toList();
    final links = messages
        .where((m) =>
            (m.type == DirectMessageType.linkShare ||
                m.type == DirectMessageType.watchPartyInvite) &&
            !m.isDeleted)
        .toList();

    return DefaultTabController(
      length: 3,
      child: Container(
        height: MediaQuery.of(context).size.height * 0.88,
        decoration: const BoxDecoration(
          color: Color(0xFF0F172A),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            // Handle Bar
            const SizedBox(height: 12),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),

            // Profile Header Card
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFF1E293B),
                      const Color(0xFF1E293B).withValues(alpha: 0.6),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                ),
                child: Column(
                  children: [
                    // Avatar with status
                    Stack(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: isOnline
                                  ? [const Color(0xFF10B981), const Color(0xFF06B6D4)]
                                  : [const Color(0xFF6366F1), const Color(0xFF8B5CF6)],
                            ),
                          ),
                          child: CircleAvatar(
                            radius: 34,
                            backgroundColor: const Color(0xFF0F172A),
                            backgroundImage: otherPhoto.isNotEmpty
                                ? CachedNetworkImageProvider(otherPhoto)
                                : null,
                            child: otherPhoto.isEmpty
                                ? Text(
                                    otherName.isNotEmpty ? otherName[0].toUpperCase() : 'U',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  )
                                : null,
                          ),
                        ),
                        if (isOnline)
                          Positioned(
                            bottom: 2,
                            right: 2,
                            child: Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981),
                                shape: BoxShape.circle,
                                border: Border.all(color: const Color(0xFF0F172A), width: 2.5),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      otherName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          isOnline ? Icons.circle : Icons.lock_rounded,
                          color: isOnline ? const Color(0xFF10B981) : const Color(0xFF10B981),
                          size: isOnline ? 8 : 12,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          isOnline ? "Online Now" : "End-to-End Encrypted",
                          style: const TextStyle(
                            color: Color(0xFF10B981),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Quick Action Buttons Row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _buildQuickActionButton(
                          icon: Icons.call_rounded,
                          label: "Audio",
                          color: const Color(0xFF10B981),
                          onTap: () {
                            Navigator.of(context).pop();
                            _startDirectCall(context, false);
                          },
                        ),
                        _buildQuickActionButton(
                          icon: Icons.videocam_rounded,
                          label: "Video",
                          color: const Color(0xFF38BDF8),
                          onTap: () {
                            Navigator.of(context).pop();
                            _startDirectCall(context, true);
                          },
                        ),
                        _buildQuickActionButton(
                          icon: Icons.tv_rounded,
                          label: "Watch",
                          color: const Color(0xFFA855F7),
                          onTap: () {
                            Navigator.of(context).pop();
                            onOpenWatchParty?.call();
                          },
                        ),
                        _buildQuickActionButton(
                          icon: Icons.palette_rounded,
                          label: "Theme",
                          color: const Color(0xFFEC4899),
                          onTap: () {
                            ChatThemePickerSheet.show(context);
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Feature Options (Disappearing Messages & Themes)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  // Disappearing Messages Card
                  Expanded(
                    child: InkWell(
                      onTap: () => _showDisappearingMessagesDialog(context),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.amber.withValues(alpha: 0.2),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.timer_outlined, color: Colors.amber, size: 18),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    "Disappearing",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    connection.disappearingTimerHours == 0
                                        ? "Off"
                                        : connection.disappearingTimerHours == 24
                                            ? "24 Hours"
                                            : connection.disappearingTimerHours == 168
                                                ? "7 Days"
                                                : "${connection.disappearingTimerHours}h",
                                    style: TextStyle(
                                      color: connection.disappearingTimerHours > 0
                                          ? Colors.amber
                                          : Colors.white54,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded, color: Colors.white38, size: 18),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),

                  // Chat Wallpaper & Themes Card
                  Expanded(
                    child: InkWell(
                      onTap: () => ChatThemePickerSheet.show(context),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.palette_rounded, color: Color(0xFF818CF8), size: 18),
                            ),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "Wallpapers",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    "Change theme",
                                    style: TextStyle(color: Colors.white54, fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded, color: Colors.white38, size: 18),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Tab Bar for Media, Videos, and Links
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
              ),
              child: TabBar(
                indicator: BoxDecoration(
                  color: const Color(0xFF6366F1),
                  borderRadius: BorderRadius.circular(12),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white60,
                labelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                tabs: [
                  Tab(text: "Photos (${photos.length})"),
                  Tab(text: "Videos (${videos.length})"),
                  Tab(text: "Links (${links.length})"),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Tabs Content
            Expanded(
              child: TabBarView(
                children: [
                  // 1. Photos Grid
                  _buildPhotosGrid(context, photos),

                  // 2. Videos Grid
                  _buildVideosGrid(context, videos),

                  // 3. Links List
                  _buildLinksList(context, links),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
              border: Border.all(color: color.withValues(alpha: 0.35)),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhotosGrid(
      BuildContext context, List<DirectChatMessageModel> photos) {
    if (photos.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.photo_library_outlined, color: Colors.white24, size: 40),
            SizedBox(height: 8),
            Text("No shared photos yet",
                style: TextStyle(color: Colors.white38, fontSize: 13)),
          ],
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      physics: const BouncingScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: photos.length,
      itemBuilder: (context, index) {
        final msg = photos[index];
        final hasLocal =
            msg.localFilePath != null && File(msg.localFilePath!).existsSync();

        return GestureDetector(
          onTap: () {
            ChatMediaViewerDialog.show(
              context,
              localFilePath: msg.localFilePath,
              mediaUrl: msg.mediaUrl,
              title: "Shared Photo",
            );
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              color: const Color(0xFF1E293B),
              child: hasLocal
                  ? Image.file(File(msg.localFilePath!), fit: BoxFit.cover)
                  : msg.mediaUrl != null
                      ? CachedNetworkImage(
                          imageUrl: msg.mediaUrl!,
                          fit: BoxFit.cover,
                          errorWidget: (ctx, url, error) => const Icon(
                              Icons.broken_image_rounded,
                              color: Colors.white38),
                        )
                      : Container(color: Colors.white10),
            ),
          ),
        );
      },
    );
  }

  Widget _buildVideosGrid(
      BuildContext context, List<DirectChatMessageModel> videos) {
    if (videos.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.video_library_outlined, color: Colors.white24, size: 40),
            SizedBox(height: 8),
            Text("No shared videos yet",
                style: TextStyle(color: Colors.white38, fontSize: 13)),
          ],
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      physics: const BouncingScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.3,
      ),
      itemCount: videos.length,
      itemBuilder: (context, index) {
        final msg = videos[index];
        final playable = (msg.localFilePath != null &&
                File(msg.localFilePath!).existsSync())
            ? msg.localFilePath!
            : (msg.mediaUrl ?? '');

        return InkWell(
          onTap: () {
            final tempLink = LinkModel(
              id: 'grid_vid_${msg.id}',
              userId: '',
              title: 'Shared Video',
              originalUrl: playable,
              extractedMp4Url: playable,
              createdAt: DateTime.now(),
            );
            Navigator.of(context).push(VideoPlayerScreen.route(link: tempLink, isTempPlayback: true));
          },
          borderRadius: BorderRadius.circular(14),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: const Center(
              child: Icon(Icons.play_circle_fill_rounded,
                  color: Color(0xFF6366F1), size: 38),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLinksList(
      BuildContext context, List<DirectChatMessageModel> links) {
    if (links.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.link_off_rounded, color: Colors.white24, size: 40),
            SizedBox(height: 8),
            Text("No shared links yet",
                style: TextStyle(color: Colors.white38, fontSize: 13)),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      physics: const BouncingScrollPhysics(),
      itemCount: links.length,
      itemBuilder: (context, index) {
        final msg = links[index];
        final extra = msg.extraData ?? {};
        final title = extra['linkTitle'] ??
            extra['videoTitle'] ??
            'Shared Video Link';
        final url = extra['linkUrl'] ?? extra['videoUrl'] ?? '';

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF1E293B),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                ),
                child: const Icon(Icons.link_rounded,
                    color: Color(0xFF818CF8), size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      url,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white54, fontSize: 11),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.play_arrow_rounded,
                    color: Color(0xFF10B981)),
                onPressed: () {
                  final tempLink = LinkModel(
                    id: 'temp_link_${msg.id}',
                    userId: '',
                    title: title,
                    originalUrl: url,
                    extractedMp4Url: url,
                    createdAt: DateTime.now(),
                  );
                  Navigator.of(context)
                      .push(VideoPlayerScreen.route(link: tempLink, isTempPlayback: true));
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

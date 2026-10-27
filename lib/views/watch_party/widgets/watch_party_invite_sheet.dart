import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../models/watch_party_room_model.dart';
import '../../../providers/watch_party_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/deep_link_service.dart';
import '../../../utils/constants.dart';

class WatchPartyInviteSheet extends StatefulWidget {
  final WatchPartyProvider provider;
  final WatchPartyRoomModel room;

  const WatchPartyInviteSheet({
    super.key,
    required this.provider,
    required this.room,
  });

  static Future<void> show(BuildContext context, {
    required WatchPartyProvider provider,
    required WatchPartyRoomModel room,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: WatchPartyInviteSheet(provider: provider, room: room),
      ),
    );
  }

  @override
  State<WatchPartyInviteSheet> createState() => _WatchPartyInviteSheetState();
}

class _WatchPartyInviteSheetState extends State<WatchPartyInviteSheet> {
  // Configurable invitation settings
  bool _anyoneCanJoin = true; // Public 1-Tap Join vs Private
  bool _allowGuestSyncControls = true; // Shared Play/Pause
  bool _allowVoiceAndVideo = true; // Mic & Cam enabled
  bool _showQrCode = false;

  String _buildInvitationUrl() {
    final queryParams = <String, String>{
      'code': widget.room.roomCode,
      if (widget.room.videoTitle.isNotEmpty) 'title': widget.room.videoTitle,
      if (widget.room.originalUrl.isNotEmpty) 'url': widget.room.originalUrl,
      'autoJoin': _anyoneCanJoin ? 'true' : 'false',
      'sync': _allowGuestSyncControls ? 'shared' : 'hostOnly',
      'call': _allowVoiceAndVideo ? 'all' : 'voiceOnly',
    };

    final uri = Uri.parse('${DeepLinkService.baseShareHost}/room').replace(queryParameters: queryParams);
    return uri.toString();
  }

  void _copyLink() {
    HapticFeedback.lightImpact();
    final url = _buildInvitationUrl();
    Clipboard.setData(ClipboardData(text: url));
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text("Invitation Link #${widget.room.roomCode} copied!")),
          ],
        ),
        backgroundColor: AppColors.surface,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  void _shareToWhatsApp() {
    DeepLinkService.shareToWhatsApp(
      title: widget.room.videoTitle.isNotEmpty ? widget.room.videoTitle : 'Live Watch Party',
      url: widget.room.originalUrl,
      roomCode: widget.room.roomCode,
      shareType: 'room',
    );
  }

  void _shareViaOtherApps() {
    DeepLinkService.shareMediaWithThumbnail(
      title: widget.room.videoTitle.isNotEmpty ? widget.room.videoTitle : 'Live Watch Party',
      url: widget.room.originalUrl,
      roomCode: widget.room.roomCode,
      shareType: 'room',
    );
  }

  @override
  Widget build(BuildContext context) {
    final inviteUrl = _buildInvitationUrl();

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: AppColors.glassBorder),
          boxShadow: [
            BoxShadow(
              color: ThemeProvider.isCurrentLight
                  ? Colors.black.withValues(alpha: 0.1)
                  : Colors.black.withValues(alpha: 0.6),
              blurRadius: 30,
              spreadRadius: 5,
            ),
          ],
        ),
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Drag Indicator Handle
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.textMuted.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Header Row with Room Code Badge
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.group_add_rounded, color: AppColors.primary, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Watch Party Invitation",
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          "Room #${widget.room.roomCode} • Direct App Entry",
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: AppColors.textSecondary, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // Video Title Preview Pill
              if (widget.room.videoTitle.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.movie_filter_rounded, color: Colors.amberAccent, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.room.videoTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // Section 01: Join Access & Guest Permissions Configuration
              Text(
                "INVITATION SETTINGS",
                style: TextStyle(
                  color: AppColors.primaryLight,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 8),

              // Setting 1: Join Access Type (Anyone with Link vs Code Only)
              _buildSettingTile(
                icon: Icons.public_rounded,
                title: "1-Tap Auto Join",
                subtitle: _anyoneCanJoin
                    ? "Anyone with the link joins room directly without typing code"
                    : "Guests must enter or verify Room Code #${widget.room.roomCode}",
                value: _anyoneCanJoin,
                activeColor: AppColors.success,
                onChanged: (val) => setState(() => _anyoneCanJoin = val),
              ),

              const SizedBox(height: 8),

              // Setting 2: Guest Video Sync Controls
              _buildSettingTile(
                icon: Icons.sync_rounded,
                title: "Shared Sync Controls",
                subtitle: _allowGuestSyncControls
                    ? "All participants can play, pause, and seek video"
                    : "Only Host can control video playback",
                value: _allowGuestSyncControls,
                activeColor: const Color(0xFFA855F7),
                onChanged: (val) => setState(() => _allowGuestSyncControls = val),
              ),

              const SizedBox(height: 8),

              // Setting 3: Live Voice & Video Chat
              _buildSettingTile(
                icon: Icons.record_voice_over_rounded,
                title: "Voice & Video Chat",
                subtitle: _allowVoiceAndVideo
                    ? "Guests can use microphone & camera in call widget"
                    : "Muted by default (text chat only)",
                value: _allowVoiceAndVideo,
                activeColor: Colors.tealAccent,
                onChanged: (val) => setState(() => _allowVoiceAndVideo = val),
              ),

              const SizedBox(height: 16),

              // Section 02: Generated Smart Invitation URL Box
              Text(
                "SMART INVITATION LINK",
                style: TextStyle(
                  color: AppColors.primaryLight,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 8),

              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.black45,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.link_rounded, color: AppColors.primaryLight, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        inviteUrl,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: _copyLink,
                      icon: const Icon(Icons.copy_rounded, size: 12),
                      label: const Text("Copy", style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Quick Action Share Buttons Row
              Row(
                children: [
                  // WhatsApp Share Button
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _shareToWhatsApp,
                      icon: const Icon(Icons.share_rounded, size: 16),
                      label: const Text("Share to WhatsApp", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF25D366),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Share via Other Apps Button
                  InkWell(
                    onTap: _shareViaOtherApps,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: const Icon(
                        Icons.share_outlined,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // QR Code Toggle Button
                  InkWell(
                    onTap: () => setState(() => _showQrCode = !_showQrCode),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: _showQrCode
                            ? const Color(0xFFA855F7).withValues(alpha: 0.3)
                            : Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _showQrCode ? const Color(0xFFA855F7) : Colors.white12,
                        ),
                      ),
                      child: Icon(
                        Icons.qr_code_rounded,
                        color: _showQrCode ? const Color(0xFFA855F7) : Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),

              // QR Code View (Optional Expand)
              if (_showQrCode) ...[
                const SizedBox(height: 14),
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.4),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        QrImageView(
                          data: inviteUrl,
                          version: QrVersions.auto,
                          size: 160.0,
                          eyeStyle: const QrEyeStyle(
                            eyeShape: QrEyeShape.square,
                            color: Colors.black,
                          ),
                          dataModuleStyle: const QrDataModuleStyle(
                            dataModuleShape: QrDataModuleShape.square,
                            color: Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          "Scan to Join Instantly",
                          style: TextStyle(
                            color: Colors.black87,
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSettingTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required Color activeColor,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: activeColor.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: activeColor, size: 16),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 1.5),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.55),
                    fontSize: 10.5,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            activeThumbColor: activeColor,
            activeTrackColor: activeColor.withValues(alpha: 0.3),
            inactiveThumbColor: Colors.white60,
            inactiveTrackColor: Colors.white10,
            onChanged: onChanged,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ],
      ),
    );
  }
}

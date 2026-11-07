import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../models/direct_connection_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/direct_chat_provider.dart';
import '../../../utils/constants.dart';
import '../direct_chat_screen.dart';

class ChatConnectInviteSheet extends StatefulWidget {
  final String targetCode;
  final String targetUid;
  final String targetName;
  final String? targetPhoto;

  const ChatConnectInviteSheet({
    super.key,
    required this.targetCode,
    required this.targetUid,
    required this.targetName,
    this.targetPhoto,
  });

  static Future<void> show(
    BuildContext context, {
    required String targetCode,
    required String targetUid,
    required String targetName,
    String? targetPhoto,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ChatConnectInviteSheet(
        targetCode: targetCode,
        targetUid: targetUid,
        targetName: targetName,
        targetPhoto: targetPhoto,
      ),
    );
  }

  @override
  State<ChatConnectInviteSheet> createState() => _ChatConnectInviteSheetState();
}

class _ChatConnectInviteSheetState extends State<ChatConnectInviteSheet> {
  bool _isSending = false;
  String? _errorMessage;

  DirectConnectionModel? _findExistingConnection(
    DirectChatProvider chatProvider,
    String myUid,
  ) {
    for (final conn in chatProvider.connections) {
      final otherId = conn.getOtherUserId(myUid);
      if ((widget.targetUid.isNotEmpty && otherId == widget.targetUid) ||
          (widget.targetUid.isNotEmpty &&
              conn.connectionId ==
                  DirectConnectionModel.getCanonicalId(
                    myUid,
                    widget.targetUid,
                  ))) {
        return conn;
      }
    }
    return null;
  }

  Future<void> _handleConnect(DirectChatProvider chatProvider) async {
    if (_isSending) return;
    setState(() {
      _isSending = true;
      _errorMessage = null;
    });

    HapticFeedback.mediumImpact();

    try {
      final identifier = widget.targetUid.isNotEmpty
          ? widget.targetUid
          : widget.targetCode;
      final conn = await chatProvider.connectWithFriend(identifier);

      if (!mounted) return;

      if (conn != null) {
        HapticFeedback.heavyImpact();
        Navigator.of(context).pop(); // close sheet

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            content: Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "Connection request sent to ${widget.targetName}!",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            duration: const Duration(seconds: 3),
          ),
        );

        // Open direct chat screen immediately
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => DirectChatScreen(connection: conn),
          ),
        );
      } else {
        setState(() {
          _isSending = false;
          _errorMessage =
              "Could not send connection request. Please check PIN and try again.";
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _errorMessage = e.toString().replaceAll("Exception:", "").trim();
      });
    }
  }

  Future<void> _handleAccept(
    DirectChatProvider chatProvider,
    DirectConnectionModel conn,
  ) async {
    if (_isSending) return;
    setState(() {
      _isSending = true;
      _errorMessage = null;
    });

    HapticFeedback.mediumImpact();

    final updated = await chatProvider.acceptConnectionRequest(conn.connectionId);
    if (!mounted) return;

    if (updated != null) {
      HapticFeedback.heavyImpact();
      Navigator.of(context).pop();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          content: Text(
            "You are now connected with ${widget.targetName}!",
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ),
      );

      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => DirectChatScreen(connection: updated),
        ),
      );
    } else {
      setState(() {
        _isSending = false;
        _errorMessage = "Could not accept request. Please try again.";
      });
    }
  }

  void _openChat(DirectConnectionModel conn) {
    Navigator.of(context).pop();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DirectChatScreen(connection: conn),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final chatProvider = context.watch<DirectChatProvider>();
    final myUid = auth.userModel.uid;

    final existingConn = _findExistingConnection(chatProvider, myUid);
    final isAlreadyConnected = existingConn != null && existingConn.isConnected;
    final isIncoming = existingConn != null && existingConn.isIncomingRequest(myUid);
    final isOutgoing = existingConn != null && existingConn.isOutgoingRequest(myUid);

    final displayName = widget.targetName.isNotEmpty
        ? widget.targetName
        : (existingConn?.getOtherUserName(myUid) ?? 'Friend');
    final displayPhoto = widget.targetPhoto?.isNotEmpty == true
        ? widget.targetPhoto!
        : (existingConn?.getOtherUserPhoto(myUid) ?? '');

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          border: Border(top: BorderSide(color: AppColors.glassBorder, width: 1.5)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.4),
              blurRadius: 30,
              offset: const Offset(0, -10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 44,
                height: 4.5,
                decoration: BoxDecoration(
                  color: AppColors.textMuted.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Top Header & Close
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.link_rounded, color: AppColors.primary, size: 14),
                      const SizedBox(width: 5),
                      Text(
                        "CNEVOZ CONNECT",
                        style: TextStyle(
                          color: AppColors.primary,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                  color: AppColors.textMuted,
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 14),

            // User Avatar with Radiant Ring
            Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [
                        AppColors.primary,
                        const Color(0xFF38BDF8),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.35),
                        blurRadius: 20,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                ),
                CircleAvatar(
                  radius: 44,
                  backgroundColor: const Color(0xFF0F172A),
                  backgroundImage: displayPhoto.isNotEmpty
                      ? CachedNetworkImageProvider(displayPhoto)
                      : null,
                  child: displayPhoto.isEmpty
                      ? Text(
                          displayName.isNotEmpty
                              ? displayName[0].toUpperCase()
                              : '?',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 34,
                            fontWeight: FontWeight.bold,
                          ),
                        )
                      : null,
                ),
                Positioned(
                  bottom: 2,
                  right: 4,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981),
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.surface, width: 3),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Target Name
            Text(
              displayName,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 22,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.3,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),

            // PIN Badge
            if (widget.targetCode.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 4, bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.surfaceLight,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.glassBorder),
                ),
                child: Text(
                  "PIN: #${widget.targetCode}",
                  style: const TextStyle(
                    color: Color(0xFF0284C7),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'monospace',
                    letterSpacing: 0.5,
                  ),
                ),
              ),

            // Invitation Subtitle
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              child: Text(
                isAlreadyConnected
                    ? "You and $displayName are already connected on CNEVOZ Direct Chat."
                    : isIncoming
                        ? "$displayName sent you a direct connect request! Accept to start chatting."
                        : isOutgoing
                            ? "Connection request already sent to $displayName. Waiting for approval."
                            : "Connect with $displayName for private encrypted messaging, synchronized watch parties, and free HD calls.",
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  height: 1.4,
                ),
                textAlign: TextAlign.center,
              ),
            ),

            if (_errorMessage != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFFEF4444).withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: Color(0xFFEF4444),
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(
                          color: Color(0xFFEF4444),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 20),

            // Feature Chips
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.surfaceLight.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildFeatureItem(Icons.chat_bubble_outline_rounded, "Private Chat"),
                  Container(width: 1, height: 20, color: AppColors.glassBorder),
                  _buildFeatureItem(Icons.movie_filter_rounded, "Watch Party"),
                  Container(width: 1, height: 20, color: AppColors.glassBorder),
                  _buildFeatureItem(Icons.videocam_outlined, "HD Calls"),
                ],
              ),
            ),
            const SizedBox(height: 22),

            // Action Buttons
            if (isAlreadyConnected) ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 4,
                  ),
                  onPressed: () => _openChat(existingConn),
                  icon: const Icon(Icons.chat_rounded, size: 20),
                  label: const Text(
                    "Open Chat",
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ] else if (isIncoming) ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 4,
                  ),
                  onPressed: _isSending ? null : () => _handleAccept(chatProvider, existingConn),
                  icon: _isSending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_circle_rounded, size: 20),
                  label: Text(
                    _isSending ? "Accepting..." : "Accept Connection Request",
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ] else if (isOutgoing) ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 4,
                  ),
                  onPressed: () => _openChat(existingConn),
                  icon: const Icon(Icons.chat_bubble_rounded, size: 20),
                  label: const Text(
                    "Open Chat Room",
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ] else ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 4,
                  ),
                  onPressed: _isSending ? null : () => _handleConnect(chatProvider),
                  icon: _isSending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.person_add_rounded, size: 20),
                  label: Text(
                    _isSending ? "Sending Request..." : "Send Connect Request",
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 10),

            // Cancel / Close
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textMuted,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
                child: const Text(
                  "Maybe Later",
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeatureItem(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: AppColors.primary, size: 16),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

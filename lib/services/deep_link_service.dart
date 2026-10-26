import 'dart:async';
import 'dart:io';
import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../main.dart' show appNavigatorKey;
import '../models/link_model.dart';
import '../providers/auth_provider.dart';
import '../utils/constants.dart';
import '../utils/string_utils.dart';
import '../views/player/video_player_screen.dart';
import '../views/watch_party/watch_party_room_screen.dart';
import '../providers/watch_party_provider.dart';
import 'recent_stream_service.dart';

class DeepLinkService {
  static final AppLinks _appLinks = AppLinks();
  static StreamSubscription<Uri>? _linkSubscription;
  static bool _isInitialized = false;

  /// Base web redirect URL for generated share links
  static const String baseShareHost = "https://go-video-stream-server.onrender.com";

  /// 1. Create a Universal Smart Share URL for any Video or Media
  static String createVideoShareUrl({
    required String url,
    required String title,
    String? thumbnailUrl,
    String? category,
    String? linkId,
    String? shareType,
  }) {
    final cleanUrl = url.trim();
    final cleanTitle = StringUtils.cleanMediaTitle(title);
    final cleanThumb = thumbnailUrl?.trim() ?? '';
    final cleanCat = category?.trim() ?? '';

    final queryParams = <String, String>{
      'v': cleanUrl,
      't': cleanTitle,
      if (cleanThumb.isNotEmpty) 'th': cleanThumb,
      if (cleanCat.isNotEmpty && cleanCat.toLowerCase() != 'other') 'c': cleanCat,
      if (linkId != null && linkId.isNotEmpty) 'id': linkId,
      if (shareType != null && shareType.isNotEmpty && shareType != 'video') 'type': shareType,
    };

    final uri = Uri.parse('$baseShareHost/watch').replace(queryParameters: queryParams);
    return uri.toString();
  }

  /// 2. Create formatted Share Text with Clean Title & App Link
  static String createShareMessage({
    required String title,
    required String url,
    String? thumbnailUrl,
    String? category,
    String? shareType,
  }) {
    final cleanTitle = StringUtils.cleanMediaTitle(title);
    final shareUrl = createVideoShareUrl(
      url: url,
      title: cleanTitle,
      thumbnailUrl: thumbnailUrl,
      category: category,
      shareType: shareType,
    );

    return "🎬 $cleanTitle\n▶️ Open in CNEVOZ: $shareUrl";
  }

  /// 3. Share media with downloaded thumbnail attachment for WhatsApp & other apps
  static Future<void> shareMediaWithThumbnail({
    required String title,
    required String url,
    String? thumbnailUrl,
    String? category,
    String? shareType,
    String? linkId,
  }) async {
    final cleanTitle = StringUtils.cleanMediaTitle(title);
    final message = createShareMessage(
      title: cleanTitle,
      url: url,
      thumbnailUrl: thumbnailUrl,
      category: category,
      shareType: shareType,
    );

    String? localThumbPath;
    if (thumbnailUrl != null && thumbnailUrl.trim().isNotEmpty) {
      try {
        final uri = Uri.tryParse(thumbnailUrl.trim());
        if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
          final response = await http.get(uri).timeout(const Duration(seconds: 4));
          if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
            final tempDir = await getTemporaryDirectory();
            final isPng = thumbnailUrl.toLowerCase().contains('.png');
            final ext = isPng ? 'png' : 'jpg';
            final file = File('${tempDir.path}/share_thumb_${DateTime.now().millisecondsSinceEpoch}.$ext');
            await file.writeAsBytes(response.bodyBytes);
            localThumbPath = file.path;
          }
        }
      } catch (e) {
        debugPrint("DeepLinkService: Thumbnail download error: $e");
      }
    }

    if (localThumbPath != null && File(localThumbPath).existsSync()) {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(localThumbPath)],
          text: message,
          subject: cleanTitle,
        ),
      );
    } else {
      await SharePlus.instance.share(
        ShareParams(
          text: message,
          subject: cleanTitle,
        ),
      );
    }
  }

  /// 4. Create a Watch Party Room Share URL
  static String createRoomShareUrl(String roomCode) {
    return "$baseShareHost/room?code=$roomCode";
  }

  /// 5. Initialize Deep Link Listening (both cold start and live streams)
  static void init() {
    if (_isInitialized) return;
    _isInitialized = true;

    // Handle initial link (cold start)
    _appLinks.getInitialLink().then((uri) {
      if (uri != null) {
        debugPrint("DeepLinkService: Initial cold start URI: $uri");
        Future.delayed(const Duration(milliseconds: 700), () {
          handleUri(uri);
        });
      }
    }).catchError((err) {
      debugPrint("DeepLinkService getInitialLink error: $err");
    });

    // Handle incoming links while app is running in background/foreground
    _linkSubscription = _appLinks.uriLinkStream.listen((uri) {
      debugPrint("DeepLinkService: Incoming URI stream: $uri");
      handleUri(uri);
    }, onError: (err) {
      debugPrint("DeepLinkService uriLinkStream error: $err");
    });
  }

  /// 6. Handle any incoming deep link URI (heyev:// or https://...)
  static void handleUri(Uri uri) {
    try {
      debugPrint("DeepLinkService handling URI: $uri");

      // Extract parameters from query or path
      String? url = uri.queryParameters['v'] ??
          uri.queryParameters['url'] ??
          uri.queryParameters['stream'] ??
          uri.queryParameters['link'];

      final rawTitle = uri.queryParameters['t'] ??
          uri.queryParameters['title'] ??
          uri.queryParameters['name'] ??
          'Shared Video';
      final cleanTitle = StringUtils.cleanMediaTitle(rawTitle);

      final thumb = uri.queryParameters['th'] ??
          uri.queryParameters['thumb'] ??
          uri.queryParameters['thumbnail'] ??
          '';

      final category = uri.queryParameters['c'] ??
          uri.queryParameters['cat'] ??
          uri.queryParameters['category'] ??
          'Shared Stream';

      final roomCode = uri.queryParameters['code'] ??
          uri.queryParameters['room'] ??
          uri.queryParameters['roomCode'];

      // If URL is in scheme path like cnevoz://play?url=... or heyev://play?url=...
      if (url == null && (uri.scheme == 'heyev' || uri.scheme == 'cnevoz') && uri.host.isNotEmpty && uri.host.startsWith('http')) {
        url = uri.host + uri.path;
      }

      final navContext = appNavigatorKey.currentContext;
      if (navContext == null) {
        // Retry once navigator is ready
        Future.delayed(const Duration(milliseconds: 600), () => handleUri(uri));
        return;
      }

      // Route 1: Watch Party Room Auto-Join
      if (roomCode != null && roomCode.isNotEmpty && (url == null || url.isEmpty)) {
        final authUser = navContext.read<AuthProvider>().userModel;
        final partyProvider = navContext.read<WatchPartyProvider>();

        ScaffoldMessenger.of(navContext).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "Joining Watch Party Room #$roomCode...",
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFFA855F7),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );

        partyProvider.joinRoom(
          roomCode: roomCode,
          guestUser: authUser,
        ).then((success) {
          if (success && navContext.mounted) {
            appNavigatorKey.currentState?.push(
              MaterialPageRoute(builder: (_) => const WatchPartyRoomScreen()),
            );
          } else if (!success && navContext.mounted) {
            ScaffoldMessenger.of(navContext).showSnackBar(
              SnackBar(
                content: Text("Failed to join room #$roomCode. It may have ended."),
                backgroundColor: AppColors.danger,
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
        });
        return;
      }

      // Route 2: Video Stream Playback
      if (url != null && url.isNotEmpty) {
        final authUser = navContext.read<AuthProvider>().userModel;
        final linkModel = LinkModel(
          id: 'shared_${DateTime.now().millisecondsSinceEpoch}',
          userId: authUser.uid.isNotEmpty ? authUser.uid : 'guest',
          userName: authUser.displayName.isNotEmpty ? authUser.displayName : 'Shared User',
          userAvatar: authUser.photoUrl,
          title: cleanTitle,
          originalUrl: url,
          thumbnailUrl: thumb,
          category: category,
          isPublic: false,
          createdAt: DateTime.now(),
        );

        // Record in recent stream service
        RecentStreamService.addOrUpdateStreamItem(
          RecentStreamItem(
            url: url,
            title: cleanTitle,
            thumbnailUrl: thumb,
            category: category,
            timestamp: DateTime.now(),
          ),
        );

        // Open video player directly!
        appNavigatorKey.currentState?.push(
          VideoPlayerScreen.route(link: linkModel, isTempPlayback: true),
        );

        ScaffoldMessenger.of(navContext).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.play_circle_filled_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "Playing: $cleanTitle",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
    } catch (e) {
      debugPrint("DeepLinkService handleUri error: $e");
    }
  }

  static void dispose() {
    _linkSubscription?.cancel();
    _isInitialized = false;
  }
}

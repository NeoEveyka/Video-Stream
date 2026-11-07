import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../main.dart' show appNavigatorKey;
import '../models/link_model.dart';
import '../providers/auth_provider.dart';
import '../utils/constants.dart';
import '../utils/string_utils.dart';
import '../views/watch_party/watch_party_room_screen.dart';
import '../providers/watch_party_provider.dart';
import 'recent_stream_service.dart';
import 'plugin_playback_helper.dart';
import 'plugin_service.dart';
import 'cloudflare_db_service.dart';
import '../models/direct_connection_model.dart';
import '../providers/direct_chat_provider.dart';
import '../views/chat/direct_chat_screen.dart';
import '../views/chat/widgets/chat_connect_invite_sheet.dart';
import '../views/plugins/hotpic/hotpic_album_detail_screen.dart';

class DeepLinkService {
  static final AppLinks _appLinks = AppLinks();
  static StreamSubscription<Uri>? _linkSubscription;
  static bool _isInitialized = false;

  /// High-Speed Cloudflare Edge Server host for share links
  static const String baseShareHost = AppConstants.cfWorkerHost;

  /// In-memory cache for generated short links to avoid redundant network calls
  static final Map<String, String> _shortLinkCache = {};

  /// 1. Asynchronously create a short, clean, high-conversion Share URL via Cloudflare Edge
  static Future<String> createShortShareUrl({
    required String url,
    required String title,
    String? thumbnailUrl,
    String? category,
    String? shareType,
    String? linkId,
    String? roomCode,
  }) async {
    final cleanUrl = url.trim();
    final cleanTitle = StringUtils.cleanMediaTitle(title);
    final cleanThumb = thumbnailUrl?.trim() ?? '';
    final cleanCat = category?.trim() ?? '';
    final cleanRoom = roomCode?.trim() ?? '';
    final cleanType = shareType?.trim() ?? 'video';

    final cacheKey = '$cleanUrl|$cleanRoom|$cleanTitle';
    if (_shortLinkCache.containsKey(cacheKey)) {
      return _shortLinkCache[cacheKey]!;
    }

    try {
      final endpoint = Uri.parse('$baseShareHost/api/share/shorten');
      final response = await http
          .post(
            endpoint,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'url': cleanUrl,
              'title': cleanTitle,
              'thumbnailUrl': cleanThumb,
              'category': cleanCat,
              'shareType': cleanType,
              'linkId': linkId,
              'roomCode': cleanRoom,
            }),
          )
          .timeout(const Duration(milliseconds: 3200));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body);
        if (data is Map &&
            data['success'] == true &&
            data['shortUrl'] != null) {
          final shortUrl = data['shortUrl'].toString();
          _shortLinkCache[cacheKey] = shortUrl;
          return shortUrl;
        }
      }
    } catch (e) {
      debugPrint(
        "DeepLinkService: Short link API error: $e. Falling back to compact URL.",
      );
    }

    // Fallback if offline or API unreachable
    final fallbackUrl = createVideoShareUrl(
      url: cleanUrl,
      title: cleanTitle,
      thumbnailUrl: cleanThumb,
      category: cleanCat,
      shareType: cleanType,
      roomCode: cleanRoom,
    );
    _shortLinkCache[cacheKey] = fallbackUrl;
    return fallbackUrl;
  }

  /// 2. Synchronous fallback for building standard or direct share URLs
  static String createVideoShareUrl({
    required String url,
    required String title,
    String? thumbnailUrl,
    String? category,
    String? linkId,
    String? shareType,
    String? roomCode,
  }) {
    if (roomCode != null && roomCode.isNotEmpty) {
      return createRoomShareUrl(roomCode);
    }

    final cleanUrl = url.trim();
    final cleanTitle = StringUtils.cleanMediaTitle(title);
    final cleanThumb = thumbnailUrl?.trim() ?? '';
    final cleanCat = category?.trim() ?? '';
    final isAlbum = shareType == 'hotpic_album' ||
        shareType == 'album' ||
        cleanCat.toLowerCase() == 'hotpic album' ||
        cleanCat.toLowerCase() == 'album' ||
        cleanUrl.toLowerCase().contains('/album/');
    final effectiveShareType = shareType ?? (isAlbum ? 'hotpic_album' : 'video');

    final queryParams = <String, String>{
      'v': cleanUrl,
      't': cleanTitle,
      if (cleanThumb.isNotEmpty) 'th': cleanThumb,
      if (cleanCat.isNotEmpty && cleanCat.toLowerCase() != 'other')
        'c': cleanCat,
      if (linkId != null && linkId.isNotEmpty) 'id': linkId,
      if (effectiveShareType != 'video')
        'type': effectiveShareType,
    };

    final uri = Uri.parse(
      '$baseShareHost/watch',
    ).replace(queryParameters: queryParams);
    return uri.toString();
  }

  /// 3. Create formatted, engaging Share Message with Clean Title, Short Link & App Prompt
  static Future<String> createShareMessage({
    required String title,
    required String url,
    String? thumbnailUrl,
    String? category,
    String? shareType,
    String? linkId,
    String? roomCode,
  }) async {
    final cleanTitle = StringUtils.cleanMediaTitle(title);
    final isRoom = roomCode != null && roomCode.isNotEmpty;
    final isAlbum = shareType == 'hotpic_album' ||
        shareType == 'album' ||
        category?.toLowerCase() == 'hotpic album' ||
        category?.toLowerCase() == 'album' ||
        url.toLowerCase().contains('/album/');

    final shareUrl = await createShortShareUrl(
      url: url,
      title: cleanTitle,
      thumbnailUrl: thumbnailUrl,
      category: category,
      shareType: shareType ?? (isAlbum ? 'hotpic_album' : 'video'),
      linkId: linkId,
      roomCode: roomCode,
    );

    if (isRoom) {
      return "🍿 Join my Watch Party on CNEVOZ!\n"
          "🎬 Watching: $cleanTitle\n"
          "🔑 Room Code: #$roomCode\n\n"
          "⚡ Open in CNEVOZ:\n$shareUrl\n\n"
          "📲 Don't have the app? Tap the link to install & watch together!";
    }

    if (isAlbum) {
      return "📁 $cleanTitle\n"
          "🖼️ View Album: $shareUrl\n\n"
          "⚡ Tap the link to view the complete album directly in CNEVOZ App or in browser.";
    }

    return "🎬 $cleanTitle\n"
        "▶️ Watch in HD: $shareUrl\n\n"
        "⚡ Tap the link to open directly in CNEVOZ App or in browser.";
  }

  /// 4. Direct One-Tap Share to WhatsApp
  static Future<void> shareToWhatsApp({
    required String title,
    required String url,
    String? thumbnailUrl,
    String? category,
    String? shareType,
    String? linkId,
    String? roomCode,
  }) async {
    final cleanTitle = StringUtils.cleanMediaTitle(title);
    final message = await createShareMessage(
      title: cleanTitle,
      url: url,
      thumbnailUrl: thumbnailUrl,
      category: category,
      shareType: shareType,
      linkId: linkId,
      roomCode: roomCode,
    );

    // Try direct WhatsApp URL scheme first
    final waUri = Uri.parse(
      "whatsapp://send?text=${Uri.encodeComponent(message)}",
    );
    final waWebUri = Uri.parse(
      "https://wa.me/?text=${Uri.encodeComponent(message)}",
    );

    try {
      if (await canLaunchUrl(waUri)) {
        await launchUrl(waUri, mode: LaunchMode.externalApplication);
        return;
      } else if (await canLaunchUrl(waWebUri)) {
        await launchUrl(waWebUri, mode: LaunchMode.externalApplication);
        return;
      }
    } catch (e) {
      debugPrint("Direct WhatsApp launch error: $e");
    }

    // Fallback to system share sheet with thumbnail
    await shareMediaWithThumbnail(
      title: cleanTitle,
      url: url,
      thumbnailUrl: thumbnailUrl,
      category: category,
      shareType: shareType,
      linkId: linkId,
      roomCode: roomCode,
    );
  }

  /// 5. Share media with downloaded thumbnail attachment for WhatsApp & other apps
  static Future<void> shareMediaWithThumbnail({
    required String title,
    required String url,
    String? thumbnailUrl,
    String? category,
    String? shareType,
    String? linkId,
    String? roomCode,
  }) async {
    final cleanTitle = StringUtils.cleanMediaTitle(title);
    final message = await createShareMessage(
      title: cleanTitle,
      url: url,
      thumbnailUrl: thumbnailUrl,
      category: category,
      shareType: shareType,
      linkId: linkId,
      roomCode: roomCode,
    );

    String? localThumbPath;
    if (thumbnailUrl != null && thumbnailUrl.trim().isNotEmpty) {
      try {
        final uri = Uri.tryParse(thumbnailUrl.trim());
        if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
          final response = await http
              .get(uri)
              .timeout(const Duration(seconds: 4));
          if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
            final tempDir = await getTemporaryDirectory();
            final isPng = thumbnailUrl.toLowerCase().contains('.png');
            final ext = isPng ? 'png' : 'jpg';
            final file = File(
              '${tempDir.path}/share_thumb_${DateTime.now().millisecondsSinceEpoch}.$ext',
            );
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
        ShareParams(text: message, subject: cleanTitle),
      );
    }
  }

  /// 6. Create a Watch Party Room Share URL
  static String createRoomShareUrl(String roomCode) {
    return "$baseShareHost/room?code=$roomCode";
  }

  /// 6b. Create a Universal Clickable Direct Chat Connect URL
  static String createConnectUrl({
    required String connectCode,
    required String uid,
    required String displayName,
    String? photoUrl,
  }) {
    final cleanCode = connectCode.replaceAll('#', '').trim();
    final cleanName = Uri.encodeComponent(
      displayName.trim().isNotEmpty ? displayName.trim() : 'User',
    );
    final cleanPhoto = (photoUrl != null && photoUrl.trim().isNotEmpty)
        ? '&photo=${Uri.encodeComponent(photoUrl.trim())}'
        : '';
    return '$baseShareHost/connect?code=$cleanCode&uid=$uid&name=$cleanName$cleanPhoto';
  }

  /// 7. Initialize Deep Link Listening (both cold start and live streams)
  static void init() {
    if (_isInitialized) return;
    _isInitialized = true;

    // Handle initial link (cold start)
    _appLinks
        .getInitialLink()
        .then((uri) {
          if (uri != null) {
            debugPrint("DeepLinkService: Initial cold start URI: $uri");
            Future.delayed(const Duration(milliseconds: 700), () {
              handleUri(uri);
            });
          }
        })
        .catchError((err) {
          debugPrint("DeepLinkService getInitialLink error: $err");
        });

    // Handle incoming links while app is running in background/foreground
    _linkSubscription = _appLinks.uriLinkStream.listen(
      (uri) {
        debugPrint("DeepLinkService: Incoming URI stream: $uri");
        handleUri(uri);
      },
      onError: (err) {
        debugPrint("DeepLinkService uriLinkStream error: $err");
      },
    );
  }

  /// 8. Handle any incoming deep link URI (cnevoz://, heyev://, linkstream://, or https://...)
  static Future<void> handleUri(Uri uri) async {
    try {
      debugPrint("DeepLinkService handling incoming URI: $uri");

      final navContext = appNavigatorKey.currentContext;
      if (navContext == null) {
        // Retry once navigator is ready
        Future.delayed(const Duration(milliseconds: 600), () => handleUri(uri));
        return;
      }

      // Check if this is a Direct Chat Connect link (cnevoz://connect, linkstream://connect, or https://.../connect)
      if (_isConnectUri(uri)) {
        await _handleConnectUri(navContext, uri);
        return;
      }

      // Check if this is a short link ID (/s/:id or /v/:id or query id=)
      String? shortId;
      if (uri.path.startsWith('/s/')) {
        shortId = uri.path.replaceFirst('/s/', '').trim();
      } else if (uri.path.startsWith('/v/')) {
        shortId = uri.path.replaceFirst('/v/', '').trim();
      } else if (uri.path.startsWith('/r/')) {
        final rCode = uri.path.replaceFirst('/r/', '').trim();
        if (rCode.isNotEmpty) {
          _routeToWatchParty(navContext, rCode);
          return;
        }
      } else if (uri.scheme == 'cnevoz' || uri.scheme == 'heyev') {
        shortId = uri.queryParameters['id'] ?? uri.queryParameters['s'];
      }

      String? url =
          uri.queryParameters['v'] ??
          uri.queryParameters['url'] ??
          uri.queryParameters['stream'] ??
          uri.queryParameters['link'];

      String rawTitle =
          uri.queryParameters['t'] ??
          uri.queryParameters['title'] ??
          uri.queryParameters['name'] ??
          'Shared Video';

      String thumb =
          uri.queryParameters['th'] ??
          uri.queryParameters['thumb'] ??
          uri.queryParameters['thumbnail'] ??
          '';

      String category =
          uri.queryParameters['c'] ??
          uri.queryParameters['cat'] ??
          uri.queryParameters['category'] ??
          'Shared Stream';

      String? roomCode =
          uri.queryParameters['code'] ??
          uri.queryParameters['room'] ??
          uri.queryParameters['roomCode'];
      String? linkId =
          uri.queryParameters['id'] ?? uri.queryParameters['linkId'];
      String? shareType =
          uri.queryParameters['type'] ?? uri.queryParameters['shareType'];

      if (uri.host == 'album' ||
          uri.path == '/album' ||
          uri.path.startsWith('/album/') ||
          uri.path.startsWith('/a/')) {
        shareType = 'hotpic_album';
        category = 'HotPic Album';
      }

      // If we have a shortId and no direct url, fetch metadata from backend API
      if (shortId != null &&
          shortId.isNotEmpty &&
          (url == null || url.isEmpty)) {
        ScaffoldMessenger.of(navContext).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "Resolving shared link #$shortId...",
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF7C3AED),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );

        try {
          final shareHost =
              (uri.host.isNotEmpty &&
                  (uri.host.contains('surify.online') ||
                      uri.host.contains('workers.dev')))
              ? 'https://${uri.host}'
              : baseShareHost;
          final res = await http
              .get(Uri.parse('$shareHost/api/share/$shortId'))
              .timeout(const Duration(seconds: 4));
          if (res.statusCode == 200) {
            final body = jsonDecode(res.body);
            if (body is Map &&
                body['success'] == true &&
                body['share'] != null) {
              final share = body['share'] as Map;
              url = share['url']?.toString();
              rawTitle = share['title']?.toString() ?? rawTitle;
              thumb = share['thumbnailUrl']?.toString() ?? thumb;
              category = share['category']?.toString() ?? category;
              roomCode = share['roomCode']?.toString();
              linkId = share['linkId']?.toString() ?? linkId;
              shareType = share['shareType']?.toString() ??
                  share['share_type']?.toString() ??
                  shareType;
            }
          }
        } catch (e) {
          debugPrint("DeepLinkService: Error fetching share metadata: $e");
        }
      }

      final cleanTitle = StringUtils.cleanMediaTitle(rawTitle);

      // If URL is in scheme path like cnevoz://play?url=... or heyev://play?url=...
      if (url == null &&
          (uri.scheme == 'heyev' || uri.scheme == 'cnevoz') &&
          uri.host.isNotEmpty &&
          uri.host.startsWith('http')) {
        url = uri.host + uri.path;
      }

      _openSharedMedia(
        url: url,
        cleanTitle: cleanTitle,
        thumb: thumb,
        category: category,
        roomCode: roomCode,
        linkId: linkId,
        shareType: shareType,
      );
    } catch (e) {
      debugPrint("DeepLinkService handleUri error: $e");
    }
  }

  static Future<void> _openSharedMedia({
    required String? url,
    required String cleanTitle,
    required String thumb,
    required String category,
    required String? roomCode,
    String? linkId,
    String? shareType,
  }) async {
    final navContext = appNavigatorKey.currentContext;
    if (navContext == null) return;

    // Route 1: Watch Party Room Auto-Join
    if (roomCode != null &&
        roomCode.isNotEmpty &&
        (url == null || url.isEmpty)) {
      _routeToWatchParty(navContext, roomCode);
      return;
    }

    if (url == null || url.isEmpty) return;

    // Route 2: HotPic Album Direct Detail Screen (Open Album directly, NOT Video Player!)
    final isHotpicAlbum = shareType == 'hotpic_album' ||
        shareType == 'album' ||
        category.toLowerCase() == 'hotpic album' ||
        category.toLowerCase() == 'album' ||
        url.toLowerCase().contains('/album/') ||
        (url.toLowerCase().contains('hotpic') && url.toLowerCase().contains('album')) ||
        (linkId?.startsWith('hotpic_album_') == true);

    if (isHotpicAlbum) {
      final hotpicPlugin = PluginService.hotpicOfficialPlugin;
      final ready = await PluginPlaybackHelper.checkAndPromptPluginInstallation(
        navContext,
        hotpicPlugin,
      );
      if (!ready || !navContext.mounted) return;

      Navigator.push(
        navContext,
        MaterialPageRoute(
          builder: (_) => HotPicAlbumDetailScreen(
            albumUrlOrId: url,
            initialTitle: cleanTitle.isNotEmpty ? cleanTitle : 'HotPic Album',
            initialCoverUrl: thumb.isNotEmpty ? thumb : null,
          ),
        ),
      );

      ScaffoldMessenger.of(navContext).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(
                Icons.photo_library_rounded,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  "Opening Album: $cleanTitle",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF6366F1),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
      return;
    }

    // Route 3: Video Stream Direct Playback
    final authUser = navContext.read<AuthProvider>().userModel;
    final effectiveId = (linkId != null && linkId.isNotEmpty)
        ? linkId
        : 'shared_${DateTime.now().millisecondsSinceEpoch}';

    final detectedPlugin = PluginPlaybackHelper.detectPlugin(
      url: url,
      linkId: effectiveId,
      category: category,
      title: cleanTitle,
    );

      String finalId = effectiveId;
      if (detectedPlugin != null) {
        if (detectedPlugin.isHdhub && !finalId.startsWith('hd_')) {
          finalId = 'hd_$finalId';
        } else if (detectedPlugin.isFrameXTV &&
            !finalId.startsWith('framextv_')) {
          finalId = 'framextv_$finalId';
        } else if (detectedPlugin.isWowMovie && !finalId.startsWith('wowmovie_')) {
          finalId = 'wowmovie_$finalId';
        } else if (detectedPlugin.isVegaMovies && !finalId.startsWith('vm_')) {
          finalId = 'vm_$finalId';
        } else if (detectedPlugin.isDesi49 && !finalId.startsWith('desi49_')) {
          finalId = 'desi49_$finalId';
        } else if (detectedPlugin.isKamaBaba && !finalId.startsWith('kb_')) {
          finalId = 'kb_$finalId';
        } else if (detectedPlugin.isPimpbunny &&
            !finalId.startsWith('pimpbunny_')) {
          finalId = 'pimpbunny_$finalId';
        } else if (detectedPlugin.isPornhub && !finalId.startsWith('pornhub_')) {
          finalId = 'pornhub_$finalId';
        } else if (detectedPlugin.isXHamster && !finalId.startsWith('xhamster_')) {
          finalId = 'xhamster_$finalId';
        }
      }

      final linkModel = LinkModel(
        id: finalId,
        userId: authUser.uid.isNotEmpty ? authUser.uid : 'guest',
        userName: authUser.displayName.isNotEmpty
            ? authUser.displayName
            : 'Shared User',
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

      // Open video player through plugin handler!
      PluginPlaybackHelper.playSharedMedia(navContext, link: linkModel);

      ScaffoldMessenger.of(navContext).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(
                Icons.play_circle_filled_rounded,
                color: Colors.white,
                size: 20,
              ),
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
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
  }

  static void _routeToWatchParty(BuildContext navContext, String roomCode) {
    final authUser = navContext.read<AuthProvider>().userModel;
    final partyProvider = navContext.read<WatchPartyProvider>();

    ScaffoldMessenger.of(navContext).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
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

    partyProvider.joinRoom(roomCode: roomCode, guestUser: authUser).then((
      success,
    ) {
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
  }

  /// Check if the URI represents a Direct Chat connect link
  static bool _isConnectUri(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase();

    if (scheme == 'linkstream' || scheme == 'cnevoz' || scheme == 'heyev') {
      if (host == 'connect' || path == '/connect' || path.startsWith('/connect')) {
        return true;
      }
    }

    if (path == '/connect' ||
        path.startsWith('/connect') ||
        path == '/c' ||
        path.startsWith('/c/')) {
      return true;
    }

    if (uri.queryParameters.containsKey('code') &&
        (uri.queryParameters.containsKey('uid') ||
            uri.queryParameters.containsKey('name') ||
            uri.toString().contains('connect'))) {
      return true;
    }

    return false;
  }

  /// Handle incoming connect link with automatic routing
  static Future<void> _handleConnectUri(BuildContext navContext, Uri uri) async {
    try {
      String code = uri.queryParameters['code'] ?? '';
      if (code.isEmpty &&
          uri.pathSegments.length >= 2 &&
          (uri.pathSegments[0] == 'c' || uri.pathSegments[0] == 'connect')) {
        code = uri.pathSegments[1];
      }
      code = code.replaceAll('#', '').trim();

      String targetUid =
          uri.queryParameters['uid'] ?? uri.queryParameters['userId'] ?? '';
      String targetName =
          uri.queryParameters['name'] ?? uri.queryParameters['userName'] ?? '';
      String targetPhoto =
          uri.queryParameters['photo'] ?? uri.queryParameters['avatar'] ?? '';

      // If missing name or UID, attempt to resolve via Cloudflare Edge
      if ((targetName.isEmpty || targetUid.isEmpty) && code.length == 6) {
        try {
          final resolved =
              await CloudflareDbService.instance.resolveConnectCode(code);
          if (resolved != null) {
            if (targetUid.isEmpty && resolved['userId'] != null) {
              targetUid = resolved['userId'].toString();
            }
            if (targetName.isEmpty && resolved['userName'] != null) {
              targetName = resolved['userName'].toString();
            }
            if (targetPhoto.isEmpty && resolved['userPhoto'] != null) {
              targetPhoto = resolved['userPhoto'].toString();
            }
          }
        } catch (e) {
          debugPrint("DeepLinkService: Error resolving connect code: $e");
        }
      }

      if (targetName.isEmpty) targetName = 'Friend';

      final activeContext = appNavigatorKey.currentContext;
      if (activeContext == null || !activeContext.mounted) return;

      // Check current authentication state
      final auth = activeContext.read<AuthProvider>();
      if (!auth.isAuthenticated || auth.userModel.uid.isEmpty) {
        ScaffoldMessenger.of(activeContext).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.lock_outline_rounded,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "Please sign in to connect with $targetName.",
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFFEF4444),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
        return;
      }

      final myUid = auth.userModel.uid;
      final chatProvider = activeContext.read<DirectChatProvider>();

      // Check if connecting with self
      if ((targetUid.isNotEmpty && targetUid == myUid) ||
          (code.isNotEmpty &&
              chatProvider.userConnectCode.isNotEmpty &&
              chatProvider.userConnectCode == code)) {
        ScaffoldMessenger.of(activeContext).showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: Colors.white,
                  size: 20,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "This is your own connect link!",
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF3B82F6),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
        return;
      }

      // Check if already connected
      DirectConnectionModel? existingConn;
      for (final c in chatProvider.connections) {
        final otherId = c.getOtherUserId(myUid);
        if ((targetUid.isNotEmpty && otherId == targetUid) ||
            (targetUid.isNotEmpty &&
                c.connectionId ==
                    DirectConnectionModel.getCanonicalId(
                      myUid,
                      targetUid,
                    ))) {
          existingConn = c;
          break;
        }
      }

      // If already connected, take directly to chat as requested!
      if (existingConn != null && existingConn.isConnected) {
        Navigator.of(activeContext).push(
          MaterialPageRoute(
            builder: (_) => DirectChatScreen(connection: existingConn!),
          ),
        );

        ScaffoldMessenger.of(activeContext).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.chat_bubble_outline_rounded,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "Already connected with $targetName! Opening chat...",
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            duration: const Duration(seconds: 2),
          ),
        );
        return;
      }

      // If not connected yet or request is pending, show the systematic Connect Invite sheet!
      ChatConnectInviteSheet.show(
        activeContext,
        targetCode: code,
        targetUid: targetUid,
        targetName: targetName,
        targetPhoto: targetPhoto,
      );
    } catch (e) {
      debugPrint("DeepLinkService: Error handling connect URI: $e");
    }
  }

  static void dispose() {
    _linkSubscription?.cancel();
    _isInitialized = false;
  }
}

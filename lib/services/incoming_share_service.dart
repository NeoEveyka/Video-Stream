import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import '../views/chat/widgets/incoming_share_sheet.dart';
import 'url_extractor_service.dart';

class IncomingShareService {
  static final IncomingShareService instance = IncomingShareService._internal();
  IncomingShareService._internal();

  StreamSubscription<List<SharedMediaFile>>? _intentMediaStreamSubscription;
  IncomingSharePayload? _pendingPayload;
  bool _isShowingSheet = false;
  bool _isMainLayoutMounted = false;
  BuildContext? _activeContext;
  DateTime? _lastHandledTime;

  /// Initialize early in app lifecycle
  void init() {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      return;
    }

    if (_intentMediaStreamSubscription != null) return;

    // 1. Listen for incoming shares while app is open in background/memory
    _intentMediaStreamSubscription =
        ReceiveSharingIntent.instance.getMediaStream().listen(
      (value) {
        if (value.isNotEmpty) {
          _handleSharedMedia(value);
        }
      },
      onError: (err) {
        debugPrint("ReceiveSharingIntent getMediaStream error: $err");
      },
    );

    // 2. Handle sharing intent when app is cold-started from system share
    ReceiveSharingIntent.instance.getInitialMedia().then((value) {
      if (value.isNotEmpty) {
        _handleSharedMedia(value);
      }
      ReceiveSharingIntent.instance.reset();
    }).catchError((err) {
      debugPrint("ReceiveSharingIntent getInitialMedia error: $err");
    });
  }

  /// Called whenever MainLayoutScreen is mounted or re-focused
  void setMainLayoutReady(BuildContext context, bool isMounted) {
    _isMainLayoutMounted = isMounted;
    if (isMounted) {
      _activeContext = context;
      if (_pendingPayload != null) {
        final payload = _pendingPayload!;
        _pendingPayload = null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _presentShareSheet(context, payload);
        });
      }
    } else {
      if (_activeContext == context) {
        _activeContext = null;
      }
    }
  }

  Future<void> _handleSharedMedia(List<SharedMediaFile> files) async {
    if (files.isEmpty) return;

    // Debounce to prevent dual triggers from initial + stream
    final now = DateTime.now();
    if (_lastHandledTime != null &&
        now.difference(_lastHandledTime!).inMilliseconds < 1200) {
      return;
    }
    _lastHandledTime = now;

    final first = files.first;
    final path = first.path;
    final mimeType = first.mimeType?.toLowerCase() ?? '';
    final type = first.type;

    debugPrint("IncomingShareService: Received share payload: path=$path, type=$type, mime=$mimeType");

    // 1. Detect if it's a URL in text or url type
    final cleanUrl = _extractUrl(path);
    final isUrl = cleanUrl != null && cleanUrl.isNotEmpty;

    // 2. Detect if it's a video file or stream
    final isVideoFile = type == SharedMediaType.video ||
        mimeType.startsWith('video') ||
        _hasExtension(path, ['.mp4', '.mkv', '.mov', '.avi', '.webm', '.flv', '.ts', '.3gp', '.m4v']);

    // 3. Detect if it's an image
    final isImageFile = type == SharedMediaType.image ||
        mimeType.startsWith('image') ||
        _hasExtension(path, ['.jpg', '.jpeg', '.png', '.webp', '.gif', '.bmp']);

    String finalTitle = "";
    String? finalThumbnail = first.thumbnail;
    String mediaType = 'link';

    if (isVideoFile && !isUrl) {
      mediaType = 'video';
      final fileName = path.split(Platform.pathSeparator).last;
      finalTitle = fileName.isNotEmpty ? fileName : "Shared Video";
    } else if (isImageFile && !isUrl) {
      mediaType = 'image';
      final fileName = path.split(Platform.pathSeparator).last;
      finalTitle = fileName.isNotEmpty ? fileName : "Shared Image";
      finalThumbnail ??= path;
    } else if (isUrl) {
      mediaType = 'link';
      // Attempt fast title guess from URL or YouTube
      final uri = Uri.tryParse(cleanUrl);
      if (cleanUrl.contains('youtube.com') || cleanUrl.contains('youtu.be')) {
        finalTitle = "YouTube Video";
        final videoId = _extractYouTubeId(cleanUrl);
        if (videoId != null) {
          finalThumbnail = "https://img.youtube.com/vi/$videoId/hqdefault.jpg";
        }
      } else {
        finalTitle = uri?.pathSegments.isNotEmpty == true && uri!.pathSegments.last.isNotEmpty
            ? uri.pathSegments.last
            : (uri?.host ?? cleanUrl);
      }
    } else {
      mediaType = 'text';
      finalTitle = path.length > 50 ? "${path.substring(0, 48)}..." : path;
    }

    final payload = IncomingSharePayload(
      rawText: path,
      url: cleanUrl,
      filePath: (!isUrl && (isVideoFile || isImageFile)) ? path : null,
      title: finalTitle,
      thumbnail: finalThumbnail,
      durationMs: first.duration,
      mediaType: mediaType,
    );

    // Consume intent
    unawaited(ReceiveSharingIntent.instance.reset());

    if (_isMainLayoutMounted && _activeContext != null) {
      _presentShareSheet(_activeContext!, payload);
    } else {
      _pendingPayload = payload;
    }
  }

  void _presentShareSheet(BuildContext context, IncomingSharePayload payload) async {
    if (_isShowingSheet) return;
    _isShowingSheet = true;

    try {
      // If title is generic or thumbnail missing on a URL, try quick extraction in background
      IncomingSharePayload effectivePayload = payload;
      if (payload.isUrl && (payload.thumbnail == null || payload.title == "YouTube Video" || payload.title.contains('.'))) {
        try {
          final extractResult = await UrlExtractorService.extractMediaUrl(payload.url!)
              .timeout(const Duration(milliseconds: 1800));
          if (extractResult.title != null && extractResult.title!.isNotEmpty) {
            effectivePayload = IncomingSharePayload(
              rawText: payload.rawText,
              url: payload.url,
              filePath: payload.filePath,
              title: extractResult.title!,
              thumbnail: extractResult.thumbnailUrl ?? payload.thumbnail,
              durationMs: payload.durationMs,
              mediaType: payload.mediaType,
            );
          }
        } catch (_) {}
      }

      if (context.mounted) {
        await IncomingShareSheet.show(context, effectivePayload);
      }
    } finally {
      _isShowingSheet = false;
    }
  }

  static String? _extractUrl(String text) {
    final regExp = RegExp(r'(https?://[^\s]+)');
    final match = regExp.firstMatch(text);
    return match?.group(0);
  }

  static bool _hasExtension(String path, List<String> extensions) {
    final lower = path.toLowerCase();
    return extensions.any((ext) => lower.endsWith(ext));
  }

  static String? _extractYouTubeId(String url) {
    final regExp = RegExp(
      r'(?:youtu\.be\/|youtube\.com\/(?:embed\/|v\/|shorts\/|watch\?v=|watch\?.+&v=))([\w-]{11})',
      caseSensitive: false,
    );
    final match = regExp.firstMatch(url);
    return match?.group(1);
  }

  void dispose() {
    _intentMediaStreamSubscription?.cancel();
    _intentMediaStreamSubscription = null;
  }
}


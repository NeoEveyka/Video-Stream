import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' hide MessageType;
import 'package:video_player/video_player.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../services/youtube_downloader_service.dart';
import '../utils/constants.dart';
import '../models/user_model.dart';
import '../models/watch_party_room_model.dart';
import '../models/watch_party_message_model.dart';
import '../models/watch_party_participant_model.dart';
import '../services/url_extractor_service.dart';
import '../services/watch_party_service.dart';
import '../services/watch_party_sync_engine.dart';
import '../services/webrtc_call_service.dart';
import '../services/global_playback_manager.dart';

class WatchPartyProvider extends ChangeNotifier {
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (_disposed) return;
    final binding = WidgetsBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks ||
        (binding.buildOwner?.debugBuilding ?? false)) {
      binding.addPostFrameCallback((_) {
        if (!_disposed) {
          super.notifyListeners();
        }
      });
    } else {
      super.notifyListeners();
    }
  }

  void _safeNotifyListeners() {
    notifyListeners();
  }
  final WatchPartyService _partyService = WatchPartyService();
  final WatchPartySyncEngine _syncEngine = WatchPartySyncEngine();
  final WebRTCCallService callService = WebRTCCallService();

  WatchPartyRoomModel? _currentRoom;
  WatchPartyRoomModel? get currentRoom => _currentRoom;

  UserModel? _currentUser;
  UserModel? get currentUser => _currentUser;

  bool _isHost = false;
  bool get isHost => _isHost;

  /// Whether the current active user can control playback (Host OR delegated Controller)
  bool get canControlPlayback {
    if (_isHost) return true;
    if (_currentUser == null) return false;
    final myRecord = _participants.firstWhere(
      (p) => p.uid == _currentUser!.uid,
      orElse: () => WatchPartyParticipantModel(
        uid: '',
        displayName: '',
        joinedAt: DateTime.now(),
      ),
    );
    return myRecord.hasPlaybackControl;
  }

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String _syncStatusText = "Connecting...";
  String get syncStatusText => _syncStatusText;

  List<WatchPartyMessageModel> _messages = [];
  List<WatchPartyMessageModel> get messages => _messages;

  // Real-time group participants list
  List<WatchPartyParticipantModel> _participants = [];
  List<WatchPartyParticipantModel> get participants => _participants;

  int get totalParticipantsCount =>
      _participants.isNotEmpty ? _participants.length : (_currentRoom?.participantCount ?? 1);

  // Persistent Shared Video Players across all layouts (Portrait, Fullscreen, Mini PiP)
  VideoPlayerController? _videoController;
  VideoPlayerController? get videoController => _videoController;

  YoutubePlayerController? _ytController;
  YoutubePlayerController? get ytController => _ytController;

  bool _isVideoInitialized = false;
  bool get isVideoInitialized => _isVideoInitialized;

  bool _isVideoError = false;
  bool get isVideoError => _isVideoError;

  String _videoErrorMessage = '';
  String get videoErrorMessage => _videoErrorMessage;

  bool _isInitializingVideo = false;
  String? _loadedStreamUrl;
  String? get loadedStreamUrl => _loadedStreamUrl;

  // Floating reaction queue for visual burst animations
  final List<String> _floatingReactions = [];
  List<String> get floatingReactions => List.unmodifiable(_floatingReactions);

  // Real-time Action HUD Notifications
  String? _actionHudText;
  String? get actionHudText => _actionHudText;
  IconData _actionHudIcon = Icons.info_outline_rounded;
  IconData get actionHudIcon => _actionHudIcon;
  Timer? _actionHudTimer;

  void triggerActionHud(String text, IconData icon) {
    _actionHudTimer?.cancel();
    _actionHudText = text;
    _actionHudIcon = icon;
    _safeNotifyListeners();

    _actionHudTimer = Timer(const Duration(milliseconds: 2600), () {
      _actionHudText = null;
      _safeNotifyListeners();
    });
  }

  // Danmaku Floating Bullet Chat
  bool _isDanmakuEnabled = true;
  bool get isDanmakuEnabled => _isDanmakuEnabled;

  void toggleDanmaku() {
    _isDanmakuEnabled = !_isDanmakuEnabled;
    triggerActionHud(
      _isDanmakuEnabled ? "Danmaku Live Comments ON 💬" : "Danmaku Live Comments OFF",
      _isDanmakuEnabled ? Icons.chat_bubble_rounded : Icons.chat_bubble_outline_rounded,
    );
    _safeNotifyListeners();
  }

  // Active Speaker detection based on real voice audio levels
  String? get activeSpeakerName {
    if (!callService.isAudioMuted && (_isPushToTalkTalking || callService.isLocalSpeaking) && _currentUser != null) {
      return _currentUser!.displayName.isNotEmpty ? _currentUser!.displayName : 'You';
    }
    for (final p in _participants) {
      if (p.uid != _currentUser?.uid && (p.isSpeaking || callService.speakingPeerUids.contains(p.uid))) {
        return p.displayName;
      }
    }
    return null;
  }

  // Up Next Video Queue
  final List<Map<String, String>> _videoQueue = [];
  List<Map<String, String>> get videoQueue => List.unmodifiable(_videoQueue);

  void addToQueue(String url, String title) {
    if (url.isEmpty) return;
    _videoQueue.add({'url': url, 'title': title.isNotEmpty ? title : 'Video ${_videoQueue.length + 1}'});
    triggerActionHud("Added to Party Queue 📑", Icons.playlist_add_check_rounded);
    _safeNotifyListeners();
  }

  void removeFromQueue(int index) {
    if (index >= 0 && index < _videoQueue.length) {
      _videoQueue.removeAt(index);
      _safeNotifyListeners();
    }
  }

  void clearQueue() {
    _videoQueue.clear();
    _safeNotifyListeners();
  }

  Future<void> playNextInQueue() async {
    if (_videoQueue.isEmpty) return;
    final next = _videoQueue.removeAt(0);
    await changeVideo(next['url'] ?? '', customTitle: next['title'] ?? '');
    triggerActionHud("Playing from Queue 🎬", Icons.play_circle_filled_rounded);
  }

  StreamSubscription? _roomSubscription;
  StreamSubscription? _messageSubscription;
  StreamSubscription? _participantsSubscription;

  bool get isAudioMuted => callService.isAudioMuted;
  bool get isVideoOff => callService.isVideoOff;
  bool get isSpeakerOn => callService.isSpeakerOn;
  bool get isCallConnected => callService.isConnected;

  String? _joinErrorMessage;
  String? get joinErrorMessage => _joinErrorMessage;

  List<WatchPartyRoomModel> get publicParties => _partyService.publicParties;
  List<WatchPartyRoomModel> get recentParties => _partyService.recentParties;
  Stream<List<WatchPartyRoomModel>> get publicPartiesStream => _partyService.publicPartiesStream;
  Stream<List<WatchPartyRoomModel>> get recentPartiesStream => _partyService.recentPartiesStream;

  Future<void> refreshParties() async {
    await _partyService.refreshParties();
    notifyListeners();
  }

  Future<bool> createRoom({
    required UserModel hostUser,
    required String rawUrl,
    String? directPlayableUrl,
    String customTitle = '',
    double initialPositionSeconds = 0.0,
    bool initialIsPlaying = true,
    bool isPrivate = false,
    String password = '',
    int maxParticipants = 20,
    bool allowChat = true,
    bool allowReactions = true,
    bool onlyHostCanControl = false,
    String videoCategory = 'Movie',
    String videoThumbnail = '',
    String videoDuration = '',
    String videoDescription = '',
    String? customRoomCode,
  }) async {
    // 1. Completely wipe previous state to start 100% fresh
    await leaveRoom();

    _isLoading = true;
    _currentUser = hostUser;
    _isHost = true;
    notifyListeners();

    try {
      final room = await _partyService.createRoom(
        hostUser: hostUser,
        rawUrl: rawUrl,
        directPlayableUrl: directPlayableUrl,
        customTitle: customTitle,
        initialPositionSeconds: initialPositionSeconds,
        initialIsPlaying: initialIsPlaying,
        isPrivate: isPrivate,
        password: password,
        maxParticipants: maxParticipants,
        allowChat: allowChat,
        allowReactions: allowReactions,
        onlyHostCanControl: onlyHostCanControl,
        videoCategory: videoCategory,
        videoThumbnail: videoThumbnail,
        videoDuration: videoDuration,
        videoDescription: videoDescription,
        customRoomCode: customRoomCode,
      );
      _currentRoom = room;
      _listenToRoom(room.roomId);
      _listenToMessages(room.roomId);
      _listenToParticipants(room.roomId);

      // Initialize persistent video player
      initVideoPlayer();

      // Start WebRTC Call in non-blocking background (Push-To-Talk: Mic initially Muted, Camera OFF initially)
      callService.initRenderers().then((_) async {
        await callService.initMedia(video: false, audio: true);
        callService.setAudioMuted(true);
        if (_currentUser != null && _currentRoom != null) {
          await callService.syncParticipants(
            _participants,
            selfUid: _currentUser!.uid,
            roomId: _currentRoom!.roomId,
            onStateChanged: () => notifyListeners(),
          );
        }
      }).catchError((err) {
        debugPrint("WebRTC startAsHost background error: $err");
      });

      _syncStatusText = "Room Live • Share Code";
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint("Create room error: $e");
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Join an existing Watch Party Room by 6-digit PIN code (with optional Password)
  Future<bool> joinRoom({
    required UserModel guestUser,
    required String roomCode,
    String? providedPassword,
  }) async {
    // 1. Completely wipe previous state to start 100% fresh
    await leaveRoom();

    _isLoading = true;
    _joinErrorMessage = null;
    _currentUser = guestUser;
    _isHost = false;
    notifyListeners();

    try {
      final room = await _partyService.joinRoomByCode(
        roomCode: roomCode,
        guestUser: guestUser,
        providedPassword: providedPassword,
      );

      if (room == null) {
        _isLoading = false;
        _joinErrorMessage = "Party room not found or ended.";
        notifyListeners();
        return false;
      }

      _currentRoom = room;
      _listenToRoom(room.roomId);
      _listenToMessages(room.roomId);
      _listenToParticipants(room.roomId);

      // Initialize persistent video player
      initVideoPlayer();

      // Start WebRTC Call in non-blocking background (Push-To-Talk: Mic initially Muted, Camera OFF initially)
      callService.initRenderers().then((_) async {
        await callService.initMedia(video: false, audio: true);
        callService.setAudioMuted(true);
        if (_currentUser != null && _currentRoom != null) {
          await callService.syncParticipants(
            _participants,
            selfUid: _currentUser!.uid,
            roomId: _currentRoom!.roomId,
            onStateChanged: () => notifyListeners(),
          );
        }
      }).catchError((err) {
        debugPrint("WebRTC joinAsGuest background error: $err");
      });

      _syncStatusText = "Synced • Live";
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint("Join room error: $e");
      _isLoading = false;
      final errStr = e.toString();
      if (errStr.contains("PASSWORD_REQUIRED")) {
        _joinErrorMessage = "PASSWORD_REQUIRED";
      } else if (errStr.contains("INCORRECT_PASSWORD")) {
        _joinErrorMessage = "INCORRECT_PASSWORD";
      } else if (errStr.contains("ROOM_ENDED")) {
        _joinErrorMessage = "This party has already ended.";
      } else {
        _joinErrorMessage = "Failed to join party. Room may not exist or has ended.";
      }
      notifyListeners();
      return false;
    }
  }

  /// Initializes a controller without leaking an unhandled platform exception.
  ///
  /// When the timeout wins the race, the original `initialize()` future still
  /// completes later with a `PlatformException` ("Failed to open `<url>`") that has
  /// no listener, which surfaces as an unhandled VM exception. Attaching an error
  /// handler to the raw future keeps that late failure swallowed.
  Future<bool> _safeInitialize(VideoPlayerController controller, Duration timeout) async {
    final initFuture = controller.initialize();
    unawaited(initFuture.then<void>((_) {}, onError: (Object _) {}));
    try {
      await initFuture.timeout(timeout);
      return controller.value.isInitialized && !controller.value.hasError;
    } catch (_) {
      return false;
    }
  }

  VideoPlayerController _createVideoController(String url, {String? originalUrl, bool forceHls = false}) {
    final cleanUrl = UrlExtractorService.cleanUrl(url);
    final lowerUrl = cleanUrl.toLowerCase();
    final decodedLower = Uri.decodeFull(lowerUrl);
    final isMkv = lowerUrl.contains('.mkv') ||
        cleanUrl.contains('filename%3d%22') && lowerUrl.contains('.mkv') ||
        cleanUrl.contains('filename=') && lowerUrl.contains('.mkv');

    VideoFormat? formatHint;
    if (forceHls || lowerUrl.contains('.m3u8') || decodedLower.contains('.m3u8') || lowerUrl.contains('hls') || lowerUrl.contains('mpegurl')) {
      formatHint = VideoFormat.hls;
    } else if (isMkv) {
      formatHint = VideoFormat.other;
    }

    final origUrl = (originalUrl != null && originalUrl.isNotEmpty) ? originalUrl : (_currentRoom?.originalUrl ?? '');
    String referer = origUrl;
    String origin = '';
    try {
      final origUri = Uri.parse(origUrl);
      origin = '${origUri.scheme}://${origUri.host}';
      if (cleanUrl.contains('phncdn.com') || cleanUrl.contains('pornhub')) {
        referer = '$origin/';
      } else if (cleanUrl.contains('indiansexstories')) {
        referer = 'https://www.indiansexstories3.com/';
        origin = 'https://www.indiansexstories3.com';
      } else if (cleanUrl.contains('eporner') || cleanUrl.contains('gvideo')) {
        referer = 'https://www.eporner.com/';
        origin = 'https://www.eporner.com';
      } else if (cleanUrl.contains('acek-cdn.com') || cleanUrl.contains('hdstream')) {
        referer = origUrl.contains('/file/') ? origUrl.replaceAll('/file/', '/embed/') : '$origin/';
      } else if (cleanUrl.contains('hdm2') || cleanUrl.contains('hdmovie2')) {
        referer = 'https://hdm2.ink/';
      } else if (cleanUrl.contains('ok.ru') || cleanUrl.contains('okcdn.ru')) {
        referer = 'https://ok.ru/';
        origin = 'https://ok.ru';
      }
    } catch (_) {}

    final isCloudStorage = cleanUrl.contains('cloudflarestorage.com') ||
        cleanUrl.contains('amazonaws.com') ||
        cleanUrl.contains('storage.googleapis.com') ||
        cleanUrl.contains('hubdrive') ||
        cleanUrl.contains('hubcloud');

    final isProxiedWorker = cleanUrl.contains('workers.dev') || cleanUrl.contains('surify.online') || cleanUrl.contains('/proxy?url=');

    final Map<String, String> headers = {};
    if (isProxiedWorker) {
      headers['User-Agent'] =
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';
    } else {
      headers.addAll({
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
        'Accept': lowerUrl.contains('.mkv')
            ? 'video/x-matroska,video/webm,video/*;q=0.9,*/*;q=0.8'
            : 'video/mp4,video/*;q=0.9,*/*;q=0.8',
        'Accept-Encoding': 'identity',
        'Accept-Language': 'en-US,en;q=0.9',
        'Connection': 'keep-alive',
      });

      if (cleanUrl.contains('instagram.com') || cleanUrl.contains('cdninstagram.com')) {
        headers['Referer'] = 'https://www.instagram.com/';
        headers['Origin'] = 'https://www.instagram.com';
      } else if (!isCloudStorage) {
        headers['Cookie'] =
            'platform=pc; ageVerified=1; hasVisited=1; cookiesBannerSeen=1; accessAgeDisclaimerPH=1; RTA=1; age_verified=1; disclaimer=1; IS_MOBILE=0';
        if (referer.isNotEmpty) {
          headers['Referer'] = referer;
        }
        if (origin.isNotEmpty) {
          headers['Origin'] = origin;
        }
      }
    }

    if (_currentRoom != null && _currentRoom!.headers.isNotEmpty) {
      headers.addAll(_currentRoom!.headers);
    }

    final Map<String, String> finalHeaders = Map.from(headers);

    return VideoPlayerController.networkUrl(
      Uri.parse(cleanUrl),
      formatHint: formatHint,
      httpHeaders: finalHeaders.isNotEmpty ? finalHeaders : const {},
      videoPlayerOptions: VideoPlayerOptions(
        mixWithOthers: true, // Allow Watch Party WebRTC call & video audio to coexist
      ),
    );
  }

  /// Initialize persistent video controller once for the entire room lifecycle
  Future<void> initVideoPlayer({bool forceReload = false}) async {
    if (_currentRoom == null) return;
    // Prevent concurrent inits — even forceReload waits for any active init to finish
    if (_isInitializingVideo) return;

    final targetUrl = _currentRoom!.playableUrl.isNotEmpty ? _currentRoom!.playableUrl : _currentRoom!.originalUrl;

    if (!forceReload && _loadedStreamUrl == targetUrl && (_videoController != null || _ytController != null)) {
      return; // Already playing without interruption
    }
    // If same URL already loaded successfully and not forcing, skip
    if (forceReload && _loadedStreamUrl == targetUrl && _isVideoInitialized && !_isVideoError) {
      return;
    }

    _isInitializingVideo = true;
    _isVideoError = false;
    _isVideoInitialized = false;
    _videoErrorMessage = '';
    _syncStatusText = forceReload ? "Retrying stream..." : "Connecting stream...";
    _disposeVideoControllers();
    _safeNotifyListeners();

    try {
      _loadedStreamUrl = targetUrl;

      if (targetUrl.isEmpty) {
        if (!_isHost) {
          _syncStatusText = "Waiting for room stream...";
          _isVideoError = false;
          _isVideoInitialized = false;
          _safeNotifyListeners();
          return;
        } else {
          _isVideoError = true;
          _videoErrorMessage = "No stream found. Tap below to retry.";
          _safeNotifyListeners();
          return;
        }
      }

      final lower = targetUrl.toLowerCase();
      final isYouTube = _currentRoom!.videoType == 'youtube' || lower.contains('youtube.com') || lower.contains('youtu.be');
      final isDesktop = !kIsWeb && Platform.isWindows;
      final directTimeout = isDesktop ? const Duration(seconds: 18) : const Duration(seconds: 10);

      if (isYouTube && !isDesktop) {
        final videoId = YoutubePlayer.convertUrlToId(targetUrl) ?? targetUrl;
        _ytController = YoutubePlayerController(
          initialVideoId: videoId,
          flags: YoutubePlayerFlags(
            autoPlay: _currentRoom!.isPlaying,
            startAt: _syncEngine.calculateExpectedPosition(_currentRoom!).toInt(),
            mute: false,
            enableCaption: false,
          ),
        );
        _isVideoInitialized = true;
        _isVideoError = false;
        _safeNotifyListeners();
      } else {
        bool initialized = false;
        String currentStreamUrl = targetUrl;
        if (_currentRoom != null &&
            UrlExtractorService.isPimpbunnyUrl(_currentRoom!.originalUrl) &&
            !currentStreamUrl.contains('/api/pb-stream')) {
          currentStreamUrl = BackendExtractorService.buildPimpBunnyRelayUrl(_currentRoom!.originalUrl);
        }
        if (isYouTube && isDesktop) {
          final directStream = await YoutubeDownloaderService.getDirectPlayableStream(targetUrl);
          if (directStream != null && directStream.isNotEmpty) {
            currentStreamUrl = directStream;
          }
        }

        // 0. If URL is a webpage (not a direct media stream), extract FIRST instead of waiting 22s for 2 timeouts
        bool didPreExtract = false;
        final bool looksDirect = lower.contains('.mp4') ||
            lower.contains('.m3u8') ||
            lower.contains('.mkv') ||
            lower.contains('.webm') ||
            lower.contains('/stream/') ||
            lower.contains('/proxy') ||
            lower.contains('workers.dev') ||
            lower.contains('surify.online') ||
            lower.contains('/api/pb-stream');

        if (!looksDirect && _currentRoom != null && _currentRoom!.originalUrl.isNotEmpty) {
          try {
            final orig = _currentRoom!.originalUrl;
            final extraction = await UrlExtractorService.extractMediaUrl(orig).timeout(const Duration(seconds: 12));
            if (extraction.success && extraction.hasDirectStream && extraction.extractedMp4Url != null) {
              final freshStream = extraction.extractedMp4Url!;
              currentStreamUrl = freshStream;
              _loadedStreamUrl = freshStream;
              didPreExtract = true;
              if (_isHost && _currentRoom != null) {
                final vType = (freshStream.toLowerCase().contains('.m3u8') || freshStream.toLowerCase().contains('hls')) ? 'hls' : 'mp4';
                _partyService.updatePlayableUrl(
                  roomId: _currentRoom!.roomId,
                  playableUrl: freshStream,
                  videoType: vType,
                );
              }
            }
          } catch (e) {
            debugPrint("Pre-extraction note: $e");
          }
        }

        // 1. Direct Play with generous timeout for Windows WMF / network buffer probing
        try {
          _videoController = _createVideoController(currentStreamUrl, originalUrl: _currentRoom!.originalUrl);
          initialized = await _safeInitialize(_videoController!, directTimeout);
        } catch (e) {
          debugPrint("Direct stream init error: $e");
        }

        // 2. Forced HLS with timeout
        if (!initialized) {
          try {
            _videoController?.dispose();
            _videoController = null;
            _videoController = _createVideoController(currentStreamUrl, originalUrl: _currentRoom!.originalUrl, forceHls: true);
            initialized = await _safeInitialize(_videoController!, const Duration(seconds: 12));
          } catch (e) {
            debugPrint("HLS fallback init error: $e");
          }
        }

        // 3. Fallback to fresh extractor with original URL (if not already pre-extracted)
        if (!initialized && !didPreExtract && _currentRoom != null && _currentRoom!.originalUrl.isNotEmpty) {
          try {
            final orig = _currentRoom!.originalUrl;
            final extraction = await UrlExtractorService.extractMediaUrl(orig).timeout(const Duration(seconds: 10));
            if (extraction.success && extraction.hasDirectStream && extraction.extractedMp4Url != null) {
              final freshStream = extraction.extractedMp4Url!;
              currentStreamUrl = freshStream;
              _loadedStreamUrl = freshStream;
              _videoController?.dispose();
              _videoController = null;
              _videoController = _createVideoController(freshStream, originalUrl: orig);
              initialized = await _safeInitialize(_videoController!, directTimeout);
              if (initialized) {
                if (_isHost && _currentRoom != null) {
                  final vType = (freshStream.toLowerCase().contains('.m3u8') || freshStream.toLowerCase().contains('hls')) ? 'hls' : 'mp4';
                  _partyService.updatePlayableUrl(
                    roomId: _currentRoom!.roomId,
                    playableUrl: freshStream,
                    videoType: vType,
                  );
                }
              }
            }
          } catch (e) {
            debugPrint("Fresh extractor fallback error: $e");
          }
        }

        // 4. Cloudflare Worker Stream Proxy Fallback (with encoded Referer header)
        //    Skipped for PimpBunny: its CDN answers Cloudflare egress with 403.
        if (!initialized &&
            currentStreamUrl.isNotEmpty &&
            _currentRoom != null &&
            !currentStreamUrl.contains('pimpbunny')) {
          try {
            final String? ref = _currentRoom?.originalUrl.startsWith('http') == true ? _currentRoom!.originalUrl : null;
            final cfProxyUrl = ref != null && ref.isNotEmpty
                ? '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(currentStreamUrl)}&referer=${Uri.encodeComponent(ref)}'
                : '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(currentStreamUrl)}';
            _videoController?.dispose();
            _videoController = null;
            _videoController = _createVideoController(cfProxyUrl, originalUrl: _currentRoom?.originalUrl ?? '');
            initialized = await _safeInitialize(_videoController!, directTimeout);
          } catch (e) {
            debugPrint("Cloudflare proxy fallback error: $e");
          }
        }

        // 5. Go Server Streaming Proxy Fallback (with Referer header)
        if (!initialized &&
            currentStreamUrl.isNotEmpty &&
            _currentRoom != null &&
            !currentStreamUrl.contains('pimpbunny')) {
          try {
            final String? ref = _currentRoom?.originalUrl.startsWith('http') == true ? _currentRoom!.originalUrl : null;
            final goProxyUrl = BackendExtractorService.getProxiedStreamUrl(currentStreamUrl, referer: ref);
            _videoController?.dispose();
            _videoController = null;
            _videoController = _createVideoController(goProxyUrl, originalUrl: _currentRoom?.originalUrl ?? '');
            initialized = await _safeInitialize(_videoController!, const Duration(seconds: 12));
          } catch (e) {
            debugPrint("Go server streaming proxy fallback error: $e");
          }
        }

        // 6. PimpBunny same-host relay fallback. The CDN only honours a token
        //    minted by the IP that fetched the page, so the Go server has to
        //    extract AND stream the bytes.
        if (!initialized &&
            _currentRoom != null &&
            UrlExtractorService.isPimpbunnyUrl(_currentRoom!.originalUrl)) {
          try {
            final relayRes = await BackendExtractorService.extractPimpBunnyRelay(
              _currentRoom!.originalUrl,
            ).timeout(const Duration(seconds: 18));
            final relayUrl = relayRes.relayUrl;
            if (relayRes.success && relayUrl != null && relayUrl.isNotEmpty) {
              currentStreamUrl = relayUrl;
              _loadedStreamUrl = relayUrl;
              _videoController?.dispose();
              _videoController = null;
              _videoController = _createVideoController(relayUrl, originalUrl: _currentRoom!.originalUrl);
              initialized = await _safeInitialize(_videoController!, const Duration(seconds: 22));
              if (initialized && _isHost && _currentRoom != null) {
                _partyService.updatePlayableUrl(
                  roomId: _currentRoom!.roomId,
                  playableUrl: relayUrl,
                  videoType: 'mp4',
                );
              }
            }
          } catch (e) {
            debugPrint("PimpBunny relay fallback error: $e");
          }
        }

        if (_currentRoom == null) return;
        final activeRoom = _currentRoom!;

        if (initialized && _videoController != null) {
          _isVideoInitialized = true;
          _isVideoError = false;
          _safeNotifyListeners();

          final expectedSec = _syncEngine.calculateExpectedPosition(activeRoom);
          if (expectedSec > 1.0) {
            // Only seek if meaningfully ahead — avoid unnecessary seek at position ~0
            await _videoController!.seekTo(Duration(milliseconds: (expectedSec * 1000).toInt()));
          }
          if (activeRoom.isPlaying) {
            GlobalPlaybackManager.instance.requestPlaybackAuthority(
              sessionId: 'watch_party_${activeRoom.roomId}',
              onStopRequested: () {
                try {
                  _videoController?.pause();
                  _ytController?.pause();
                  _safeNotifyListeners();
                } catch (_) {}
              },
            );
            await _videoController!.play();
          }

          // Start sync heartbeat AFTER initial seek/play so it doesn't race initialization
          _syncEngine.markLocalAction();
          _syncEngine.startHeartbeat(
            getController: () => _videoController!,
            getRoom: () => _currentRoom ?? activeRoom,
            isHost: () => _isHost,
            onSyncLog: (status) {
              if (_syncStatusText != status) {
                _syncStatusText = status;
                _safeNotifyListeners();
              }
            },
          );
        } else {
          _isVideoError = true;
          _videoErrorMessage = "Could not load video stream. Tap below to retry.";
          notifyListeners();
        }
      }
    } finally {
      _isInitializingVideo = false;
    }
  }

  void _disposeVideoControllers() {
    if (_currentRoom != null) {
      GlobalPlaybackManager.instance.releasePlaybackAuthority('watch_party_${_currentRoom!.roomId}');
    }
    try {
      _videoController?.pause();
      _videoController?.dispose();
    } catch (_) {}
    _videoController = null;
    try {
      _ytController?.pause();
      _ytController?.dispose();
    } catch (_) {}
    _ytController = null;
    _isVideoInitialized = false;
    _isVideoError = false;
  }

  /// Listen to live room updates & playback states
  void _listenToRoom(String roomId) {
    _roomSubscription?.cancel();
    _roomSubscription = _partyService.streamRoom(roomId).listen((updatedRoom) {
      if (updatedRoom == null) return;
      final oldRoom = _currentRoom;
      final oldPlayable = oldRoom?.playableUrl;
      _currentRoom = updatedRoom;

      // Trigger Action HUD for other users' actions
      if (oldRoom != null && updatedRoom.lastUpdatedBy.isNotEmpty && updatedRoom.lastUpdatedBy != _currentUser?.uid) {
        final senderRecord = _participants.firstWhere(
          (p) => p.uid == updatedRoom.lastUpdatedBy,
          orElse: () => WatchPartyParticipantModel(
            uid: '',
            displayName: updatedRoom.lastUpdatedBy == updatedRoom.hostId ? 'Host' : 'Controller',
            joinedAt: DateTime.now(),
          ),
        );
        final senderLabel = senderRecord.isHost ? "👑 Host" : senderRecord.displayName;

        if (updatedRoom.isPlaying != oldRoom.isPlaying) {
          triggerActionHud(
            updatedRoom.isPlaying ? "$senderLabel resumed stream" : "$senderLabel paused stream",
            updatedRoom.isPlaying ? Icons.play_arrow_rounded : Icons.pause_rounded,
          );
        } else if ((updatedRoom.currentPositionSeconds - oldRoom.currentPositionSeconds).abs() > 3.0) {
          final minutes = (updatedRoom.currentPositionSeconds / 60).floor().toString().padLeft(2, '0');
          final seconds = (updatedRoom.currentPositionSeconds % 60).floor().toString().padLeft(2, '0');
          triggerActionHud(
            "$senderLabel jumped to $minutes:$seconds",
            Icons.fast_forward_rounded,
          );
        }
      }

      // 1. If stream URL changed or newly arrived, reload player
      // Guard: Don't trigger if already initializing OR if URL is same as what we're currently loading
      final urlActuallyChanged = updatedRoom.playableUrl.isNotEmpty &&
          updatedRoom.playableUrl != oldPlayable &&
          updatedRoom.playableUrl != _loadedStreamUrl;
      final needsFirstLoad = !_isVideoInitialized && !_isInitializingVideo &&
          updatedRoom.playableUrl.isNotEmpty;

      if ((urlActuallyChanged || needsFirstLoad) && !_isInitializingVideo) {
        initVideoPlayer(forceReload: urlActuallyChanged);
        notifyListeners();
        return;
      }

      // 2. Immediate Event-Driven Sync for VideoPlayerController (ExoPlayer/HLS/MP4)
      if (_videoController != null && _videoController!.value.isInitialized) {
        _syncEngine.checkAndCorrectDrift(
          controller: _videoController!,
          room: updatedRoom,
          isHost: _isHost,
          onSyncLog: (status) {
            _syncStatusText = status;
          },
        );
      }

      // 3. Immediate Event-Driven Sync for YoutubePlayerController
      if (_ytController != null) {
        final expectedSec = _syncEngine.calculateExpectedPosition(updatedRoom);
        final currentSec = _ytController!.value.position.inSeconds.toDouble();
        final drift = (currentSec - expectedSec).abs();

        if (updatedRoom.isPlaying && !_ytController!.value.isPlaying) {
          _ytController!.play();
        } else if (!updatedRoom.isPlaying && _ytController!.value.isPlaying) {
          _ytController!.pause();
        }

        if (drift > 1.0) {
          _ytController!.seekTo(Duration(seconds: expectedSec.toInt()));
        }
      }

      notifyListeners();
    });
  }

  bool _wasKicked = false;
  bool get wasKicked => _wasKicked;

  /// Listen to live participants stream
  void _listenToParticipants(String roomId) {
    _participantsSubscription?.cancel();
    _participantsSubscription = _partyService.streamParticipants(roomId).listen((updatedList) {
      _participants = updatedList;

      // Synchronize WebRTC mesh peer connections for all room participants
      if (_currentUser != null && _currentRoom != null) {
        callService.syncParticipants(
          updatedList,
          selfUid: _currentUser!.uid,
          roomId: _currentRoom!.roomId,
          onStateChanged: () {
            notifyListeners();
          },
        );
      }

      // Check if non-host current user was removed or muted by host
      if (!_isHost && _currentUser != null && updatedList.isNotEmpty) {
        final myRecord = updatedList.firstWhere(
          (p) => p.uid == _currentUser!.uid,
          orElse: () => WatchPartyParticipantModel(
            uid: '',
            displayName: '',
            joinedAt: DateTime.now(),
          ),
        );

        if (myRecord.uid.isEmpty) {
          // Current user was kicked/removed from room
          _wasKicked = true;
          notifyListeners();
          return;
        }

        // Host Muted Mic enforcement (only if user is not actively holding PTT)
        if (!_isPushToTalkTalking && myRecord.isMuted && !callService.isAudioMuted) {
          callService.setAudioMuted(true);
        }

        // Host Muted Camera enforcement
        if (myRecord.isVideoOff && !callService.isVideoOff) {
          callService.toggleCamera();
        }
      }

      notifyListeners();
    });
  }

  /// Host Action: Kick / Remove member from party
  Future<void> hostKickMember(String participantId, String participantName) async {
    if (!_isHost || _currentRoom == null || _currentUser == null) return;
    _participants.removeWhere((p) => p.uid == participantId);
    notifyListeners();
    await _partyService.hostKickParticipant(
      roomId: _currentRoom!.roomId,
      participantId: participantId,
      participantName: participantName,
      hostUser: _currentUser!,
    );
    triggerActionHud("Removed $participantName", Icons.person_remove_rounded);
  }

  /// Host Action: Grant or Revoke playback control permission (Play/Pause, Seek, Skip, Change Video) to a participant
  Future<void> hostToggleMemberControl(String participantId, bool canControl) async {
    if (!_isHost || _currentRoom == null || _currentUser == null) return;
    await _partyService.hostToggleMemberControl(
      roomId: _currentRoom!.roomId,
      targetUserId: participantId,
      canControl: canControl,
      hostUser: _currentUser!,
    );

    _participants = _participants.map((p) {
      if (p.uid == participantId) {
        return p.copyWith(canControl: canControl);
      }
      return p;
    }).toList();
    notifyListeners();
  }

  /// Host Action: Mute / Unmute member mic
  Future<void> hostMuteMemberMic(String participantId, bool isMuted) async {
    if (!_isHost || _currentRoom == null) return;
    await _partyService.hostMuteParticipantMic(
      roomId: _currentRoom!.roomId,
      participantId: participantId,
      isMuted: isMuted,
    );
  }

  /// Host Action: Turn Off / On member camera
  Future<void> hostMuteMemberCamera(String participantId, bool isVideoOff) async {
    if (!_isHost || _currentRoom == null) return;
    await _partyService.hostMuteParticipantCamera(
      roomId: _currentRoom!.roomId,
      participantId: participantId,
      isVideoOff: isVideoOff,
    );
  }

  /// Host Action: Mute All Members
  Future<void> hostMuteAll({bool muteMic = true, bool muteVideo = false}) async {
    if (!_isHost || _currentRoom == null || _currentUser == null) return;
    await _partyService.hostMuteAllParticipants(
      roomId: _currentRoom!.roomId,
      hostId: _currentUser!.uid,
      muteMic: muteMic,
      muteVideo: muteVideo,
    );
  }

  /// Listen to live chat messages and reaction bursts
  void _listenToMessages(String roomId) {
    _messageSubscription?.cancel();
    _messageSubscription = _partyService.streamMessages(roomId).listen((newMessages) {
      if (newMessages.isNotEmpty && _messages.isNotEmpty) {
        final existingIds = _messages.map((m) => m.id).toSet();
        final newItems = newMessages.where((m) => !existingIds.contains(m.id)).toList();
        for (var m in newItems) {
          if (m.type == MessageType.reaction && m.senderId != _currentUser?.uid) {
            triggerReactionBurst(m.text);
          }
        }
      }
      _messages = newMessages;
      notifyListeners();
    });
  }

  /// Send Play / Pause action to Firestore (Event-Driven)
  Future<void> togglePlayPause(VideoPlayerController controller) async {
    if (_currentRoom == null || _currentUser == null) return;
    if (!canControlPlayback) return;

    final bool newPlayState = !controller.value.isPlaying;
    final double currentSec = controller.value.position.inMilliseconds / 1000.0;

    _syncEngine.markLocalAction();
    _currentRoom = _currentRoom!.copyWith(
      isPlaying: newPlayState,
      currentPositionSeconds: currentSec,
      lastActionTimestamp: DateTime.now().millisecondsSinceEpoch,
      lastUpdatedBy: _currentUser!.uid,
    );

    if (newPlayState) {
      controller.play();
    } else {
      controller.pause();
    }
    notifyListeners();

    await _partyService.updatePlaybackState(
      roomId: _currentRoom!.roomId,
      isPlaying: newPlayState,
      positionSeconds: currentSec,
      userId: _currentUser!.uid,
    );
  }

  /// Send Seek action to Firestore (Event-Driven)
  Future<void> seekTo(Duration target, VideoPlayerController controller) async {
    if (_currentRoom == null || _currentUser == null) return;
    if (!canControlPlayback) return;

    final double targetSec = target.inMilliseconds / 1000.0;
    _syncEngine.markLocalAction();
    _currentRoom = _currentRoom!.copyWith(
      isPlaying: controller.value.isPlaying,
      currentPositionSeconds: targetSec,
      lastActionTimestamp: DateTime.now().millisecondsSinceEpoch,
      lastUpdatedBy: _currentUser!.uid,
    );

    await controller.seekTo(target);
    notifyListeners();

    await _partyService.updatePlaybackState(
      roomId: _currentRoom!.roomId,
      isPlaying: controller.value.isPlaying,
      positionSeconds: targetSec,
      userId: _currentUser!.uid,
    );
  }

  /// Send Skip forward/backward (+10s, -10s, +30s, -30s) action to Firestore (Event-Driven)
  Future<void> skipSeconds(int seconds, {VideoPlayerController? controller}) async {
    if (_currentRoom == null || _currentUser == null) return;
    if (!canControlPlayback) return;

    final c = controller ?? _videoController;
    if (c != null && c.value.isInitialized) {
      final currentMs = c.value.position.inMilliseconds;
      final maxMs = c.value.duration.inMilliseconds;
      final targetMs = (currentMs + (seconds * 1000)).clamp(0, maxMs > 0 ? maxMs : 86400000);
      final target = Duration(milliseconds: targetMs);
      await seekTo(target, c);
      triggerActionHud(
        seconds > 0 ? "Skipped +${seconds}s ⏩" : "Replayed ${seconds.abs()}s ⏪",
        seconds > 0 ? Icons.fast_forward_rounded : Icons.fast_rewind_rounded,
      );
    } else if (_ytController != null) {
      final currentSec = _ytController!.value.position.inSeconds;
      final targetSec = (currentSec + seconds).clamp(0, 86400);
      _ytController!.seekTo(Duration(seconds: targetSec));
      await _partyService.updatePlaybackState(
        roomId: _currentRoom!.roomId,
        isPlaying: _ytController!.value.isPlaying,
        positionSeconds: targetSec.toDouble(),
        userId: _currentUser!.uid,
      );
      triggerActionHud(
        seconds > 0 ? "Skipped +${seconds}s ⏩" : "Replayed ${seconds.abs()}s ⏪",
        seconds > 0 ? Icons.fast_forward_rounded : Icons.fast_rewind_rounded,
      );
    }
  }

  /// Change video stream in the room
  Future<void> changeVideo(String rawUrl, {String customTitle = ''}) async {
    if (_currentRoom == null || _currentUser == null) return;
    if (!canControlPlayback) return;

    _isLoading = true;
    notifyListeners();

    await _partyService.changeVideo(
      roomId: _currentRoom!.roomId,
      rawUrl: rawUrl,
      userId: _currentUser!.uid,
      customTitle: customTitle,
    );
    _isLoading = false;
    notifyListeners();
  }

  /// Send In-Room Text Chat Message
  Future<void> sendChatMessage(String text) async {
    if (_currentRoom == null || _currentUser == null || text.trim().isEmpty) return;

    await _partyService.sendMessage(
      roomId: _currentRoom!.roomId,
      sender: _currentUser!,
      text: text.trim(),
      type: MessageType.chat,
    );
  }

  /// Send Instant Emoji Reaction
  Future<void> sendEmojiReaction(String emoji) async {
    if (_currentRoom == null || _currentUser == null) return;

    triggerReactionBurst(emoji);

    await _partyService.sendMessage(
      roomId: _currentRoom!.roomId,
      sender: _currentUser!,
      text: emoji,
      type: MessageType.reaction,
    );
  }

  /// Visual reaction bubble burst animation trigger
  void triggerReactionBurst(String emoji) {
    _floatingReactions.add(emoji);
    notifyListeners();

    Future.delayed(const Duration(milliseconds: 2500), () {
      _floatingReactions.remove(emoji);
      notifyListeners();
    });
  }

  bool _isPushToTalkTalking = false;
  bool get isPushToTalkTalking => _isPushToTalkTalking;
  Timer? _pttFirestoreDebounce;

  /// Walkie-Talkie Push-To-Talk: Hold to Speak (Zero impact on video playback)
  void setPushToTalkActive(bool isTalking) {
    if (_isPushToTalkTalking == isTalking) return;
    _isPushToTalkTalking = isTalking;

    // 1. Instant local hardware audio toggle (0ms latency, zero video interruption)
    callService.setAudioMuted(!isTalking);

    // 2. Debounced Firestore participant status update to prevent unnecessary network overhead
    _pttFirestoreDebounce?.cancel();
    _pttFirestoreDebounce = Timer(const Duration(milliseconds: 150), () {
      if (_currentRoom != null && _currentUser != null) {
        _partyService.updateParticipantState(
          _currentRoom!.roomId,
          _currentUser!.uid,
          isMuted: !_isPushToTalkTalking,
        );
      }
    });

    notifyListeners();
  }

  /// Call controls
  void toggleMute() {
    callService.toggleMute();
    final isMuted = callService.isAudioMuted;
    _isPushToTalkTalking = !isMuted;
    triggerActionHud(
      isMuted ? "Microphone OFF 🔇" : "Microphone ON 🎙️",
      isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
    );
    if (_currentRoom != null && _currentUser != null) {
      _partyService.updateParticipantState(
        _currentRoom!.roomId,
        _currentUser!.uid,
        isMuted: isMuted,
      );
    }
    notifyListeners();
  }

  Future<void> toggleCamera() async {
    await callService.toggleCamera();
    if (_currentRoom != null && _currentUser != null) {
      _partyService.updateParticipantState(
        _currentRoom!.roomId,
        _currentUser!.uid,
        isVideoOff: callService.isVideoOff,
      );
    }
    notifyListeners();
  }

  Future<void> switchCamera() async {
    try {
      await callService.switchCamera();
    } catch (e) {
      debugPrint("Provider switchCamera error: $e");
    }
    notifyListeners();
  }

  void toggleSpeaker() {
    callService.toggleSpeaker();
    notifyListeners();
  }

  String? get selectedAudioInputId => callService.selectedAudioInputId;
  String? get selectedAudioOutputId => callService.selectedAudioOutputId;

  Future<List<MediaDeviceInfo>> getAudioInputs() => callService.getAudioInputs();
  Future<List<MediaDeviceInfo>> getAudioOutputs() => callService.getAudioOutputs();

  Future<void> selectAudioInput(String deviceId) async {
    await callService.selectAudioInput(deviceId);
    notifyListeners();
  }

  Future<void> selectAudioOutput(String deviceId) async {
    await callService.selectAudioOutput(deviceId);
    notifyListeners();
  }

  /// Completely wipe and clean up all room state
  Future<void> leaveRoom() async {
    _syncEngine.stopHeartbeat();
    _roomSubscription?.cancel();
    _messageSubscription?.cancel();
    _participantsSubscription?.cancel();
    _roomSubscription = null;
    _messageSubscription = null;
    _participantsSubscription = null;

    _disposeVideoControllers();

    if (_currentRoom != null && _currentUser != null) {
      try {
        await _partyService.leaveOrEndRoom(
          roomId: _currentRoom!.roomId,
          userId: _currentUser!.uid,
          isHost: _isHost,
        );
      } catch (e) {
        debugPrint("leaveOrEndRoom error: $e");
      }
    }

    try {
      await callService.dispose();
    } catch (e) {
      debugPrint("callService dispose error: $e");
    }

    _pttFirestoreDebounce?.cancel();
    _currentRoom = null;
    _participants.clear();
    _messages.clear();
    _floatingReactions.clear();
    _wasKicked = false;
    _isPushToTalkTalking = false;
    _isLoading = false;
    _syncStatusText = "";
    _loadedStreamUrl = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    leaveRoom();
    super.dispose();
  }
}

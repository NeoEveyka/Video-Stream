import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:chewie/chewie.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../models/link_model.dart';
import '../services/app_media_kit_video_player.dart';
import '../services/global_playback_manager.dart';
import '../services/media_notification_service.dart';
import '../services/playback_settings_service.dart';
import '../views/player/video_player_screen.dart';

import 'package:flutter/scheduler.dart';

class InAppMiniPlayerProvider extends ChangeNotifier {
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

  bool _isVisible = false;
  LinkModel? _currentLink;
  List<LinkModel> _playlist = [];
  int _playlistIndex = 0;
  bool _isTempPlayback = false;

  VideoPlayerController? _videoPlayerController;
  ChewieController? _chewieController;
  YoutubePlayerController? _youtubeController;
  bool _isYouTube = false;
  bool _isExtractingInBackground = false;

  bool get isVisible => _isVisible;
  LinkModel? get currentLink => _currentLink;
  List<LinkModel> get playlist => _playlist;
  int get playlistIndex => _playlistIndex;
  bool get isTempPlayback => _isTempPlayback;

  VideoPlayerController? get videoPlayerController => _videoPlayerController;
  ChewieController? get chewieController => _chewieController;
  YoutubePlayerController? get youtubeController => _youtubeController;
  bool get isYouTube => _isYouTube;
  bool get isExtractingInBackground => _isExtractingInBackground;

  bool get isPlaying {
    if (_isYouTube) {
      return _youtubeController?.value.isPlaying ?? false;
    }
    return _videoPlayerController?.value.isPlaying ?? false;
  }

  bool get isBuffering {
    if (_isYouTube) {
      return _youtubeController?.value.playerState == PlayerState.buffering;
    }
    return _videoPlayerController?.value.isBuffering ?? false;
  }

  Duration get position {
    if (_isYouTube) {
      return _youtubeController?.value.position ?? Duration.zero;
    }
    if (_videoPlayerController == null) return Duration.zero;
    final livePos = AppMediaKitVideoPlayer.getLivePosition(_videoPlayerController!);
    return (livePos != null && livePos > Duration.zero)
        ? livePos
        : _videoPlayerController!.value.position;
  }

  Duration get duration {
    if (_isYouTube) {
      return _youtubeController?.metadata.duration ?? Duration.zero;
    }
    return _videoPlayerController?.value.duration ?? Duration.zero;
  }

  double get progress {
    final durMs = duration.inMilliseconds;
    if (durMs <= 0) return 0.0;
    return (position.inMilliseconds / durMs).clamp(0.0, 1.0);
  }

  void seekRelative(Duration delta) {
    if (_isYouTube && _youtubeController != null) {
      final dur = _youtubeController!.metadata.duration;
      var target = _youtubeController!.value.position + delta;
      if (target < Duration.zero) target = Duration.zero;
      if (dur > Duration.zero && target > dur) target = dur;
      _youtubeController!.seekTo(target);
      notifyListeners();
      return;
    }
    final controller = _videoPlayerController;
    if (controller == null || !controller.value.isInitialized) return;
    final dur = controller.value.duration;
    var target = position + delta;
    if (target < Duration.zero) target = Duration.zero;
    if (dur > Duration.zero && target >= dur) {
      target = dur > const Duration(seconds: 1)
          ? dur - const Duration(milliseconds: 300)
          : dur;
    }
    try {
      controller.value = controller.value.copyWith(position: target);
    } catch (_) {}
    AppMediaKitVideoPlayer.seek(controller, target);
    notifyListeners();
  }

  void setExtractingInBackground(bool value) {
    _isExtractingInBackground = value;
    notifyListeners();
  }

  void activateMiniPlayer({
    required LinkModel? link,
    List<LinkModel>? playlist,
    int playlistIndex = 0,
    bool isTempPlayback = false,
    VideoPlayerController? videoPlayerController,
    ChewieController? chewieController,
    YoutubePlayerController? youtubeController,
    bool isYouTube = false,
  }) {
    if (link == null) return;

    _removeListeners();

    _currentLink = link;
    _playlist = playlist ?? [];
    _playlistIndex = playlistIndex;
    _isTempPlayback = isTempPlayback;
    _videoPlayerController = videoPlayerController;
    _chewieController = chewieController;
    _youtubeController = youtubeController;
    _isYouTube = isYouTube;
    _isVisible = true;

    _attachListeners();
    _requestMiniPlayerAuthority();
    notifyListeners();
  }

  void _requestMiniPlayerAuthority() {
    if (_currentLink == null) return;
    GlobalPlaybackManager.instance.requestPlaybackAuthority(
      sessionId: 'mini_player_${_currentLink!.id}',
      onStopRequested: () {
        try {
          _videoPlayerController?.pause();
          _chewieController?.pause();
          _youtubeController?.pause();
          notifyListeners();
        } catch (_) {}
      },
    );
  }

  void dismissMiniPlayer() {
    _removeListeners();

    try {
      _videoPlayerController?.pause();
      _chewieController?.pause();
      _youtubeController?.pause();
    } catch (_) {}
    try {
      _chewieController?.dispose();
    } catch (_) {}
    try {
      _videoPlayerController?.dispose();
    } catch (_) {}
    try {
      _youtubeController?.dispose();
    } catch (_) {}

    if (_currentLink != null) {
      GlobalPlaybackManager.instance.releasePlaybackAuthority('mini_player_${_currentLink!.id}');
    }

    _chewieController = null;
    _videoPlayerController = null;
    _youtubeController = null;
    _currentLink = null;
    _playlist = [];
    _playlistIndex = 0;
    _isVisible = false;
    _isExtractingInBackground = false;
    MediaNotificationService.dismissMediaNotification();

    notifyListeners();
  }

  void togglePlayPause() {
    if (_isYouTube) {
      if (_youtubeController != null) {
        if (_youtubeController!.value.isPlaying) {
          _youtubeController!.pause();
        } else {
          _requestMiniPlayerAuthority();
          _youtubeController!.play();
        }
      }
    } else {
      if (_videoPlayerController != null) {
        if (_videoPlayerController!.value.isPlaying) {
          _videoPlayerController!.pause();
        } else {
          _requestMiniPlayerAuthority();
          _videoPlayerController!.play();
        }
      }
    }
    notifyListeners();
  }

  void forcePauseIfInvisible() {
    if (!_isVisible) {
      try {
        _videoPlayerController?.pause();
      } catch (_) {}
      try {
        _youtubeController?.pause();
      } catch (_) {}
      notifyListeners();
    }
  }

  void _showMiniPlayerBackgroundNotification() {
    if (!_isVisible || _currentLink == null) return;
    final pos = _isYouTube
        ? (_youtubeController?.value.position ?? Duration.zero)
        : (_videoPlayerController?.value.position ?? Duration.zero);
    final dur = _isYouTube
        ? (_youtubeController?.metadata.duration ?? Duration.zero)
        : (_videoPlayerController?.value.duration ?? Duration.zero);
    final link = _currentLink!;
    final subtitleText = link.userName.trim().isNotEmpty
        ? link.userName.trim()
        : (link.category.isNotEmpty && link.category != 'Other'
            ? link.category
            : (isPlaying ? "Playing in background" : "Paused"));

    MediaNotificationService.showMediaNotification(
      title: link.cleanTitle.isNotEmpty ? link.cleanTitle : "CNEVOZ Player",
      subtitle: subtitleText,
      isPlaying: isPlaying,
      thumbnailUrl: link.thumbnailUrl,
      position: pos,
      duration: dur,
      onRewind10: () {
        seekRelative(const Duration(seconds: -10));
        Future.delayed(const Duration(milliseconds: 120), () {
          if (_isVisible) _showMiniPlayerBackgroundNotification();
        });
      },
      onPlayPause: () {
        togglePlayPause();
        Future.delayed(const Duration(milliseconds: 120), () {
          if (_isVisible) _showMiniPlayerBackgroundNotification();
        });
      },
      onForward10: () {
        seekRelative(const Duration(seconds: 10));
        Future.delayed(const Duration(milliseconds: 120), () {
          if (_isVisible) _showMiniPlayerBackgroundNotification();
        });
      },
      onSeekTo: (target) {
        if (_isYouTube) {
          _youtubeController?.seekTo(target);
        } else {
          _videoPlayerController?.seekTo(target);
        }
        Future.delayed(const Duration(milliseconds: 120), () {
          if (_isVisible) _showMiniPlayerBackgroundNotification();
        });
      },
      onStop: () {
        try {
          _videoPlayerController?.pause();
          _chewieController?.pause();
          _youtubeController?.pause();
        } catch (_) {}
        MediaNotificationService.dismissMediaNotification();
        dismissMiniPlayer();
      },
    );
  }

  void onAppPaused() {
    if (!_isVisible) {
      forcePauseIfInvisible();
      return;
    }
    if (PlaybackSettingsService.backgroundPlay && isPlaying) {
      _showMiniPlayerBackgroundNotification();
    } else {
      try {
        _videoPlayerController?.pause();
        _chewieController?.pause();
        _youtubeController?.pause();
      } catch (_) {}
      MediaNotificationService.dismissMediaNotification();
      notifyListeners();
    }
  }

  void onAppResumed() {
    MediaNotificationService.dismissMediaNotification();
  }

  void restoreToFullScreen(BuildContext context) {
    if (_currentLink == null) return;

    final link = _currentLink!;
    final playlist = List<LinkModel>.from(_playlist);
    final playlistIndex = _playlistIndex;
    final isTemp = _isTempPlayback;
    final vpc = _videoPlayerController;
    final cwc = _chewieController;
    final ytc = _youtubeController;
    final isYt = _isYouTube;

    _removeListeners();

    _isVisible = false;
    _currentLink = null;
    _videoPlayerController = null;
    _chewieController = null;
    _youtubeController = null;
    _playlist = [];
    _playlistIndex = 0;
    notifyListeners();

    Navigator.of(context).push(
      VideoPlayerScreen.route(
        link: link,
        playlist: playlist,
        playlistIndex: playlistIndex,
        isTempPlayback: isTemp,
        existingVideoPlayerController: vpc,
        existingChewieController: cwc,
        existingYoutubeController: ytc,
        existingIsYouTube: isYt,
      ),
    );
  }

  void _onControllerUpdate() {
    notifyListeners();
  }

  void _attachListeners() {
    _videoPlayerController?.addListener(_onControllerUpdate);
    _youtubeController?.addListener(_onControllerUpdate);
  }

  void _removeListeners() {
    try {
      _videoPlayerController?.removeListener(_onControllerUpdate);
    } catch (_) {}
    try {
      _youtubeController?.removeListener(_onControllerUpdate);
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    _removeListeners();
    try {
      _chewieController?.dispose();
    } catch (_) {}
    try {
      _videoPlayerController?.dispose();
    } catch (_) {}
    try {
      _youtubeController?.dispose();
    } catch (_) {}
    super.dispose();
  }
}
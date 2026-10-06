import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:chewie/chewie.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../models/link_model.dart';
import '../services/global_playback_manager.dart';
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
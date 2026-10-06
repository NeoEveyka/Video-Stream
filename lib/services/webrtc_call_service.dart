import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/watch_party_participant_model.dart';
import 'go_relay_service.dart';
import 'playback_settings_service.dart';

/// Mesh WebRTC Video/Audio Calling for Watch Party powered by Go Relay
/// Zero Firebase dependencies! Systematic & crash-proof on PC Desktop & Mobile.
class WebRTCCallService {
  final GoRelayService _relay = GoRelayService.instance;

  MediaStream? _localStream;
  MediaStream? _remoteStream;
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();

  RTCVideoRenderer get localRenderer => _localRenderer;
  RTCVideoRenderer get remoteRenderer => _remoteRenderer;

  final Map<String, RTCPeerConnection> _peerConnections = {};
  final Map<String, RTCVideoRenderer> remoteRenderers = {};
  final Map<String, MediaStream> _remoteStreams = {};
  final Map<String, List<RTCIceCandidate>> _queuedCandidates = {};
  final Map<String, bool> _hasRemoteDescriptions = {};
  final Set<String> _connectingPeers = {};

  StreamSubscription? _meshSignalSubscription;

  bool _isRenderersInitialized = false;
  bool isAudioMuted = true; // Default OFF in party mode!
  bool isVideoOff = true;
  bool isSpeakerOn = true;
  bool isConnected = false;
  bool _isInitializingMedia = false;

  bool isLocalSpeaking = false;
  final Set<String> speakingPeerUids = {};
  Timer? _audioLevelMonitorTimer;

  String? selectedAudioInputId;
  String? selectedAudioOutputId;

  String? _currentRoomId;
  String? _selfUid;
  String? get currentRoomId => _currentRoomId;
  String? get selfUid => _selfUid;
  Function()? _onStateChanged;

  final Map<String, dynamic> _configuration = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
      {'urls': 'stun:stun2.l.google.com:19302'},
      {'urls': 'stun:stun.cloudflare.com:3478'},
      {
        'urls': 'turn:openrelay.metered.ca:80',
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
    ],
    'iceCandidatePoolSize': 0,
    'sdpSemantics': 'unified-plan',
  };

  WebRTCCallService() {
    _listenToMeshSignaling();
  }

  void _listenToMeshSignaling() {
    _meshSignalSubscription?.cancel();
    _meshSignalSubscription = _relay.partyEventStream.listen((packet) async {
      final event = packet['event'] as String? ?? '';
      if (event != 'party_mesh_signal') return;

      final roomId = packet['roomId'] as String? ?? '';
      if (roomId != _currentRoomId) return;

      final payload = packet['payload'] as Map<String, dynamic>? ?? {};
      final to = payload['to'] as String? ?? '';
      if (to != _selfUid) return;

      final from = payload['from'] as String? ?? '';
      if (from.isEmpty) return;
      final type = payload['type'] as String? ?? '';

      try {
        if (type == 'offer') {
          final pc = await _getOrCreatePeerConnection(remoteUid: from, roomId: roomId);
          final sdp = payload['sdp'] as String? ?? '';
          final sdpType = payload['sdpType'] as String? ?? 'offer';
          final offer = RTCSessionDescription(sdp, sdpType);
          await pc.setRemoteDescription(offer);
          _hasRemoteDescriptions[from] = true;
          await _flushQueuedCandidatesForPeer(from);

          final answerOptions = <String, dynamic>{
            'offerToReceiveAudio': 1,
            'offerToReceiveVideo': 1,
          };
          final answer = await pc.createAnswer(answerOptions);
          await pc.setLocalDescription(answer);

          _relay.sendPartyEvent('party_mesh_signal', roomId, {
            'type': 'answer',
            'from': _selfUid,
            'to': from,
            'sdp': answer.sdp,
            'sdpType': answer.type,
          }, targetId: from);
        } else if (type == 'answer') {
          final pc = _peerConnections[from];
          if (pc != null) {
            final sdp = payload['sdp'] as String? ?? '';
            final sdpType = payload['sdpType'] as String? ?? 'answer';
            final answer = RTCSessionDescription(sdp, sdpType);
            await pc.setRemoteDescription(answer);
            _hasRemoteDescriptions[from] = true;
            await _flushQueuedCandidatesForPeer(from);
          }
        } else if (type == 'candidate') {
          final candidate = RTCIceCandidate(
            payload['candidate'] as String?,
            payload['sdpMid'] as String?,
            payload['sdpMLineIndex'] as int?,
          );
          _addOrQueueCandidateForPeer(from, candidate);
        }
      } catch (e) {
        debugPrint("WebRTCCallService mesh signal handling error for $from ($type): $e");
      }
    });
  }

  Future<void> initRenderers() async {
    try {
      if (!_isRenderersInitialized) {
        await _localRenderer.initialize();
        await _remoteRenderer.initialize();
        _isRenderersInitialized = true;
      }
    } catch (e) {
      debugPrint("RTCVideoRenderer init note: $e");
      _isRenderersInitialized = true;
    }
  }

  /// Initialize local audio and video media stream safely with hardware probing
  Future<void> initMedia({bool video = false, bool audio = true}) async {
    if (_localStream != null) return;
    if (_isInitializingMedia) return;
    _isInitializingMedia = true;

    await initRenderers();
    final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    final isWindows = !kIsWeb && Platform.isWindows;

    if (isMobile) {
      try {
        if (audio) await Permission.microphone.request();
        if (video) await Permission.camera.request();
      } catch (e) {
        debugPrint("WebRTCCallService permission request error: $e");
      }
    }

    try {
      // 1. Hardware device discovery probe (especially critical on Windows PC)
      bool hasCam = true;
      bool hasMic = true;
      try {
        final devices = await navigator.mediaDevices.enumerateDevices();
        if (devices.isNotEmpty) {
          hasCam = devices.any((d) => d.kind == 'videoinput');
          hasMic = devices.any((d) => d.kind == 'audioinput');
        }
      } catch (devErr) {
        debugPrint("enumerateDevices note: $devErr");
      }

      final wantVideo = video && hasCam;
      final wantAudio = audio && hasMic;

      if (!wantVideo && !wantAudio) {
        // Device has no mic and no camera: operate in receive-only mode cleanly
        _localRenderer.srcObject = null;
        isAudioMuted = true;
        isVideoOff = true;
        _onStateChanged?.call();
        return;
      }

      // 2. Primary Media Acquisition
      final Map<String, dynamic> mediaConstraints = {
        'audio': wantAudio
            ? (isMobile
                ? {
                    'echoCancellation': true,
                    'noiseSuppression': true,
                    'autoGainControl': true,
                  }
                : true)
            : false,
        'video': wantVideo
            ? (isMobile
                ? {
                    'facingMode': 'user',
                    'mandatory': {
                      'minWidth': '640',
                      'minHeight': '480',
                      'minFrameRate': '30',
                    },
                    'optional': [],
                  }
                : isWindows
                    ? {
                        'width': {'ideal': 640},
                        'height': {'ideal': 480},
                      }
                    : true)
            : false,
      };

      try {
        _localStream = await navigator.mediaDevices.getUserMedia(mediaConstraints);
        _localRenderer.srcObject = wantVideo ? _localStream : null;
        if (_localStream != null && _localStream!.getAudioTracks().isNotEmpty) {
          _localStream!.getAudioTracks()[0].enabled = false; // Always start muted
        }
        isAudioMuted = true;
        isVideoOff = !wantVideo;

        if (isMobile) {
          try {
            await PlaybackSettingsService.enforceMediaAudioMode();
          } catch (_) {}
        }

        _startAudioLevelMonitoring();
        _onStateChanged?.call();
      } catch (primaryErr) {
        debugPrint("Primary getUserMedia error: $primaryErr. Falling back...");

        // 3. Fallback Tier 1: Generic audio + video constraints
        try {
          _localStream = await navigator.mediaDevices.getUserMedia({
            'audio': wantAudio,
            'video': wantVideo,
          });
          _localRenderer.srcObject = wantVideo ? _localStream : null;
          if (_localStream != null && _localStream!.getAudioTracks().isNotEmpty) {
            _localStream!.getAudioTracks()[0].enabled = false;
          }
          isAudioMuted = true;
          isVideoOff = !wantVideo;

          if (isMobile) {
            try {
              await PlaybackSettingsService.enforceMediaAudioMode();
            } catch (_) {}
          }

          _startAudioLevelMonitoring();
          _onStateChanged?.call();
        } catch (fbErr1) {
          debugPrint("Fallback Tier 1 failed: $fbErr1. Attempting audio-only...");

          // 4. Fallback Tier 2: Audio Only
          if (wantAudio) {
            try {
              _localStream = await navigator.mediaDevices.getUserMedia({
                'audio': true,
                'video': false,
              });
              _localRenderer.srcObject = null;
              if (_localStream != null && _localStream!.getAudioTracks().isNotEmpty) {
                _localStream!.getAudioTracks()[0].enabled = false;
              }
              isAudioMuted = true;
              isVideoOff = true;

              if (isMobile) {
                try {
                  await PlaybackSettingsService.enforceMediaAudioMode();
                } catch (_) {}
              }

              _startAudioLevelMonitoring();
              _onStateChanged?.call();
            } catch (fbErr2) {
              debugPrint("Audio-only fallback failed: $fbErr2");
              _localRenderer.srcObject = null;
              isAudioMuted = true;
              isVideoOff = true;
              _onStateChanged?.call();
            }
          } else {
            _localRenderer.srcObject = null;
            isAudioMuted = true;
            isVideoOff = true;
            _onStateChanged?.call();
          }
        }
      }
    } finally {
      _isInitializingMedia = false;
    }
  }

  void _startAudioLevelMonitoring() {
    _audioLevelMonitorTimer?.cancel();
    _audioLevelMonitorTimer = Timer.periodic(const Duration(milliseconds: 350), (_) async {
      if (_peerConnections.isEmpty && (_localStream == null || isAudioMuted)) {
        if (speakingPeerUids.isNotEmpty || isLocalSpeaking) {
          speakingPeerUids.clear();
          isLocalSpeaking = false;
          _onStateChanged?.call();
        }
        return;
      }

      bool stateChanged = false;
      final Set<String> activeNow = {};

      for (final entry in _peerConnections.entries) {
        final peerId = entry.key;
        final pc = entry.value;
        try {
          final stats = await pc.getStats();
          for (final report in stats) {
            if (report.type == 'inbound-rtp' && (report.values['kind'] == 'audio' || report.values['mediaType'] == 'audio')) {
              final level = report.values['audioLevel'];
              final energy = report.values['totalAudioEnergy'];
              if (level != null && (level as num).toDouble() > 0.04) {
                activeNow.add(peerId);
              } else if (energy != null && (energy as num).toDouble() > 0.05) {
                activeNow.add(peerId);
              }
            }
          }
        } catch (_) {}
      }

      if (!setEquals(speakingPeerUids, activeNow)) {
        speakingPeerUids.clear();
        speakingPeerUids.addAll(activeNow);
        stateChanged = true;
      }

      if (stateChanged) {
        _onStateChanged?.call();
      }
    });
  }

  Future<RTCVideoRenderer> getOrCreateRemoteRenderer(String participantId) async {
    if (remoteRenderers.containsKey(participantId)) {
      return remoteRenderers[participantId]!;
    }
    final renderer = RTCVideoRenderer();
    try {
      await renderer.initialize();
    } catch (e) {
      debugPrint("Remote renderer initialize note for $participantId: $e");
    }
    remoteRenderers[participantId] = renderer;
    return renderer;
  }

  Future<void> syncParticipants(
    List<WatchPartyParticipantModel> participants, {
    required String selfUid,
    required String roomId,
    required Function() onStateChanged,
  }) async {
    if (selfUid.isEmpty || roomId.isEmpty) return;

    _selfUid = selfUid;
    _currentRoomId = roomId;
    _onStateChanged = onStateChanged;

    if (_meshSignalSubscription == null) {
      _listenToMeshSignaling();
    }

    if (_localStream == null && !_isInitializingMedia) {
      await initMedia(video: false, audio: true);
    }

    final activeRemoteUids = participants
        .where((p) => p.uid != selfUid && p.uid.isNotEmpty && p.isOnline)
        .map((p) => p.uid)
        .toSet();

    final existingUids = _peerConnections.keys.toList();
    for (final uid in existingUids) {
      if (!activeRemoteUids.contains(uid)) {
        await _removePeer(uid);
      }
    }

    for (final remoteUid in activeRemoteUids) {
      if (!_peerConnections.containsKey(remoteUid) && !_connectingPeers.contains(remoteUid)) {
        _connectToPeer(roomId: roomId, selfUid: selfUid, remoteUid: remoteUid);
      }
    }
  }

  Future<RTCPeerConnection> _getOrCreatePeerConnection({
    required String remoteUid,
    required String roomId,
  }) async {
    if (_peerConnections.containsKey(remoteUid)) {
      return _peerConnections[remoteUid]!;
    }

    await initRenderers();
    final renderer = await getOrCreateRemoteRenderer(remoteUid);

    _queuedCandidates[remoteUid] ??= [];
    _hasRemoteDescriptions[remoteUid] = false;

    final pc = await createPeerConnection(_configuration);
    _peerConnections[remoteUid] = pc;

    if (_localStream != null) {
      if (!kIsWeb && Platform.isWindows) {
        await pc.addStream(_localStream!);
      } else {
        for (var track in _localStream!.getTracks()) {
          try {
            await pc.addTrack(track, _localStream!);
          } catch (trackErr) {
            debugPrint("pc.addTrack error for $remoteUid: $trackErr");
            await pc.addStream(_localStream!);
            break;
          }
        }
      }
    }

    pc.onTrack = (RTCTrackEvent event) {
      if (event.streams.isNotEmpty) {
        final stream = event.streams[0];
        _remoteStreams[remoteUid] = stream;
        if (event.track.kind == 'video') {
          if (renderer.srcObject != stream) {
            renderer.srcObject = stream;
          }
        } else if (event.track.kind == 'audio') {
          try {
            event.track.enableSpeakerphone(isSpeakerOn);
            if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
              Helper.setSpeakerphoneOn(isSpeakerOn);
            }
          } catch (_) {}
        }
        _remoteStream = stream;
      }
      isConnected = true;
      _onStateChanged?.call();
    };

    pc.onIceConnectionState = (RTCIceConnectionState state) {
      if (state == RTCIceConnectionState.RTCIceConnectionStateConnected ||
          state == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
        isConnected = true;
      } else if (state == RTCIceConnectionState.RTCIceConnectionStateDisconnected ||
          state == RTCIceConnectionState.RTCIceConnectionStateFailed ||
          state == RTCIceConnectionState.RTCIceConnectionStateClosed) {
        _checkOverallConnectionState();
      }
      _onStateChanged?.call();
    };

    pc.onConnectionState = (RTCPeerConnectionState state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        isConnected = true;
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        _checkOverallConnectionState();
      }
      _onStateChanged?.call();
    };

    pc.onIceCandidate = (RTCIceCandidate candidate) {
      if (candidate.candidate != null && _selfUid != null) {
        _relay.sendPartyEvent('party_mesh_signal', roomId, {
          'type': 'candidate',
          'from': _selfUid!,
          'to': remoteUid,
          'candidate': candidate.candidate,
          'sdpMid': candidate.sdpMid,
          'sdpMLineIndex': candidate.sdpMLineIndex,
        }, targetId: remoteUid);
      }
    };

    return pc;
  }

  Future<void> _connectToPeer({
    required String roomId,
    required String selfUid,
    required String remoteUid,
  }) async {
    if (_connectingPeers.contains(remoteUid)) return;
    _connectingPeers.add(remoteUid);

    try {
      final pc = await _getOrCreatePeerConnection(remoteUid: remoteUid, roomId: roomId);

      final isInitiator = selfUid.compareTo(remoteUid) < 0;
      if (isInitiator) {
        final offerOptions = <String, dynamic>{
          'offerToReceiveAudio': 1,
          'offerToReceiveVideo': 1,
        };
        final offer = await pc.createOffer(offerOptions);
        await pc.setLocalDescription(offer);

        _relay.sendPartyEvent('party_mesh_signal', roomId, {
          'type': 'offer',
          'from': selfUid,
          'to': remoteUid,
          'sdp': offer.sdp,
          'sdpType': offer.type,
        }, targetId: remoteUid);
      }
    } catch (e) {
      debugPrint("Error connecting to peer $remoteUid: $e");
    } finally {
      _connectingPeers.remove(remoteUid);
    }
  }

  void _addOrQueueCandidateForPeer(String remoteUid, RTCIceCandidate candidate) {
    final pc = _peerConnections[remoteUid];
    final hasRemoteDesc = _hasRemoteDescriptions[remoteUid] ?? false;

    if (hasRemoteDesc && pc != null) {
      try {
        pc.addCandidate(candidate);
      } catch (e) {
        debugPrint("Error adding candidate for peer $remoteUid: $e");
      }
    } else {
      _queuedCandidates.putIfAbsent(remoteUid, () => []).add(candidate);
    }
  }

  Future<void> _flushQueuedCandidatesForPeer(String remoteUid) async {
    _hasRemoteDescriptions[remoteUid] = true;
    final pc = _peerConnections[remoteUid];
    final queue = _queuedCandidates[remoteUid];

    if (pc != null && queue != null) {
      for (var candidate in queue) {
        try {
          await pc.addCandidate(candidate);
        } catch (e) {
          debugPrint("Error flushing candidate for peer $remoteUid: $e");
        }
      }
      queue.clear();
    }
  }

  void _checkOverallConnectionState() {
    isConnected = _peerConnections.values.any((pc) =>
        pc.connectionState == RTCPeerConnectionState.RTCPeerConnectionStateConnected);
  }

  Future<void> _removePeer(String remoteUid) async {
    _queuedCandidates.remove(remoteUid);
    _hasRemoteDescriptions.remove(remoteUid);
    _connectingPeers.remove(remoteUid);

    final stream = _remoteStreams.remove(remoteUid);
    if (stream != null) {
      try {
        stream.getTracks().forEach((t) => t.stop());
        await stream.dispose();
      } catch (_) {}
    }

    final pc = _peerConnections.remove(remoteUid);
    if (pc != null) {
      try {
        await pc.close();
        await pc.dispose();
      } catch (_) {}
    }

    final renderer = remoteRenderers.remove(remoteUid);
    if (renderer != null) {
      try {
        renderer.srcObject = null;
        await renderer.dispose();
      } catch (_) {}
    }

    _checkOverallConnectionState();
    _onStateChanged?.call();
  }

  Future<void> startAsHost({
    required String roomId,
    required String hostId,
    required Function(bool connected) onConnectionChange,
  }) async {
    _selfUid = hostId;
    _currentRoomId = roomId;
    _onStateChanged = () => onConnectionChange(isConnected);
    await initMedia(video: false, audio: true);
  }

  Future<void> joinAsGuest({
    required String roomId,
    required String guestId,
    required Function(bool connected) onConnectionChange,
  }) async {
    _selfUid = guestId;
    _currentRoomId = roomId;
    _onStateChanged = () => onConnectionChange(isConnected);
    await initMedia(video: false, audio: true);
  }

  void toggleMute() {
    isAudioMuted = !isAudioMuted;
    if (_localStream != null && _localStream!.getAudioTracks().isNotEmpty) {
      _localStream!.getAudioTracks()[0].enabled = !isAudioMuted;
    }
    if (isAudioMuted) {
      isLocalSpeaking = false;
    }
    PlaybackSettingsService.enforceMediaAudioMode();
    _onStateChanged?.call();
  }

  void setAudioMuted(bool mute) {
    isAudioMuted = mute;
    if (_localStream != null && _localStream!.getAudioTracks().isNotEmpty) {
      _localStream!.getAudioTracks()[0].enabled = !mute;
    }
    if (mute) {
      isLocalSpeaking = false;
    }
    PlaybackSettingsService.enforceMediaAudioMode();
    _onStateChanged?.call();
  }

  Future<void> toggleCamera() async {
    await initRenderers();
    if (_localStream != null && _localStream!.getVideoTracks().isNotEmpty) {
      isVideoOff = !isVideoOff;
      _localStream!.getVideoTracks()[0].enabled = !isVideoOff;
      _localRenderer.srcObject = isVideoOff ? null : _localStream;
      _onStateChanged?.call();
    } else {
      try {
        final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
        final isWindows = !kIsWeb && Platform.isWindows;
        if (isMobile) {
          try {
            await Permission.camera.request();
          } catch (_) {}
        }
        final Map<String, dynamic> videoConstraints = {
          'audio': false,
          'video': isMobile
              ? {
                  'facingMode': _isFrontCamera ? 'user' : 'environment',
                  'mandatory': {
                    'minWidth': '640',
                    'minHeight': '480',
                    'minFrameRate': '30',
                  },
                  'optional': [],
                }
              : isWindows
                  ? {
                      'width': 640,
                      'height': 480,
                      'frameRate': 30,
                    }
                  : true,
        };
        final newStream = await navigator.mediaDevices.getUserMedia(videoConstraints);
        if (newStream.getVideoTracks().isNotEmpty) {
          final newTrack = newStream.getVideoTracks()[0];
          if (_localStream == null) {
            _localStream = newStream;
          } else {
            _localStream!.addTrack(newTrack);
          }
          for (final entry in _peerConnections.entries) {
            try {
              // Windows: use addTrack only (not addStream) to avoid double-sink
              // VideoSinkAdapter refcount crash. addStream re-adds all tracks
              // which creates a second VideoSinkAdapter on an already-tracked
              // source → RTCVideoSourceImpl refcount hits 0 → dtor → device lost.
              await entry.value.addTrack(newTrack, _localStream!);
              await _renegotiatePeer(entry.key);
            } catch (e) {
              debugPrint("Error adding video track to peer ${entry.key}: $e");
            }
          }
          // Windows: give libwebrtc a tick to stabilise native source refcounts
          // BEFORE assigning srcObject. Assigning it earlier creates a second
          // VideoSinkAdapter while peer-connection transceivers are still being
          // restructured, dropping the refcount to 0 → "Lost connection to device".
          if (!kIsWeb && Platform.isWindows) {
            await Future.delayed(const Duration(milliseconds: 200));
          }
          _localRenderer.srcObject = _localStream;
          isVideoOff = false;
          _onStateChanged?.call();
        }
      } catch (e) {
        debugPrint("Failed to acquire video on toggleCamera: $e");
        isVideoOff = true;
        _onStateChanged?.call();
      }
    }
  }

  Future<void> _renegotiatePeer(String remoteUid) async {
    final pc = _peerConnections[remoteUid];
    if (pc == null || _currentRoomId == null || _selfUid == null) return;
    try {
      final offerOptions = <String, dynamic>{
        'offerToReceiveAudio': 1,
        'offerToReceiveVideo': 1,
      };
      final offer = await pc.createOffer(offerOptions);
      await pc.setLocalDescription(offer);

      _relay.sendPartyEvent('party_mesh_signal', _currentRoomId!, {
        'type': 'offer',
        'from': _selfUid!,
        'to': remoteUid,
        'sdp': offer.sdp,
        'sdpType': offer.type,
      }, targetId: remoteUid);
    } catch (e) {
      debugPrint("Renegotiate peer $remoteUid error: $e");
    }
  }

  bool _isFrontCamera = true;
  bool get isFrontCamera => _isFrontCamera;

  Future<void> switchCamera() async {
    final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    if (!isMobile) return;
    if (_localStream == null || _localStream!.getVideoTracks().isEmpty) return;
    try {
      final videoTrack = _localStream!.getVideoTracks()[0];
      await Helper.switchCamera(videoTrack);
      _isFrontCamera = !_isFrontCamera;
      _onStateChanged?.call();
    } catch (e) {
      debugPrint("switchCamera error: $e");
    }
  }

  void toggleSpeaker() {
    isSpeakerOn = !isSpeakerOn;
    final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    if (isMobile) {
      try {
        Helper.setSpeakerphoneOn(isSpeakerOn);
      } catch (_) {}
    }
    if (_remoteStream != null && _remoteStream!.getAudioTracks().isNotEmpty) {
      _remoteStream!.getAudioTracks()[0].enableSpeakerphone(isSpeakerOn);
    }
    for (var stream in _remoteStreams.values) {
      if (stream.getAudioTracks().isNotEmpty) {
        stream.getAudioTracks()[0].enableSpeakerphone(isSpeakerOn);
      }
    }
    _onStateChanged?.call();
  }

  Future<List<MediaDeviceInfo>> getAudioInputs() async {
    try {
      final devices = await navigator.mediaDevices.enumerateDevices();
      return devices.where((d) => d.kind == 'audioinput').toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<MediaDeviceInfo>> getAudioOutputs() async {
    try {
      final devices = await navigator.mediaDevices.enumerateDevices();
      return devices.where((d) => d.kind == 'audiooutput').toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> selectAudioInput(String deviceId) async {
    try {
      selectedAudioInputId = deviceId;
      await Helper.selectAudioInput(deviceId);
    } catch (_) {}
  }

  Future<void> selectAudioOutput(String deviceId) async {
    try {
      selectedAudioOutputId = deviceId;
      await Helper.selectAudioOutput(deviceId);
      isSpeakerOn = (deviceId.toLowerCase().contains('speaker') || !deviceId.toLowerCase().contains('earpiece'));
    } catch (_) {}
  }

  /// Immediately stop microphone, camera, and local capture
  Future<void> stopLocalMedia() async {
    try {
      _localRenderer.srcObject = null;
      _localStream?.getTracks().forEach((track) {
        try {
          track.enabled = false;
          track.stop();
        } catch (_) {}
      });
      await _localStream?.dispose();
      _localStream = null;
    } catch (_) {}
  }

  Future<void> dispose() async {
    _audioLevelMonitorTimer?.cancel();
    _audioLevelMonitorTimer = null;
    speakingPeerUids.clear();
    isLocalSpeaking = false;
    _meshSignalSubscription?.cancel();
    _meshSignalSubscription = null;
    _queuedCandidates.clear();
    _hasRemoteDescriptions.clear();
    _connectingPeers.clear();

    await stopLocalMedia();

    try {
      _remoteStream?.getTracks().forEach((track) {
        try {
          track.enabled = false;
          track.stop();
        } catch (_) {}
      });
      await _remoteStream?.dispose();
      _remoteStream = null;
    } catch (_) {}

    for (var stream in _remoteStreams.values) {
      try {
        stream.getTracks().forEach((t) {
          try {
            t.enabled = false;
            t.stop();
          } catch (_) {}
        });
        await stream.dispose();
      } catch (_) {}
    }
    _remoteStreams.clear();

    for (var pc in _peerConnections.values) {
      try {
        await pc.close();
        await pc.dispose();
      } catch (_) {}
    }
    _peerConnections.clear();

    // Dispose local + remote renderers fully (not just null srcObject) to release
    // native GPU textures. Missing .dispose() caused texture leaks on session end.
    try {
      _localRenderer.srcObject = null;
      await _localRenderer.dispose();
    } catch (_) {}
    try {
      _remoteRenderer.srcObject = null;
      await _remoteRenderer.dispose();
    } catch (_) {}

    for (var r in remoteRenderers.values) {
      try {
        r.srcObject = null;
        await r.dispose();
      } catch (_) {}
    }
    remoteRenderers.clear();

    _isRenderersInitialized = false;
    isConnected = false;
    // Reset media state flags so a re-join starts clean.
    isAudioMuted = true;
    isVideoOff = true;
    isSpeakerOn = true;
    _currentRoomId = null;
    _selfUid = null;
    _onStateChanged = null;
  }
}


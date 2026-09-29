import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../models/call_session_model.dart';
import '../models/user_model.dart';
import 'go_relay_service.dart';

/// Direct 1-to-1 WebRTC Call Service powered by Go Server WebSocket Signaling
/// Zero Firebase dependencies!
class DirectCallService {
  final GoRelayService _relay = GoRelayService.instance;

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  MediaStream? _remoteStream;

  RTCVideoRenderer localRenderer = RTCVideoRenderer();
  RTCVideoRenderer remoteRenderer = RTCVideoRenderer();
  bool _isRenderersInitialized = false;

  bool _isAudioMuted = false;
  bool _isVideoOff = false;
  bool _isSpeakerOn = true;
  bool _isConnected = false;
  bool _isRemoteAudioMuted = false;
  bool _isRemoteVideoOff = false;
  bool _isFrontCamera = true;

  bool get isAudioMuted => _isAudioMuted;
  bool get isVideoOff => _isVideoOff;
  bool get isSpeakerOn => _isSpeakerOn;
  bool get isConnected => _isConnected;
  bool get isRemoteAudioMuted => _isRemoteAudioMuted;
  bool get isRemoteVideoOff => _isRemoteVideoOff;
  bool get isFrontCamera => _isFrontCamera;

  final List<RTCIceCandidate> _queuedCandidates = [];
  bool _hasRemoteDescription = false;
  String? _pendingOfferSDP;

  final _incomingCallController = StreamController<CallSessionModel?>.broadcast();
  final _callSessionController = StreamController<CallSessionModel?>.broadcast();
  StreamSubscription? _signalSubscription;

  CallSessionModel? _activeCall;
  String? _currentRemoteUserId;
  String? _callEndReason;
  String? get callEndReason => _callEndReason;
  Timer? _ringingTimeoutTimer;

  // Google STUN + Metered Open Relay TURN Servers
  final Map<String, dynamic> _iceServers = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
      {'urls': 'stun:stun2.l.google.com:19302'},
      {'urls': 'stun:stun3.l.google.com:19302'},
      {'urls': 'stun:stun4.l.google.com:19302'},
      {'urls': 'stun:global.stun.twilio.com:3478'},
      {
        'urls': 'turn:openrelay.metered.ca:80',
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
      {
        'urls': 'turn:openrelay.metered.ca:443',
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
      {
        'urls': 'turn:openrelay.metered.ca:443?transport=tcp',
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
    ],
    'iceCandidatePoolSize': 10,
    'sdpSemantics': 'unified-plan',
  };

  DirectCallService() {
    _listenToSignals();
  }

  void _listenToSignals() {
    _signalSubscription = _relay.callSignalStream.listen((packet) async {
      try {
        final event = packet['event'] as String? ?? '';
        final rawPayload = packet['payload'];
        final payload = rawPayload is Map ? Map<String, dynamic>.from(rawPayload) : <String, dynamic>{};
        final senderId = packet['senderId']?.toString() ?? '';

        debugPrint("📞 DirectCallService signal received: $event (from: $senderId)");

        switch (event) {
          case 'call_offer':
            final callId = payload['callId']?.toString() ?? '';
            final callTypeStr = payload['callType']?.toString() ?? 'audio';
            final callerId = (payload['callerId']?.toString().isNotEmpty == true)
                ? payload['callerId'].toString()
                : senderId;
            final callerName = payload['callerName']?.toString() ?? 'Caller';
            final callerPhoto = payload['callerPhoto']?.toString() ?? '';
            final sdp = payload['sdp'] as String? ?? '';

            // If already in an active connected call with this peer, treat as renegotiation
            if (_activeCall != null && _isConnected && _peerConnection != null) {
              try {
                final desc = RTCSessionDescription(sdp, 'offer');
                await _peerConnection!.setRemoteDescription(desc);
                _hasRemoteDescription = true;
                await _flushQueuedCandidates();

                final answerOptions = <String, dynamic>{
                  'offerToReceiveAudio': 1,
                  'offerToReceiveVideo': 1,
                };
                final answer = await _peerConnection!.createAnswer(answerOptions);
                await _peerConnection!.setLocalDescription(answer);

                _relay.sendCallSignal('call_answer', {
                  'callId': _activeCall!.callId,
                  'sdp': answer.sdp,
                  'sdpType': answer.type,
                }, targetId: callerId);
              } catch (renegErr) {
                debugPrint("Error handling renegotiation offer: $renegErr");
              }
              break;
            }

            final session = CallSessionModel(
              callId: callId,
              callerId: callerId,
              callerName: callerName,
              callerPhoto: callerPhoto,
              receiverId: payload['calleeId']?.toString() ?? '',
              receiverName: _relay.currentUser?.displayName ?? 'Me',
              callType: callTypeStr == 'video'
                  ? DirectCallType.video
                  : DirectCallType.audio,
              status: DirectCallStatus.calling,
              createdAt: DateTime.now(),
            );

            _callEndReason = null;
            _activeCall = session;
            _currentRemoteUserId = callerId;
            _pendingOfferSDP = sdp;
            _incomingCallController.add(session);
            _callSessionController.add(session);

            // Acknowledge to caller that phone is ringing
            _relay.sendCallSignal('call_ringing', {
              'callId': callId,
            }, targetId: callerId);

            if (sdp.isNotEmpty) {
              await _handleIncomingOfferSDP(sdp);
            }
            break;

          case 'call_ringing':
            if (_activeCall != null && _activeCall!.status == DirectCallStatus.calling) {
              _activeCall = _activeCall!.copyWith(status: DirectCallStatus.ringing);
              _callSessionController.add(_activeCall);
            }
            break;

          case 'call_answer':
            final sdp = payload['sdp'] as String? ?? '';
            if (sdp.isNotEmpty && _peerConnection != null) {
              final desc = RTCSessionDescription(sdp, 'answer');
              await _peerConnection!.setRemoteDescription(desc);
              _hasRemoteDescription = true;
              await _flushQueuedCandidates();

              _isConnected = true;
              _ringingTimeoutTimer?.cancel();
              _activeCall = _activeCall?.copyWith(status: DirectCallStatus.connected);
              _callSessionController.add(_activeCall);
              _syncMediaState();
            }
            break;

          case 'call_candidate':
            final candRaw = payload['candidate'];
            final candMap = candRaw is Map ? Map<String, dynamic>.from(candRaw) : null;
            if (candMap != null) {
              final mLineIndex = candMap['sdpMLineIndex'];
              final candidate = RTCIceCandidate(
                candMap['candidate']?.toString(),
                candMap['sdpMid']?.toString(),
                mLineIndex is num ? mLineIndex.toInt() : null,
              );
              _addOrQueueCandidate(candidate);
            }
            break;

          case 'call_reject':
            final reason = payload['reason']?.toString() ?? 'declined';
            _ringingTimeoutTimer?.cancel();
            _callEndReason = (reason == 'user_offline')
                ? 'User is currently offline'
                : 'Call declined';
            _activeCall = _activeCall?.copyWith(status: DirectCallStatus.declined);
            _callSessionController.add(_activeCall);
            _incomingCallController.add(null);
            break;

          case 'call_media_state':
            final callId = payload['callId']?.toString() ?? '';
            if (_activeCall != null && _activeCall!.callId == callId) {
              if (payload.containsKey('isAudioMuted')) {
                _isRemoteAudioMuted = payload['isAudioMuted'] == true;
              }
              if (payload.containsKey('isVideoOff')) {
                _isRemoteVideoOff = payload['isVideoOff'] == true;
              }
              _callSessionController.add(_activeCall);
            }
            break;

          case 'call_end':
            final reason = payload['reason']?.toString() ?? 'ended';
            _ringingTimeoutTimer?.cancel();
            _callEndReason = (reason == 'busy')
                ? 'User is busy on another call'
                : 'Call ended';
            _activeCall = _activeCall?.copyWith(status: DirectCallStatus.ended);
            _callSessionController.add(_activeCall);
            _incomingCallController.add(null);
            break;
        }
      } catch (e, stack) {
        debugPrint("❌ DirectCallService signal handling error: $e\n$stack");
      }
    });
  }

  Future<void> _handleIncomingOfferSDP(String sdp) async {
    _pendingOfferSDP = sdp;
    if (_peerConnection != null) {
      try {
        final desc = RTCSessionDescription(sdp, 'offer');
        await _peerConnection!.setRemoteDescription(desc);
        _hasRemoteDescription = true;
        await _flushQueuedCandidates();
      } catch (e) {
        debugPrint("setRemoteDescription error: $e");
      }
    }
  }

  /// Stream incoming active call for the current user
  Stream<CallSessionModel?> streamIncomingCall(String currentUserId) {
    return _incomingCallController.stream;
  }

  /// Stream call session status changes
  Stream<CallSessionModel?> streamCallSession(String callId) {
    return _callSessionController.stream;
  }

  /// Initialize video renderers safely
  Future<void> initRenderers() async {
    try {
      if (!_isRenderersInitialized) {
        await localRenderer.initialize();
        await remoteRenderer.initialize();
        _isRenderersInitialized = true;
      }
    } catch (e) {
      debugPrint("Re-initializing renderers: $e");
      localRenderer = RTCVideoRenderer();
      remoteRenderer = RTCVideoRenderer();
      await localRenderer.initialize();
      await remoteRenderer.initialize();
      _isRenderersInitialized = true;
    }
  }

  /// Initialize local audio and video media stream safely (Phone & PC Desktop Compatible)
  Future<void> initMedia({bool video = true, bool audio = true}) async {
    // 1. Cleanup any previous leftover stream to avoid camera lock / DirectShow crash
    if (_localStream != null) {
      try {
        _localStream!.getTracks().forEach((track) => track.stop());
        await _localStream!.dispose();
      } catch (_) {}
      _localStream = null;
    }
    localRenderer.srcObject = null;

    await initRenderers();
    final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    final isWindows = !kIsWeb && Platform.isWindows;

    // 2. Hardware device discovery probe (crucial on Windows PC)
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
      localRenderer.srcObject = null;
      _isAudioMuted = true;
      _isVideoOff = true;
      return;
    }

    // 3. Windows-Specific Isolated Media Acquisition (Prevents DirectShow + WASAPI C++ thread crash)
    if (isWindows && wantVideo && wantAudio) {
      try {
        final audioStream = await navigator.mediaDevices.getUserMedia({'audio': true, 'video': false});
        final videoStream = await navigator.mediaDevices.getUserMedia({
          'audio': false,
          'video': {
            'mandatory': {
              'minWidth': '640',
              'minHeight': '480',
              'maxWidth': '1280',
              'maxHeight': '720',
              'minFrameRate': '15',
              'maxFrameRate': '30',
            },
            'optional': [],
          },
        });

        final combined = await createLocalMediaStream('local_stream_${DateTime.now().millisecondsSinceEpoch}');
        for (final t in audioStream.getAudioTracks()) {
          combined.addTrack(t);
        }
        for (final t in videoStream.getVideoTracks()) {
          combined.addTrack(t);
        }
        _localStream = combined;
        _isAudioMuted = false;
        _isVideoOff = false;
        await Future.delayed(const Duration(milliseconds: 60));
        localRenderer.srcObject = _localStream;
        return;
      } catch (winErr) {
        debugPrint("DirectCallService Windows isolated stream error: $winErr. Trying unified fallback...");
      }
    }

    // 4. Primary Safe Constraints (Mobile & Standard Platforms)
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
                  'mandatory': {
                    'minWidth': '640',
                    'minHeight': '480',
                    'minFrameRate': '30',
                  },
                  'facingMode': 'user',
                  'optional': [],
                }
              : isWindows
                  ? {
                      'mandatory': {
                        'minWidth': '640',
                        'minHeight': '480',
                        'maxWidth': '1280',
                        'maxHeight': '720',
                        'minFrameRate': '15',
                        'maxFrameRate': '30',
                      },
                      'optional': [],
                    }
                  : true)
          : false,
    };

    try {
      _localStream = await navigator.mediaDevices.getUserMedia(mediaConstraints);
      localRenderer.srcObject = wantVideo ? _localStream : null;
      _isAudioMuted = !wantAudio;
      _isVideoOff = !wantVideo;
      return;
    } catch (primaryErr) {
      debugPrint("DirectCallService primary getUserMedia failed on PC: $primaryErr");

      // 5. Fallback 1: Generic audio + video constraints
      if (wantVideo) {
        try {
          _localStream = await navigator.mediaDevices.getUserMedia({
            'audio': wantAudio,
            'video': true,
          });
          localRenderer.srcObject = _localStream;
          _isAudioMuted = !wantAudio;
          _isVideoOff = false;
          return;
        } catch (fbErr1) {
          debugPrint("Fallback generic video failed: $fbErr1. Falling back to audio-only...");
        }
      }

      // 6. Fallback 2: Audio Only (if camera DirectShow fails / missing)
      if (wantAudio) {
        try {
          _localStream = await navigator.mediaDevices.getUserMedia({
            'audio': true,
            'video': false,
          });
          localRenderer.srcObject = null;
          _isAudioMuted = false;
          _isVideoOff = true;
          return;
        } catch (fbErr2) {
          debugPrint("Audio-only fallback failed: $fbErr2");
        }
      }

      // 7. Receive-only mode
      _localStream = null;
      localRenderer.srcObject = null;
      _isAudioMuted = true;
      _isVideoOff = true;
    }
  }

  /// Start an Outgoing Call (wrapper for caller UI)
  Future<CallSessionModel> startCall({
    required UserModel caller,
    required String receiverId,
    required String receiverName,
    String receiverPhoto = '',
    required DirectCallType callType,
    Function(bool connected)? onConnectionChange,
  }) {
    return makeCall(
      caller: caller,
      targetUserId: receiverId,
      targetUserName: receiverName,
      targetUserPhoto: receiverPhoto,
      callType: callType,
      onConnectionChange: onConnectionChange,
    );
  }

  /// Start an Outgoing Call (Caller)
  Future<CallSessionModel> makeCall({
    required UserModel caller,
    required String targetUserId,
    required String targetUserName,
    String targetUserPhoto = '',
    String? connectionId,
    required DirectCallType callType,
    Function(bool connected)? onConnectionChange,
  }) async {
    _callEndReason = null;
    _hasRemoteDescription = false;
    _queuedCandidates.clear();
    _currentRemoteUserId = targetUserId;
    _isRemoteAudioMuted = false;
    _isRemoteVideoOff = (callType == DirectCallType.audio);
    _isFrontCamera = true;

    final callId = "call_${caller.uid}_${DateTime.now().millisecondsSinceEpoch}";

    await initMedia(video: callType == DirectCallType.video, audio: true);

    _peerConnection = await createPeerConnection(_iceServers);

    _peerConnection!.onIceCandidate = (RTCIceCandidate candidate) {
      if (candidate.candidate != null && candidate.candidate!.isNotEmpty) {
        _relay.sendCallSignal('call_candidate', {
          'callId': callId,
          'candidate': {
            'candidate': candidate.candidate,
            'sdpMid': candidate.sdpMid,
            'sdpMLineIndex': candidate.sdpMLineIndex,
          },
        }, targetId: targetUserId);
      }
    };

    _peerConnection!.onTrack = (RTCTrackEvent event) async {
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams[0];
      } else if (event.track.kind != null) {
        _remoteStream ??= await createLocalMediaStream('remote_stream_${caller.uid}');
        _remoteStream!.addTrack(event.track);
      }
      remoteRenderer.srcObject = _remoteStream;
      _isConnected = true;
      _ringingTimeoutTimer?.cancel();
      _activeCall = _activeCall?.copyWith(status: DirectCallStatus.connected);
      _callSessionController.add(_activeCall);
      onConnectionChange?.call(true);
    };

    _peerConnection!.onAddStream = (MediaStream stream) {
      _remoteStream = stream;
      remoteRenderer.srcObject = stream;
      _isConnected = true;
      _ringingTimeoutTimer?.cancel();
      _activeCall = _activeCall?.copyWith(status: DirectCallStatus.connected);
      _callSessionController.add(_activeCall);
      onConnectionChange?.call(true);
    };

    _peerConnection!.onIceConnectionState = (RTCIceConnectionState state) {
      debugPrint("🧊 Caller ICE state: $state");
      if (state == RTCIceConnectionState.RTCIceConnectionStateConnected ||
          state == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
        _isConnected = true;
        _ringingTimeoutTimer?.cancel();
        _activeCall = _activeCall?.copyWith(status: DirectCallStatus.connected);
        _callSessionController.add(_activeCall);
        onConnectionChange?.call(true);
      }
    };

    _peerConnection!.onConnectionState = (RTCPeerConnectionState state) {
      debugPrint("📡 Caller connection state: $state");
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _isConnected = true;
        _ringingTimeoutTimer?.cancel();
        _activeCall = _activeCall?.copyWith(status: DirectCallStatus.connected);
        _callSessionController.add(_activeCall);
        onConnectionChange?.call(true);
      }
    };

    if (_localStream != null) {
      for (var track in _localStream!.getTracks()) {
        await _peerConnection!.addTrack(track, _localStream!);
      }
    }

    // Standard Offer options ensuring audio and video negotiation
    final offerOptions = <String, dynamic>{
      'offerToReceiveAudio': 1,
      'offerToReceiveVideo': callType == DirectCallType.video ? 1 : 0,
    };

    // Create SDP Offer
    final offer = await _peerConnection!.createOffer(offerOptions);
    await _peerConnection!.setLocalDescription(offer);

    final callSession = CallSessionModel(
      callId: callId,
      callerId: caller.uid,
      callerName: caller.displayName,
      callerPhoto: caller.photoUrl,
      receiverId: targetUserId,
      receiverName: targetUserName,
      receiverPhoto: targetUserPhoto,
      callType: callType,
      status: DirectCallStatus.calling,
      createdAt: DateTime.now(),
    );

    _activeCall = callSession;
    _callSessionController.add(callSession);

    // Transmit offer over Go WebSocket
    _relay.sendCallSignal('call_offer', {
      'callId': callId,
      'callType': callType.name,
      'callerId': caller.uid,
      'callerName': caller.displayName,
      'callerPhoto': caller.photoUrl,
      'calleeId': targetUserId,
      'sdp': offer.sdp,
      'sdpType': offer.type,
    }, targetId: targetUserId);

    // Auto-timeout after 45s if no answer
    _ringingTimeoutTimer?.cancel();
    _ringingTimeoutTimer = Timer(const Duration(seconds: 45), () {
      if (_activeCall != null && _activeCall!.status != DirectCallStatus.connected) {
        _callEndReason = "No answer";
        endCall(_activeCall?.callId, 'missed');
      }
    });

    return callSession;
  }

  /// Answer an Incoming Call (Callee)
  Future<void> answerCall({
    required String callId,
    required DirectCallType callType,
    String? callerId,
    Function(bool connected)? onConnectionChange,
  }) async {
    _callEndReason = null;
    _hasRemoteDescription = false;
    _isRemoteAudioMuted = false;
    _isRemoteVideoOff = (callType == DirectCallType.audio);
    _isFrontCamera = true;
    // NOTE: DO NOT clear _queuedCandidates here!
    // Candidates gathered while ringing are preserved and flushed after setRemoteDescription.
    if (callerId != null && callerId.isNotEmpty) {
      _currentRemoteUserId = callerId;
    }

    await initMedia(video: callType == DirectCallType.video, audio: true);

    _peerConnection = await createPeerConnection(_iceServers);

    _peerConnection!.onIceCandidate = (RTCIceCandidate candidate) {
      if (candidate.candidate != null && candidate.candidate!.isNotEmpty && _currentRemoteUserId != null) {
        _relay.sendCallSignal('call_candidate', {
          'callId': callId,
          'candidate': {
            'candidate': candidate.candidate,
            'sdpMid': candidate.sdpMid,
            'sdpMLineIndex': candidate.sdpMLineIndex,
          },
        }, targetId: _currentRemoteUserId!);
      }
    };

    _peerConnection!.onTrack = (RTCTrackEvent event) async {
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams[0];
      } else if (event.track.kind != null) {
        _remoteStream ??= await createLocalMediaStream('remote_stream_${callerId ?? "caller"}');
        _remoteStream!.addTrack(event.track);
      }
      remoteRenderer.srcObject = _remoteStream;
      _isConnected = true;
      _activeCall = _activeCall?.copyWith(status: DirectCallStatus.connected);
      _callSessionController.add(_activeCall);
      onConnectionChange?.call(true);
    };

    _peerConnection!.onAddStream = (MediaStream stream) {
      _remoteStream = stream;
      remoteRenderer.srcObject = stream;
      _isConnected = true;
      _activeCall = _activeCall?.copyWith(status: DirectCallStatus.connected);
      _callSessionController.add(_activeCall);
      onConnectionChange?.call(true);
    };

    _peerConnection!.onIceConnectionState = (RTCIceConnectionState state) {
      debugPrint("🧊 Callee ICE state: $state");
      if (state == RTCIceConnectionState.RTCIceConnectionStateConnected ||
          state == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
        _isConnected = true;
        _activeCall = _activeCall?.copyWith(status: DirectCallStatus.connected);
        _callSessionController.add(_activeCall);
        onConnectionChange?.call(true);
      }
    };

    _peerConnection!.onConnectionState = (RTCPeerConnectionState state) {
      debugPrint("📡 Callee connection state: $state");
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _isConnected = true;
        _activeCall = _activeCall?.copyWith(status: DirectCallStatus.connected);
        _callSessionController.add(_activeCall);
        onConnectionChange?.call(true);
      }
    };

    if (_localStream != null) {
      for (var track in _localStream!.getTracks()) {
        await _peerConnection!.addTrack(track, _localStream!);
      }
    }

    // 1. Mandatory WebRTC Step: Set remote description with the offer SDP FIRST
    if (_pendingOfferSDP != null && _pendingOfferSDP!.isNotEmpty) {
      try {
        final offerDesc = RTCSessionDescription(_pendingOfferSDP!, 'offer');
        await _peerConnection!.setRemoteDescription(offerDesc);
        _hasRemoteDescription = true;
        await _flushQueuedCandidates();
      } catch (e) {
        debugPrint("answerCall setRemoteDescription error: $e");
      }
    } else {
      debugPrint("⚠️ WARNING: answerCall has no pending offer SDP!");
    }

    // 2. Create answer with standard options
    final answerOptions = <String, dynamic>{
      'offerToReceiveAudio': 1,
      'offerToReceiveVideo': callType == DirectCallType.video ? 1 : 0,
    };
    final answer = await _peerConnection!.createAnswer(answerOptions);
    await _peerConnection!.setLocalDescription(answer);

    // 3. Transmit answer to caller over Go WebSocket
    if (_currentRemoteUserId != null) {
      _relay.sendCallSignal('call_answer', {
        'callId': callId,
        'sdp': answer.sdp,
        'sdpType': answer.type,
      }, targetId: _currentRemoteUserId!);
    }

    _activeCall = _activeCall?.copyWith(status: DirectCallStatus.connected);
    _callSessionController.add(_activeCall);
    _incomingCallController.add(null);
    _syncMediaState();
  }

  void _addOrQueueCandidate(RTCIceCandidate candidate) async {
    if (_peerConnection != null && _hasRemoteDescription) {
      try {
        await _peerConnection!.addCandidate(candidate);
      } catch (e) {
        debugPrint("addCandidate error: $e");
      }
    } else {
      _queuedCandidates.add(candidate);
    }
  }

  Future<void> _flushQueuedCandidates() async {
    if (_peerConnection == null || !_hasRemoteDescription) return;
    for (final candidate in _queuedCandidates) {
      try {
        await _peerConnection!.addCandidate(candidate);
      } catch (e) {
        debugPrint("Flush candidate error: $e");
      }
    }
    _queuedCandidates.clear();
  }

  /// Decline incoming call
  Future<void> declineCall([String? callId]) async {
    await rejectCall(callId: callId ?? _activeCall?.callId ?? '', callerId: _currentRemoteUserId ?? '');
  }

  /// End or Hang Up Call
  Future<void> endCall([dynamic callId, String? reason]) async {
    final effectiveCallId = (callId is String ? callId : null) ?? _activeCall?.callId ?? '';
    if (_currentRemoteUserId != null && effectiveCallId.isNotEmpty) {
      _relay.sendCallSignal('call_end', {
        'callId': effectiveCallId,
        'reason': reason ?? 'normal',
      }, targetId: _currentRemoteUserId!);
    }

    _incomingCallController.add(null);
    _callSessionController.add(null);
    _activeCall = null;
    _currentRemoteUserId = null;

    await cleanUp();
  }

  /// Reject an incoming call
  Future<void> rejectCall({required String callId, required String callerId, String? reason}) async {
    _relay.sendCallSignal('call_reject', {
      'callId': callId,
      'reason': reason ?? 'declined',
    }, targetId: callerId);

    _incomingCallController.add(null);
    _callSessionController.add(null);
    _activeCall = null;
    _currentRemoteUserId = null;

    await cleanUp();
  }

  Future<void> disposeCall() async {
    await cleanUp();
  }

  Future<void> cleanUp() async {
    _ringingTimeoutTimer?.cancel();
    _ringingTimeoutTimer = null;
    _isConnected = false;
    _pendingOfferSDP = null;
    _hasRemoteDescription = false;
    _queuedCandidates.clear();
    _isRemoteAudioMuted = false;
    _isRemoteVideoOff = false;
    _isFrontCamera = true;
    try {
      _localStream?.getTracks().forEach((track) {
        track.stop();
      });
      await _localStream?.dispose();
      _localStream = null;

      _remoteStream?.getTracks().forEach((track) {
        track.stop();
      });
      await _remoteStream?.dispose();
      _remoteStream = null;

      await _peerConnection?.close();
      await _peerConnection?.dispose();
      _peerConnection = null;

      localRenderer.srcObject = null;
      remoteRenderer.srcObject = null;
    } catch (e) {
      debugPrint("CleanUp error: $e");
    }
  }

  void _syncMediaState() {
    if (_currentRemoteUserId != null && _activeCall != null) {
      _relay.sendCallSignal('call_media_state', {
        'callId': _activeCall!.callId,
        'isAudioMuted': _isAudioMuted,
        'isVideoOff': _isVideoOff,
      }, targetId: _currentRemoteUserId!);
    }
  }

  void toggleMute() {
    _isAudioMuted = !_isAudioMuted;
    toggleAudio(_isAudioMuted);
  }

  Future<void> toggleCamera() async {
    _isVideoOff = !_isVideoOff;
    await toggleVideo(_isVideoOff);
  }

  void toggleAudio(bool muted) {
    _isAudioMuted = muted;
    _localStream?.getAudioTracks().forEach((track) {
      track.enabled = !muted;
    });
    _syncMediaState();
  }

  Future<void> toggleVideo(bool videoOff) async {
    _isVideoOff = videoOff;
    final videoTracks = _localStream?.getVideoTracks() ?? [];
    if (videoTracks.isNotEmpty) {
      for (final track in videoTracks) {
        track.enabled = !videoOff;
      }
      localRenderer.srcObject = videoOff ? null : _localStream;
      _syncMediaState();
    } else if (!videoOff) {
      // Dynamic camera acquisition and renegotiation during active call
      try {
        final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
        final isWindows = !kIsWeb && Platform.isWindows;
        final Map<String, dynamic> videoConstraints = {
          'audio': false,
          'video': isMobile
              ? {
                  'mandatory': {
                    'minWidth': '640',
                    'minHeight': '480',
                    'minFrameRate': '30',
                  },
                  'facingMode': _isFrontCamera ? 'user' : 'environment',
                  'optional': [],
                }
              : isWindows
                  ? {
                      'mandatory': {
                        'minWidth': '640',
                        'minHeight': '480',
                        'maxWidth': '1280',
                        'maxHeight': '720',
                        'minFrameRate': '15',
                        'maxFrameRate': '30',
                      },
                      'optional': [],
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
          if (_peerConnection != null) {
            await _peerConnection!.addTrack(newTrack, _localStream!);
            await _renegotiate();
          }
          localRenderer.srcObject = _localStream;
          _isVideoOff = false;
          _syncMediaState();
        }
      } catch (e) {
        debugPrint("Dynamic video acquisition error in direct call: $e");
        _isVideoOff = true;
      }
    }
  }

  Future<void> _renegotiate() async {
    if (_peerConnection == null || _currentRemoteUserId == null || _activeCall == null) return;
    try {
      final offerOptions = <String, dynamic>{
        'offerToReceiveAudio': 1,
        'offerToReceiveVideo': 1,
      };
      final offer = await _peerConnection!.createOffer(offerOptions);
      await _peerConnection!.setLocalDescription(offer);

      _relay.sendCallSignal('call_offer', {
        'callId': _activeCall!.callId,
        'callType': 'video',
        'callerId': _activeCall!.callerId,
        'callerName': _activeCall!.callerName,
        'callerPhoto': _activeCall!.callerPhoto,
        'calleeId': _activeCall!.receiverId,
        'sdp': offer.sdp,
        'sdpType': offer.type,
      }, targetId: _currentRemoteUserId!);
    } catch (e) {
      debugPrint("Direct call renegotiation error: $e");
    }
  }

  void toggleSpeaker([bool? speakerOn]) {
    _isSpeakerOn = speakerOn ?? !_isSpeakerOn;
    final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    if (isMobile) {
      try {
        Helper.setSpeakerphoneOn(_isSpeakerOn);
      } catch (_) {}
      try {
        _localStream?.getAudioTracks().forEach((track) {
          track.enableSpeakerphone(_isSpeakerOn);
        });
      } catch (e) {
        debugPrint("enableSpeakerphone error: $e");
      }
    }
  }

  Future<void> switchCamera() async {
    final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    if (!isMobile) return;
    if (_localStream != null) {
      final videoTrack = _localStream!.getVideoTracks().firstOrNull;
      if (videoTrack != null) {
        try {
          await Helper.switchCamera(videoTrack);
          _isFrontCamera = !_isFrontCamera;
          _callSessionController.add(_activeCall);
        } catch (e) {
          debugPrint("switchCamera error: $e");
        }
      }
    }
  }

  void dispose() {
    _signalSubscription?.cancel();
    _incomingCallController.close();
    _callSessionController.close();
    cleanUp();
  }
}

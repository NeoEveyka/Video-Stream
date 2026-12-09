import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../models/call_session_model.dart';
import '../models/user_model.dart';
import 'go_relay_service.dart';

/// Direct Call Network Connection & Audio/Video Quality
enum DirectCallQuality {
  excellent,
  good,
  fair,
  poor,
}

/// Direct 1-to-1 WebRTC Call Service powered by Go Server WebSocket Signaling
/// Zero Firebase dependencies!
class DirectCallService {
  final GoRelayService _relay = GoRelayService.instance;

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  MediaStream? _remoteStream;

  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();
  RTCVideoRenderer get localRenderer => _localRenderer;
  RTCVideoRenderer get remoteRenderer => _remoteRenderer;
  bool _isRenderersInitialized = false;
  bool _isInitializingMedia = false;

  bool _isAudioMuted = false;
  bool _isVideoOff = false;
  bool _isSpeakerOn = true;
  bool _isConnected = false;
  bool _isRemoteAudioMuted = false;
  bool _isRemoteVideoOff = false;
  bool _isFrontCamera = true;

  // 🎨 Real-Time Video Filters, Beauty & Background Blur Sync
  int _localFilterIndex = 0;
  bool _localIsBlurOn = false;
  bool _localIsBeautyOn = false;
  int _remoteFilterIndex = 0;
  bool _remoteIsBlurOn = false;
  bool _remoteIsBeautyOn = false;

  bool get isAudioMuted => _isAudioMuted;
  bool get isVideoOff => _isVideoOff;
  bool get isSpeakerOn => _isSpeakerOn;
  bool get isConnected => _isConnected;
  bool get isRemoteAudioMuted => _isRemoteAudioMuted;
  bool get isRemoteVideoOff => _isRemoteVideoOff;
  bool get isFrontCamera => _isFrontCamera;

  int get localFilterIndex => _localFilterIndex;
  bool get localIsBlurOn => _localIsBlurOn;
  bool get localIsBeautyOn => _localIsBeautyOn;
  int get remoteFilterIndex => _remoteFilterIndex;
  bool get remoteIsBlurOn => _remoteIsBlurOn;
  bool get remoteIsBeautyOn => _remoteIsBeautyOn;

  // 📊 Live Connection Quality & Diagnostics
  DirectCallQuality _callQuality = DirectCallQuality.excellent;
  DirectCallQuality get callQuality => _callQuality;
  int _roundTripTimeMs = 0;
  int get roundTripTimeMs => _roundTripTimeMs;
  double _packetLossPercentage = 0.0;
  double get packetLossPercentage => _packetLossPercentage;
  Timer? _statsTimer;
  final _callQualityController = StreamController<DirectCallQuality>.broadcast();
  Stream<DirectCallQuality> get callQualityStream => _callQualityController.stream;

  final List<RTCIceCandidate> _queuedCandidates = [];
  bool _hasRemoteDescription = false;
  String? _pendingOfferSDP;

  final _incomingCallController = StreamController<CallSessionModel?>.broadcast();
  final _callSessionController = StreamController<CallSessionModel?>.broadcast();
  StreamSubscription? _signalSubscription;

  CallSessionModel? _activeCall;
  CallSessionModel? get activeCall => _activeCall;
  String? _currentRemoteUserId;
  String? _callEndReason;
  String? get callEndReason => _callEndReason;
  Timer? _ringingTimeoutTimer;

  // Google STUN + Cloudflare STUN + Metered TURN Servers
  final Map<String, dynamic> _iceServers = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
      {'urls': 'stun:stun2.l.google.com:19302'},
      {'urls': 'stun:stun3.l.google.com:19302'},
      {'urls': 'stun:stun4.l.google.com:19302'},
      {'urls': 'stun:stun.cloudflare.com:3478'},
      {
        'urls': [
          'turn:openrelay.metered.ca:80',
          'turn:openrelay.metered.ca:443',
          'turn:openrelay.metered.ca:443?transport=tcp',
        ],
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
    ],
    'iceCandidatePoolSize': 10,
    'sdpSemantics': 'unified-plan',
  };

  /// Optimizes WebRTC Session Description Protocol (SDP) for:
  /// 1. Crystal-clear 48kHz HD Studio Opus Audio (128kbps CBR, Stereo, Forward Error Correction)
  /// 2. Razor-sharp 720p/1080p HD Video Bitrate (3.5 Mbps bandwidth) compliant with RFC 4566
  String _optimizeSdp(String sdp, {bool isVideo = false}) {
    if (sdp.isEmpty) return sdp;
    try {
      var modifiedSdp = sdp;
      final lineBreak = modifiedSdp.contains('\r\n') ? '\r\n' : '\n';

      // 1. Optimize Opus Audio for HD Studio Quality (128kbps CBR, Stereo, 48kHz, In-Band FEC)
      modifiedSdp = modifiedSdp.replaceAllMapped(
        RegExp(r'(a=fmtp:(\d+)\s+.*opus.*)', caseSensitive: false),
        (match) {
          final line = match.group(0)!;
          if (!line.contains('maxaveragebitrate')) {
            return '$line;minptime=10;useinbandfec=1;maxaveragebitrate=128000;stereo=1;sprop-stereo=1;cbr=1;maxplaybackrate=48000';
          }
          return line;
        },
      );

      // If fmtp wasn't matched above, format by rtpmap
      final opusMatch = RegExp(r'a=rtpmap:(\d+)\s+opus/48000/2', caseSensitive: false).firstMatch(modifiedSdp);
      if (opusMatch != null) {
        final pt = opusMatch.group(1)!;
        final fmtpPattern = RegExp('a=fmtp:$pt\\s+(.*)');
        if (fmtpPattern.hasMatch(modifiedSdp)) {
          modifiedSdp = modifiedSdp.replaceAllMapped(fmtpPattern, (m) {
            final existing = m.group(1) ?? '';
            if (!existing.contains('maxaveragebitrate')) {
              return 'a=fmtp:$pt $existing;minptime=10;useinbandfec=1;maxaveragebitrate=128000;stereo=1;sprop-stereo=1;cbr=1;maxplaybackrate=48000';
            }
            return m.group(0)!;
          });
        } else {
          modifiedSdp = modifiedSdp.replaceFirst(
            opusMatch.group(0)!,
            '${opusMatch.group(0)!}${lineBreak}a=fmtp:$pt minptime=10;useinbandfec=1;maxaveragebitrate=128000;stereo=1;sprop-stereo=1;cbr=1;maxplaybackrate=48000',
          );
        }
      }

      // 2. Optimize Video Bandwidth for 720p/1080p HD (3.5 Mbps)
      // Standard RFC 4566: b=AS:<bandwidth-in-kbps>
      if (isVideo && modifiedSdp.contains('m=video') && !modifiedSdp.contains('b=AS:')) {
        final videoSectionMatch = RegExp(r'(m=video[\s\S]*?)(?=m=|\z)').firstMatch(modifiedSdp);
        if (videoSectionMatch != null) {
          final originalSection = videoSectionMatch.group(0)!;
          String updatedSection;
          final cLineMatch = RegExp(r'(c=IN[^\r\n]*\r?\n)').firstMatch(originalSection);
          if (cLineMatch != null) {
            final cLine = cLineMatch.group(0)!;
            final ending = cLine.contains('\r\n') ? '\r\n' : '\n';
            updatedSection = originalSection.replaceFirst(
              cLine,
              '$cLine' 'b=AS:3500$ending',
            );
          } else {
            final mLineMatch = RegExp(r'(m=video[^\r\n]*\r?\n)').firstMatch(originalSection);
            if (mLineMatch != null) {
              final mLine = mLineMatch.group(0)!;
              final ending = mLine.contains('\r\n') ? '\r\n' : '\n';
              updatedSection = originalSection.replaceFirst(
                mLine,
                '$mLine' 'b=AS:3500$ending',
              );
            } else {
              updatedSection = originalSection;
            }
          }
          modifiedSdp = modifiedSdp.replaceFirst(originalSection, updatedSection);
        }
      }

      return modifiedSdp;
    } catch (e) {
      debugPrint("⚠️ _optimizeSdp error, using original SDP: $e");
      return sdp;
    }
  }

  /// Direct hardware encoder bitrate tuning for crystal-clear HD video quality
  Future<void> _applySenderBitrate(RTCPeerConnection? pc) async {
    if (pc == null) return;
    try {
      final senders = await pc.getSenders();
      for (final sender in senders) {
        if (sender.track?.kind == 'video') {
          final params = sender.parameters;
          if (params.encodings != null && params.encodings!.isNotEmpty) {
            for (final encoding in params.encodings!) {
              encoding.maxBitrate = 3500000; // 3.5 Mbps HD bitrate
              encoding.minBitrate = 500000;  // 500 kbps floor
              encoding.maxFramerate = 30;
            }
            await sender.setParameters(params);
          }
        }
      }
    } catch (e) {
      debugPrint("DirectCallService _applySenderBitrate note: $e");
    }
  }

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

                final answer = await _peerConnection!.createAnswer({});
                final optSdp = _optimizeSdp(answer.sdp ?? '', isVideo: _activeCall!.callType == DirectCallType.video || !_isVideoOff);
                final optAnswer = RTCSessionDescription(optSdp, answer.type);
                RTCSessionDescription localAnswer = optAnswer;
                try {
                  await _peerConnection!.setLocalDescription(optAnswer);
                } catch (e) {
                  await _peerConnection!.setLocalDescription(answer);
                  localAnswer = answer;
                }

                final targetUser = senderId.isNotEmpty ? senderId : callerId;
                _relay.sendCallSignal('call_answer', {
                  'callId': _activeCall!.callId,
                  'sdp': localAnswer.sdp,
                  'sdpType': localAnswer.type,
                }, targetId: targetUser);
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

          case 'call_request_offer':
          case 'call_ringing':
            debugPrint("📞 DirectCallService: caller received $event for callId: ${payload['callId']}");
            if (_activeCall != null && _activeCall!.status != DirectCallStatus.connected) {
              _activeCall = _activeCall!.copyWith(status: DirectCallStatus.ringing);
              _callSessionController.add(_activeCall);

              // Re-transmit offer immediately if callee just connected/woke up from background
              if (_peerConnection != null) {
                try {
                  final localDesc = await _peerConnection!.getLocalDescription();
                  final target = senderId.isNotEmpty ? senderId : _currentRemoteUserId;
                  if (localDesc != null && target != null) {
                    _relay.sendCallSignal('call_offer', {
                      'callId': _activeCall!.callId,
                      'callType': _activeCall!.callType.name,
                      'callerId': _activeCall!.callerId,
                      'callerName': _activeCall!.callerName,
                      'callerPhoto': _activeCall!.callerPhoto,
                      'calleeId': target,
                      'sdp': localDesc.sdp,
                      'sdpType': localDesc.type,
                    }, targetId: target);
                  }
                } catch (reErr) {
                  debugPrint("Auto re-offer error: $reErr");
                }
              }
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
            final candidateStr = candMap != null
                ? candMap['candidate']?.toString()
                : (candRaw is String ? candRaw : payload['sdp']?.toString());
            final sdpMid = candMap != null
                ? candMap['sdpMid']?.toString()
                : payload['sdpMid']?.toString();
            final mLineRaw = candMap != null
                ? candMap['sdpMLineIndex']
                : payload['sdpMLineIndex'];
            final sdpMLineIndex = mLineRaw is num ? mLineRaw.toInt() : int.tryParse(mLineRaw?.toString() ?? '');

            if (candidateStr != null && candidateStr.isNotEmpty) {
              final candidate = RTCIceCandidate(
                candidateStr,
                sdpMid,
                sdpMLineIndex,
              );
              _addOrQueueCandidate(candidate);
            }
            break;

          case 'call_reject':
            final reason = payload['reason']?.toString() ?? 'declined';
            // If the server signals 'user_offline', DO NOT decline/cut the call!
            // We dispatched an FCM Push notification to wake the user's phone.
            // Stay in ringing state until 45s timer completes or user explicitly declines.
            if (reason == 'user_offline') {
              debugPrint("📞 Server reported user_offline, but push was dispatched. Continuing to ring...");
              break;
            }
            _ringingTimeoutTimer?.cancel();
            _callEndReason = 'Call declined';
            _activeCall = _activeCall?.copyWith(status: DirectCallStatus.declined);
            _callSessionController.add(_activeCall);
            _incomingCallController.add(null);
            await stopLocalMedia();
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
              if (payload.containsKey('filterIndex')) {
                _remoteFilterIndex = int.tryParse(payload['filterIndex'].toString()) ?? 0;
              }
              if (payload.containsKey('isBlurOn')) {
                _remoteIsBlurOn = payload['isBlurOn'] == true;
              }
              if (payload.containsKey('isBeautyOn')) {
                _remoteIsBeautyOn = payload['isBeautyOn'] == true;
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
            await stopLocalMedia();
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
  Stream<CallSessionModel?> streamCallSession(String callId) async* {
    if (_activeCall != null && _activeCall!.callId == callId) {
      yield _activeCall;
    }
    yield* _callSessionController.stream;
  }

  /// Initialize video renderers safely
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

  void _startStatsMonitoring() {
    _statsTimer?.cancel();
    _statsTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      if (_peerConnection == null || !_isConnected) return;
      try {
        final reports = await _peerConnection!.getStats();
        int? rtt;
        double? loss;
        for (final report in reports) {
          if (report.type == 'candidate-pair' && report.values['state'] == 'succeeded') {
            final currentRtt = report.values['currentRoundTripTime'];
            if (currentRtt != null) {
              final rttVal = (double.tryParse(currentRtt.toString()) ?? 0.0) * 1000;
              rtt = rttVal.toInt();
            }
          }
          if (report.type == 'inbound-rtp' && report.values['kind'] == 'video') {
            final packetsLost = double.tryParse(report.values['packetsLost']?.toString() ?? '0') ?? 0;
            final packetsReceived = double.tryParse(report.values['packetsReceived']?.toString() ?? '0') ?? 0;
            if (packetsReceived > 0) {
              loss = (packetsLost / (packetsReceived + packetsLost)) * 100;
            }
          }
        }
        if (rtt != null) _roundTripTimeMs = rtt;
        if (loss != null) _packetLossPercentage = loss;

        DirectCallQuality quality = DirectCallQuality.excellent;
        if (_roundTripTimeMs > 280 || _packetLossPercentage > 8.0) {
          quality = DirectCallQuality.poor;
        } else if (_roundTripTimeMs > 160 || _packetLossPercentage > 4.0) {
          quality = DirectCallQuality.fair;
        } else if (_roundTripTimeMs > 80 || _packetLossPercentage > 1.5) {
          quality = DirectCallQuality.good;
        } else {
          quality = DirectCallQuality.excellent;
        }

        if (_callQuality != quality) {
          _callQuality = quality;
          _callQualityController.add(quality);
        }
      } catch (_) {}
    });
  }

  void _stopStatsMonitoring() {
    _statsTimer?.cancel();
    _statsTimer = null;
  }

  /// Initialize local audio and video media stream safely (Phone & PC Desktop Compatible)
  Future<void> initMedia({bool video = true, bool audio = true}) async {
    if (_localStream != null) return;
    if (_isInitializingMedia) return;
    _isInitializingMedia = true;

    await initRenderers();
    final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    final isWindows = !kIsWeb && Platform.isWindows;

    if (isMobile) {
      try {
        if (audio) {
          final s = await Permission.microphone.request();
          debugPrint("🎤 Mic permission status: $s");
        }
        if (video) {
          final s = await Permission.camera.request();
          debugPrint("📷 Camera permission status: $s");
        }
      } catch (e) {
        debugPrint("DirectCallService permission request error: $e");
      }
    }

    try {
      // 1. Hardware device discovery probe (Windows PC only)
      // Mobile phones ALWAYS have camera and microphone hardware; never mark them false via enumerateDevices!
      bool hasCam = true;
      bool hasMic = true;
      if (!isMobile) {
        try {
          final devices = await navigator.mediaDevices.enumerateDevices();
          if (devices.isNotEmpty && devices.any((d) => d.kind != null && d.kind!.isNotEmpty)) {
            final videoDevs = devices.where((d) => d.kind == 'videoinput').toList();
            final audioDevs = devices.where((d) => d.kind == 'audioinput').toList();
            hasCam = videoDevs.isNotEmpty;
            hasMic = audioDevs.isNotEmpty;
          }
        } catch (devErr) {
          debugPrint("enumerateDevices note: $devErr");
        }
      }

      final wantVideo = video && hasCam;
      final wantAudio = audio && hasMic;

      if (!wantVideo && !wantAudio) {
        _localRenderer.srcObject = null;
        _isAudioMuted = true;
        _isVideoOff = true;
        return;
      }

      // 2. Clear, universally supported constraints for Android / iOS / Desktop
      final Map<String, dynamic> mediaConstraints = {
        'audio': wantAudio
            ? {
                'echoCancellation': true,
                'noiseSuppression': true,
                'autoGainControl': true,
              }
            : false,
        'video': wantVideo
            ? (isMobile
                ? {
                    'facingMode': _isFrontCamera ? 'user' : 'environment',
                    'width': {'ideal': 1280},
                    'height': {'ideal': 720},
                    'frameRate': {'ideal': 30},
                  }
                : isWindows
                    ? {
                        'mandatory': {
                          'minWidth': '640',
                          'minHeight': '480',
                          'maxWidth': '1920',
                          'maxHeight': '1080',
                          'minFrameRate': '15',
                          'maxFrameRate': '30',
                        },
                        'optional': [],
                      }
                    : {
                        'width': {'ideal': 1280},
                        'height': {'ideal': 720},
                        'frameRate': {'ideal': 30},
                      })
            : false,
      };

      try {
        _localStream = await navigator.mediaDevices.getUserMedia(mediaConstraints);
        if (_localStream != null && _localStream!.getAudioTracks().isNotEmpty) {
          _localStream!.getAudioTracks()[0].enabled = true;
          _isAudioMuted = false;
        } else {
          _isAudioMuted = !wantAudio;
        }
        final hasWorkingVideo = _localStream != null && _localStream!.getVideoTracks().isNotEmpty;
        _isVideoOff = wantVideo ? !hasWorkingVideo : true;
        if (!_isVideoOff && _localStream != null) {
          _localRenderer.srcObject = _localStream;
        }
        debugPrint("✅ DirectCallService HD getUserMedia success: video=$hasWorkingVideo, audio=${_localStream?.getAudioTracks().isNotEmpty}");
        return;
      } catch (primaryErr) {
        debugPrint("DirectCallService primary HD getUserMedia failed: $primaryErr, attempting fallback...");

        // 3. Fallback: Standard audio + video constraints
        if (wantVideo) {
          try {
            _localStream = await navigator.mediaDevices.getUserMedia({
              'audio': wantAudio
                  ? {
                      'echoCancellation': true,
                      'noiseSuppression': true,
                      'autoGainControl': true,
                    }
                  : false,
              'video': isMobile
                  ? {
                      'facingMode': _isFrontCamera ? 'user' : 'environment',
                      'width': {'ideal': 640},
                      'height': {'ideal': 480},
                      'frameRate': {'ideal': 30},
                    }
                  : true,
            });
            if (_localStream != null) {
              if (_localStream!.getAudioTracks().isNotEmpty) {
                _localStream!.getAudioTracks()[0].enabled = true;
                _isAudioMuted = false;
              } else {
                _isAudioMuted = !wantAudio;
              }
              final hasWorkingVideo = _localStream!.getVideoTracks().isNotEmpty;
              _isVideoOff = !hasWorkingVideo;
              if (!_isVideoOff) {
                _localRenderer.srcObject = _localStream;
              }
              debugPrint("✅ DirectCallService 480p fallback success: video=$hasWorkingVideo");
              return;
            }
          } catch (fbErr1) {
            debugPrint("Fallback 1 video failed: $fbErr1. Attempting unconstrained video grab...");
            try {
              _localStream = await navigator.mediaDevices.getUserMedia({
                'audio': wantAudio,
                'video': isMobile ? {'facingMode': _isFrontCamera ? 'user' : 'environment'} : true,
              });
              if (_localStream != null) {
                if (_localStream!.getAudioTracks().isNotEmpty) {
                  _localStream!.getAudioTracks()[0].enabled = true;
                  _isAudioMuted = false;
                } else {
                  _isAudioMuted = !wantAudio;
                }
                final hasWorkingVideo = _localStream!.getVideoTracks().isNotEmpty;
                _isVideoOff = !hasWorkingVideo;
                if (!_isVideoOff) {
                  _localRenderer.srcObject = _localStream;
                }
                debugPrint("✅ DirectCallService unconstrained video success: video=$hasWorkingVideo");
                return;
              }
            } catch (fbErrSimple) {
              debugPrint("Unconstrained video fallback failed: $fbErrSimple. Falling back to audio-only...");
            }
          }
        }

        // 4. Fallback 2: Audio Only
        if (wantAudio) {
          try {
            _localStream = await navigator.mediaDevices.getUserMedia({
              'audio': true,
              'video': false,
            });
            if (_localStream != null && _localStream!.getAudioTracks().isNotEmpty) {
              _localStream!.getAudioTracks()[0].enabled = true;
            }
            _isAudioMuted = false;
            _isVideoOff = true;
            return;
          } catch (fbErr2) {
            debugPrint("Audio-only fallback failed: $fbErr2");
          }
        }

        // 5. Receive-only mode
        _localStream = null;
        _localRenderer.srcObject = null;
        _isAudioMuted = true;
        _isVideoOff = true;
      }
    } finally {
      _isInitializingMedia = false;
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
    // 🛡️ Clean up any lingering prior session to ensure fresh WebRTC stack
    await cleanUp();

    final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    _callEndReason = null;
    _hasRemoteDescription = false;
    _queuedCandidates.clear();
    _currentRemoteUserId = targetUserId;
    _isAudioMuted = false;
    _isVideoOff = (callType == DirectCallType.audio);
    _isRemoteAudioMuted = false;
    _isRemoteVideoOff = (callType == DirectCallType.audio);
    _isFrontCamera = true;

    final callId = "call_${caller.uid}_${DateTime.now().millisecondsSinceEpoch}";

    if (_peerConnection != null) {
      try {
        await _peerConnection?.close();
        await _peerConnection?.dispose();
      } catch (_) {}
      _peerConnection = null;
    }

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
      debugPrint("🎬 DirectCallService caller onTrack: kind=${event.track.kind}, streams=${event.streams.length}");
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams[0];
      } else if (event.track.kind != null) {
        _remoteStream ??= await createLocalMediaStream('remote_stream_${caller.uid}');
        _remoteStream!.addTrack(event.track);
      }
      if (event.track.kind == 'audio') {
        _isRemoteAudioMuted = false;
        try {
          event.track.enabled = true;
          if (isMobile) {
            event.track.enableSpeakerphone(_isSpeakerOn);
            Helper.setSpeakerphoneOn(_isSpeakerOn);
          }
        } catch (e) {
          debugPrint("caller audio enable error: $e");
        }
      } else if (event.track.kind == 'video') {
        _isRemoteVideoOff = false;
        try {
          event.track.enabled = true;
        } catch (_) {}
        if (remoteRenderer.srcObject != _remoteStream) {
          remoteRenderer.srcObject = _remoteStream;
        }
      } else if (remoteRenderer.srcObject == null && _remoteStream != null) {
        remoteRenderer.srcObject = _remoteStream;
      }

      _remoteStream?.onAddTrack = (track) {
        if (track.kind == 'video') {
          _isRemoteVideoOff = false;
          if (remoteRenderer.srcObject != _remoteStream) {
            remoteRenderer.srcObject = _remoteStream;
          }
          _callSessionController.add(_activeCall);
          onConnectionChange?.call(true);
        } else if (track.kind == 'audio') {
          _isRemoteAudioMuted = false;
          if (isMobile) {
            try {
              track.enableSpeakerphone(_isSpeakerOn);
              Helper.setSpeakerphoneOn(_isSpeakerOn);
            } catch (_) {}
          }
        }
      };

      _isConnected = true;
      _startStatsMonitoring();
      _ringingTimeoutTimer?.cancel();
      _activeCall = _activeCall?.copyWith(status: DirectCallStatus.connected);
      _callSessionController.add(_activeCall);
      _syncMediaState();
      onConnectionChange?.call(true);
    };

    _peerConnection!.onAddStream = (MediaStream stream) {
      debugPrint("🎬 DirectCallService caller onAddStream: videoTracks=${stream.getVideoTracks().length}, audioTracks=${stream.getAudioTracks().length}");
      _remoteStream = stream;
      if (stream.getVideoTracks().isNotEmpty) {
        _isRemoteVideoOff = false;
      }
      if (remoteRenderer.srcObject != stream) {
        remoteRenderer.srcObject = stream;
      }
      stream.onAddTrack = (track) {
        if (track.kind == 'video') {
          _isRemoteVideoOff = false;
          if (remoteRenderer.srcObject != stream) {
            remoteRenderer.srcObject = stream;
          }
          _callSessionController.add(_activeCall);
          onConnectionChange?.call(true);
        }
      };
      _isConnected = true;
      _startStatsMonitoring();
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
        _startStatsMonitoring();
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
      if (!kIsWeb && Platform.isWindows) {
        // Windows FIX: use addTransceiver(track:) instead of addStream/addTrack.
        //
        // Root cause of "Lost connection to device" crash:
        //   addStream → legacy AddTrack compatibility path → createOffer (Unified Plan)
        //   restructures transceivers internally → creates a NEW VideoRtpTrack wrapper
        //   with VideoSinkAdapter #2, while addStream's internal AddTrack already created
        //   VideoSinkAdapter #1 on the same RTCVideoSourceImpl. When the OLD wrapper is
        //   released during restructuring, the source refcount drops to 0 → dtor → crash.
        //
        // addTransceiver(track:) creates the Unified Plan transceiver DIRECTLY with the
        // track attached. createOffer then iterates existing transceivers and reuses them
        // — no new VideoSinkAdapters are created. Refcount stays at 1 (RtpSender) until
        // we assign srcObject after setLocalDescription, making it 2 — always stable.
        for (final track in _localStream!.getTracks()) {
          try {
            await _peerConnection!.addTransceiver(
              track: track,
              kind: track.kind == 'video'
                  ? RTCRtpMediaType.RTCRtpMediaTypeVideo
                  : RTCRtpMediaType.RTCRtpMediaTypeAudio,
              init: RTCRtpTransceiverInit(
                direction: TransceiverDirection.SendRecv,
                streams: [_localStream!],
              ),
            );
          } catch (transErr) {
            try {
              await _peerConnection!.addTrack(track, _localStream!);
            } catch (trackErr) {
              debugPrint('DirectCallService addTrack fallback note: $trackErr');
            }
          }
        }
      } else {
        for (var track in _localStream!.getTracks()) {
          try {
            await _peerConnection!.addTrack(track, _localStream!);
          } catch (trackErr) {
            debugPrint("DirectCallService addTrack note: $trackErr");
          }
        }
      }
    }

    // createOffer() derives m-lines from transceivers (addTransceiver) or added tracks.
    final offer = await _peerConnection!.createOffer({});
    final optimizedSdp = _optimizeSdp(offer.sdp ?? '', isVideo: callType == DirectCallType.video);
    final optimizedOffer = RTCSessionDescription(optimizedSdp, offer.type);
    RTCSessionDescription localOfferToTransmit = optimizedOffer;
    try {
      await _peerConnection!.setLocalDescription(optimizedOffer);
    } catch (sdpErr) {
      debugPrint("DirectCallService setLocalDescription with optimized SDP failed: $sdpErr. Retrying with original offer...");
      await _peerConnection!.setLocalDescription(offer);
      localOfferToTransmit = offer;
    }
    await _applySenderBitrate(_peerConnection);

    // Auto-enable speakerphone on mobile for video calls (loud & crisp)
    if (isMobile && callType == DirectCallType.video) {
      _isSpeakerOn = true;
      try {
        Helper.setSpeakerphoneOn(true);
      } catch (_) {}
    } else if (isMobile && callType == DirectCallType.audio) {
      _isSpeakerOn = false;
      try {
        Helper.setSpeakerphoneOn(false);
      } catch (_) {}
    }

    // ✅ Safe to attach renderer NOW — source refcount is 1 (RtpSender) + 1 (renderer) = 2
    if (!_isVideoOff && _localStream != null) {
      _localRenderer.srcObject = _localStream;
    }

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
    try {
      unawaited(WakelockPlus.enable().catchError((_) {}));
    } catch (_) {}

    // Transmit offer over Go WebSocket
    _relay.sendCallSignal('call_offer', {
      'callId': callId,
      'callType': callType.name,
      'callerId': caller.uid,
      'callerName': caller.displayName,
      'callerPhoto': caller.photoUrl,
      'calleeId': targetUserId,
      'sdp': localOfferToTransmit.sdp,
      'sdpType': localOfferToTransmit.type,
    }, targetId: targetUserId);

    // Auto-timeout after 45s if no answer
    _ringingTimeoutTimer?.cancel();
    _ringingTimeoutTimer = Timer(const Duration(seconds: 45), () {
      if (_activeCall != null && _activeCall!.status != DirectCallStatus.connected) {
        _callEndReason = "No answer";
        endCall(_activeCall?.callId, 'missed');
      }
    });

    return _activeCall ?? callSession;
  }

  /// Acknowledge ringing to caller
  void acknowledgeRinging(String callId, String callerId) {
    if (callerId.isNotEmpty) {
      _relay.sendCallSignal('call_ringing', {
        'callId': callId,
      }, targetId: callerId);
      debugPrint("📞 Sent call_ringing acknowledgment to $callerId for call $callId");
    }
  }

  /// Answer an Incoming Call (Callee)
  Future<void> answerCall({
    required String callId,
    required DirectCallType callType,
    String? callerId,
    Function(bool connected)? onConnectionChange,
  }) async {
    final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    _callEndReason = null;
    _hasRemoteDescription = false;
    _isAudioMuted = false;
    _isVideoOff = (callType == DirectCallType.audio);
    _isRemoteAudioMuted = false;
    _isRemoteVideoOff = (callType == DirectCallType.audio);
    _isFrontCamera = true;
    // NOTE: DO NOT clear _queuedCandidates here!
    // Candidates gathered while ringing are preserved and flushed after setRemoteDescription.
    if (callerId != null && callerId.isNotEmpty) {
      _currentRemoteUserId = callerId;
    }

    if (_peerConnection != null) {
      try {
        await _peerConnection?.close();
        await _peerConnection?.dispose();
      } catch (_) {}
      _peerConnection = null;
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
      debugPrint("🎬 DirectCallService callee onTrack: kind=${event.track.kind}, streams=${event.streams.length}");
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams[0];
      } else if (event.track.kind != null) {
        _remoteStream ??= await createLocalMediaStream('remote_stream_${callerId ?? "caller"}');
        _remoteStream!.addTrack(event.track);
      }
      if (event.track.kind == 'audio') {
        _isRemoteAudioMuted = false;
        try {
          event.track.enabled = true;
          if (isMobile) {
            event.track.enableSpeakerphone(_isSpeakerOn);
            Helper.setSpeakerphoneOn(_isSpeakerOn);
          }
        } catch (e) {
          debugPrint("callee audio enable error: $e");
        }
      } else if (event.track.kind == 'video') {
        _isRemoteVideoOff = false;
        try {
          event.track.enabled = true;
        } catch (_) {}
        if (remoteRenderer.srcObject != _remoteStream) {
          remoteRenderer.srcObject = _remoteStream;
        }
      } else if (remoteRenderer.srcObject == null && _remoteStream != null) {
        remoteRenderer.srcObject = _remoteStream;
      }

      _remoteStream?.onAddTrack = (track) {
        if (track.kind == 'video') {
          _isRemoteVideoOff = false;
          if (remoteRenderer.srcObject != _remoteStream) {
            remoteRenderer.srcObject = _remoteStream;
          }
          _callSessionController.add(_activeCall);
          onConnectionChange?.call(true);
        } else if (track.kind == 'audio') {
          _isRemoteAudioMuted = false;
          if (isMobile) {
            try {
              track.enableSpeakerphone(_isSpeakerOn);
              Helper.setSpeakerphoneOn(_isSpeakerOn);
            } catch (_) {}
          }
        }
      };

      _isConnected = true;
      _startStatsMonitoring();
      _activeCall = _activeCall?.copyWith(status: DirectCallStatus.connected);
      _callSessionController.add(_activeCall);
      _syncMediaState();
      onConnectionChange?.call(true);
    };

    _peerConnection!.onAddStream = (MediaStream stream) {
      debugPrint("🎬 DirectCallService callee onAddStream: videoTracks=${stream.getVideoTracks().length}, audioTracks=${stream.getAudioTracks().length}");
      _remoteStream = stream;
      if (stream.getVideoTracks().isNotEmpty) {
        _isRemoteVideoOff = false;
      }
      if (remoteRenderer.srcObject != stream) {
        remoteRenderer.srcObject = stream;
      }
      stream.onAddTrack = (track) {
        if (track.kind == 'video') {
          _isRemoteVideoOff = false;
          if (remoteRenderer.srcObject != stream) {
            remoteRenderer.srcObject = stream;
          }
          _callSessionController.add(_activeCall);
          onConnectionChange?.call(true);
        } else if (track.kind == 'audio') {
          _isRemoteAudioMuted = false;
          if (isMobile) {
            try {
              track.enableSpeakerphone(_isSpeakerOn);
              Helper.setSpeakerphoneOn(_isSpeakerOn);
            } catch (_) {}
          }
        }
      };
      _isConnected = true;
      _startStatsMonitoring();
      _activeCall = _activeCall?.copyWith(status: DirectCallStatus.connected);
      _callSessionController.add(_activeCall);
      onConnectionChange?.call(true);
    };

    _peerConnection!.onIceConnectionState = (RTCIceConnectionState state) {
      debugPrint("🧊 Callee ICE state: $state");
      if (state == RTCIceConnectionState.RTCIceConnectionStateConnected ||
          state == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
        _isConnected = true;
        _startStatsMonitoring();
        _activeCall = _activeCall?.copyWith(status: DirectCallStatus.connected);
        _callSessionController.add(_activeCall);
        onConnectionChange?.call(true);
      }
    };

    _peerConnection!.onConnectionState = (RTCPeerConnectionState state) {
      debugPrint("📡 Callee connection state: $state");
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _isConnected = true;
        _startStatsMonitoring();
        _activeCall = _activeCall?.copyWith(status: DirectCallStatus.connected);
        _callSessionController.add(_activeCall);
        onConnectionChange?.call(true);
      }
    };

    // 1. If offer SDP has not yet arrived over WebSocket (e.g. app launched from killed state via notification),
    // request the offer immediately from the caller and wait smoothly for up to 4 seconds.
    if (_pendingOfferSDP == null || _pendingOfferSDP!.isEmpty) {
      debugPrint("⏳ answerCall: waiting for offer SDP from caller ($callerId)...");
      final target = _currentRemoteUserId ?? callerId;
      if (target != null && target.isNotEmpty) {
        _relay.sendCallSignal('call_request_offer', {'callId': callId}, targetId: target);
        _relay.sendCallSignal('call_ringing', {'callId': callId}, targetId: target);
      }
      for (int i = 0; i < 40; i++) {
        if (_pendingOfferSDP != null && _pendingOfferSDP!.isNotEmpty) break;
        await Future.delayed(const Duration(milliseconds: 100));
      }
    }

    // 2. Set remote description with the offer SDP FIRST (Unified Plan: creates transceivers with matching mids)
    if (_pendingOfferSDP != null && _pendingOfferSDP!.isNotEmpty) {
      try {
        final offerDesc = RTCSessionDescription(_pendingOfferSDP!, 'offer');
        await _peerConnection!.setRemoteDescription(offerDesc);
        _hasRemoteDescription = true;
        await _flushQueuedCandidates();
      } catch (e) {
        debugPrint("answerCall setRemoteDescription error: $e");
        return;
      }
    } else {
      debugPrint("⚠️ WARNING: answerCall has no pending offer SDP!");
      return;
    }

    // 3. Attach local tracks to peer connection AFTER setRemoteDescription so they bind to the offer's transceivers
    if (_localStream != null) {
      for (final track in _localStream!.getTracks()) {
        try {
          await _peerConnection!.addTrack(track, _localStream!);
        } catch (trackErr) {
          debugPrint("DirectCallService answerCall addTrack note: $trackErr");
        }
      }
    }

    // 4. Create answer and optimize for HD video & studio Opus audio
    final answer = await _peerConnection!.createAnswer({});
    final optimizedSdp = _optimizeSdp(answer.sdp ?? '', isVideo: callType == DirectCallType.video);
    final optimizedAnswer = RTCSessionDescription(optimizedSdp, answer.type);
    RTCSessionDescription localAnswerToTransmit = optimizedAnswer;
    try {
      await _peerConnection!.setLocalDescription(optimizedAnswer);
    } catch (sdpErr) {
      debugPrint("DirectCallService answerCall setLocalDescription with optimized SDP failed: $sdpErr. Retrying with original answer...");
      await _peerConnection!.setLocalDescription(answer);
      localAnswerToTransmit = answer;
    }
    await _applySenderBitrate(_peerConnection);

    // Auto-enable speakerphone on mobile for video calls (loud & crisp)
    if (isMobile && callType == DirectCallType.video) {
      _isSpeakerOn = true;
      try {
        Helper.setSpeakerphoneOn(true);
      } catch (_) {}
    } else if (isMobile && callType == DirectCallType.audio) {
      _isSpeakerOn = false;
      try {
        Helper.setSpeakerphoneOn(false);
      } catch (_) {}
    }

    // ✅ Attach renderer immediately for instant local video feed
    if (!_isVideoOff && _localStream != null) {
      _localRenderer.srcObject = _localStream;
    }

    // 5. Transmit answer to caller over Go WebSocket
    if (_currentRemoteUserId != null) {
      _relay.sendCallSignal('call_answer', {
        'callId': callId,
        'sdp': localAnswerToTransmit.sdp,
        'sdpType': localAnswerToTransmit.type,
      }, targetId: _currentRemoteUserId!);
    }

    _activeCall = _activeCall?.copyWith(status: DirectCallStatus.connected);
    _callSessionController.add(_activeCall);
    _incomingCallController.add(null);
    _syncMediaState();
    try {
      unawaited(WakelockPlus.enable().catchError((_) {}));
    } catch (_) {}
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

  /// Immediately stops camera, microphone, and hardware capture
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
    } catch (e) {
      debugPrint("DirectCallService stopLocalMedia error: $e");
    }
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
    _isAudioMuted = false;
    _isVideoOff = false;
    _isInitializingMedia = false;
    try {
      await _peerConnection?.close();
      await _peerConnection?.dispose();
      _peerConnection = null;

      // Detach srcObject from renderers instead of disposing the renderers.
      // This keeps textures valid for all subsequent calls without re-init crashes.
      _localRenderer.srcObject = null;
      _remoteRenderer.srcObject = null;

      await stopLocalMedia();

      _remoteStream?.getTracks().forEach((track) {
        try {
          track.enabled = false;
          track.stop();
        } catch (_) {}
      });
      await _remoteStream?.dispose();
      _remoteStream = null;

      final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
      if (isMobile) {
        try {
          Helper.setSpeakerphoneOn(false);
        } catch (_) {}
      }

      _localFilterIndex = 0;
      _localIsBlurOn = false;
      _localIsBeautyOn = false;
      _remoteFilterIndex = 0;
      _remoteIsBlurOn = false;
      _remoteIsBeautyOn = false;

      _stopStatsMonitoring();
      try {
        await WakelockPlus.disable();
      } catch (_) {}

      await Future.microtask(() {});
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
        'filterIndex': _localFilterIndex,
        'isBlurOn': _localIsBlurOn,
        'isBeautyOn': _localIsBeautyOn,
      }, targetId: _currentRemoteUserId!);
    }
  }

  /// Synchronize Real-time Beauty, Blur, and Color Filters with Remote Peer
  void syncFilterState({
    int? filterIndex,
    bool? isBlurOn,
    bool? isBeautyOn,
  }) {
    if (filterIndex != null) _localFilterIndex = filterIndex;
    if (isBlurOn != null) _localIsBlurOn = isBlurOn;
    if (isBeautyOn != null) _localIsBeautyOn = isBeautyOn;
    _syncMediaState();
    _callSessionController.add(_activeCall);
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
                  'width': {'ideal': 1280},
                  'height': {'ideal': 720},
                  'frameRate': {'ideal': 30},
                }
              : isWindows
                  ? {
                      'mandatory': {
                        'minWidth': '640',
                        'minHeight': '480',
                        'maxWidth': '1920',
                        'maxHeight': '1080',
                        'minFrameRate': '15',
                        'maxFrameRate': '30',
                      },
                      'optional': [],
                    }
                  : true,
        };
        MediaStream newStream;
        try {
          newStream = await navigator.mediaDevices.getUserMedia(videoConstraints);
        } catch (_) {
          newStream = await navigator.mediaDevices.getUserMedia({'audio': false, 'video': true});
        }
        if (newStream.getVideoTracks().isNotEmpty) {
          final newTrack = newStream.getVideoTracks()[0];
          if (_localStream == null) {
            _localStream = newStream;
          } else {
            _localStream!.addTrack(newTrack);
          }
          if (_peerConnection != null) {
            await _peerConnection!.addTrack(newTrack, _localStream!);
            // Windows: wait BEFORE renegotiate() so Unified Plan transceiver setup
            // stabilises the native source refcount first.
            if (!kIsWeb && Platform.isWindows) {
              await Future.delayed(const Duration(milliseconds: 400));
            }
            await _renegotiate();
            if (!kIsWeb && Platform.isWindows) {
              await Future.delayed(const Duration(milliseconds: 200));
            }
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
      final offer = await _peerConnection!.createOffer({});
      final optimizedSdp = _optimizeSdp(offer.sdp ?? '', isVideo: true);
      final optimizedOffer = RTCSessionDescription(optimizedSdp, offer.type);
      RTCSessionDescription localOfferToTransmit = optimizedOffer;
      try {
        await _peerConnection!.setLocalDescription(optimizedOffer);
      } catch (sdpErr) {
        debugPrint("DirectCallService renegotiate setLocalDescription fallback to raw offer: $sdpErr");
        await _peerConnection!.setLocalDescription(offer);
        localOfferToTransmit = offer;
      }
      await _applySenderBitrate(_peerConnection);

      _relay.sendCallSignal('call_offer', {
        'callId': _activeCall!.callId,
        'callType': 'video',
        'callerId': _activeCall!.callerId,
        'callerName': _activeCall!.callerName,
        'callerPhoto': _activeCall!.callerPhoto,
        'calleeId': _activeCall!.receiverId,
        'sdp': localOfferToTransmit.sdp,
        'sdpType': localOfferToTransmit.type,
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
    // Cancel signal listener to prevent memory leaks after provider disposal.
    _signalSubscription?.cancel();
    _incomingCallController.close();
    _callSessionController.close();
    cleanUp();
  }
}

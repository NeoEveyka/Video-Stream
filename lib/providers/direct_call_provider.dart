import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/call_session_model.dart';
import '../models/user_model.dart';
import '../services/direct_call_service.dart';
import '../services/direct_chat_service.dart';
import '../services/app_notification_service.dart';
import '../services/cloudflare_db_service.dart';
import '../services/pip_service.dart';
import '../services/app_sound_service.dart';

class DirectCallProvider extends ChangeNotifier {
  final DirectCallService callService = DirectCallService();
  final Set<String> _recordedCallLogIds = {};

  UserModel? _currentUser;
  UserModel? get currentUser => _currentUser;
  CallSessionModel? _currentCall;
  CallSessionModel? get currentCall => _currentCall;

  CallSessionModel? _incomingCall;
  CallSessionModel? get incomingCall => _incomingCall;

  bool _isInCall = false;
  bool get isInCall => _isInCall;
  bool get isRinging =>
      _currentCall?.status == DirectCallStatus.ringing ||
      callService.activeCall?.status == DirectCallStatus.ringing;

  bool get isCalling =>
      !isConnected &&
      !isRinging &&
      (_currentCall?.status == DirectCallStatus.calling ||
          callService.activeCall?.status == DirectCallStatus.calling);

  String get callStatusText {
    if (isConnected) return formatDuration();
    if (isRinging) return "Ringing...";
    return "Calling...";
  }

  bool _isPipActive = false;
  bool get isPipActive => _isPipActive;
  void setPipActive(bool active) {
    _isPipActive = active;
    if (_isInCall && _currentCall?.callType == DirectCallType.video) {
      PipService.setPipEnabled(
        enabled: true,
        isPlaying: true,
        aspectRatio: 9 / 16,
        isCall: true,
      );
    }
    notifyListeners();
  }

  int _callDurationSeconds = 0;
  int get callDurationSeconds => _callDurationSeconds;

  Timer? _durationTimer;
  StreamSubscription? _incomingCallSubscription;
  StreamSubscription? _callSessionSubscription;
  Timer? _incomingVibrationTimer;

  void _startIncomingVibration() {
    _incomingVibrationTimer?.cancel();
    unawaited(AppSoundService.startRingtone());
    final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    if (!isMobile) return;

    try {
      HapticFeedback.vibrate();
    } catch (_) {}

    _incomingVibrationTimer = Timer.periodic(const Duration(milliseconds: 1400), (timer) {
      if (_incomingCall == null) {
        timer.cancel();
      } else {
        try {
          HapticFeedback.vibrate();
        } catch (_) {}
      }
    });
  }

  void _stopIncomingVibration() {
    _incomingVibrationTimer?.cancel();
    _incomingVibrationTimer = null;
    unawaited(AppSoundService.stopRingtone());
  }

  void reset() {
    _stopIncomingVibration();
    unawaited(AppSoundService.stopOutgoingCallSounds());
    _incomingCallSubscription?.cancel();
    _callSessionSubscription?.cancel();
    _qualitySubscription?.cancel();
    _durationTimer?.cancel();
    PipService.setPipEnabled(enabled: false, isPlaying: false);
    AppNotificationService.dismissIncomingCallNotification();
    AppNotificationService.dismissOngoingCallNotification();
    _currentCall = null;
    _incomingCall = null;
    _isInCall = false;
    _isPipActive = false;
    _callDurationSeconds = 0;
    notifyListeners();
  }

  bool get isAudioMuted => callService.isAudioMuted;
  bool get isVideoOff => callService.isVideoOff;
  bool get isSpeakerOn => callService.isSpeakerOn;
  bool get isConnected => callService.isConnected;
  bool get isRemoteAudioMuted => callService.isRemoteAudioMuted;
  bool get isRemoteVideoOff => callService.isRemoteVideoOff;
  bool get isFrontCamera => callService.isFrontCamera;
  String? get callEndReason => callService.callEndReason;

  // 🎨 Real-Time Video Filters, Beauty & Background Blur Sync
  int get localFilterIndex => callService.localFilterIndex;
  bool get localIsBlurOn => callService.localIsBlurOn;
  bool get localIsBeautyOn => callService.localIsBeautyOn;
  int get remoteFilterIndex => callService.remoteFilterIndex;
  bool get remoteIsBlurOn => callService.remoteIsBlurOn;
  bool get remoteIsBeautyOn => callService.remoteIsBeautyOn;

  void setFilterState({
    int? filterIndex,
    bool? isBlurOn,
    bool? isBeautyOn,
  }) {
    callService.syncFilterState(
      filterIndex: filterIndex,
      isBlurOn: isBlurOn,
      isBeautyOn: isBeautyOn,
    );
    notifyListeners();
  }

  // 📊 Live Call Quality & Network Diagnostics
  DirectCallQuality get callQuality => callService.callQuality;
  int get roundTripTimeMs => callService.roundTripTimeMs;
  double get packetLossPercentage => callService.packetLossPercentage;
  StreamSubscription? _qualitySubscription;

  /// Initialize Call Listener for Current User
  Future<void> init(UserModel user) async {
    _currentUser = user;
    _listenToIncomingCalls();
    _qualitySubscription?.cancel();
    _qualitySubscription = callService.callQualityStream.listen((_) {
      notifyListeners();
    });
  }

  void _listenToIncomingCalls() {
    if (_currentUser == null) return;
    _incomingCallSubscription?.cancel();
    _incomingCallSubscription = callService.streamIncomingCall(_currentUser!.uid).listen((call) {
      if (call != null && !_isInCall) {
        _incomingCall = call;
        // Only show Android system heads-up notification when app is running in background.
        // When app is in foreground, the in-app IncomingCallOverlayWidget provides the
        // on-screen banner and AppSoundService plays the ringtone without double alerts/sounds.
        if (!AppNotificationService.isAppActivelyInForeground) {
          AppNotificationService.showIncomingCallNotification(
            callId: call.callId,
            callerId: call.callerId,
            callerName: call.callerName,
            callerPhoto: call.callerPhoto,
            isVideo: call.callType == DirectCallType.video,
          );
        }
        _startIncomingVibration();
        notifyListeners();
        callService.acknowledgeRinging(call.callId, call.callerId);
      } else if (call == null && _incomingCall != null) {
        _stopIncomingVibration();
        _incomingCall = null;
        AppNotificationService.dismissIncomingCallNotification();
    AppNotificationService.dismissOngoingCallNotification();
        notifyListeners();
      }
    });
  }

  bool get isGuestUser =>
      _currentUser == null ||
      _currentUser!.uid.startsWith('guest_') ||
      _currentUser!.email == 'guest@linkstream.app';

  /// Start an Outgoing Audio or Video Call
  Future<CallSessionModel?> makeCall({
    required String receiverId,
    required String receiverName,
    String receiverPhoto = '',
    required DirectCallType callType,
  }) async {
    if (_currentUser == null || isGuestUser) return null;

    try {
      _currentCall = await callService.startCall(
        caller: _currentUser!,
        receiverId: receiverId,
        receiverName: receiverName,
        receiverPhoto: receiverPhoto,
        callType: callType,
        onConnectionChange: (connected) {
          notifyListeners();
        },
      );
      _isInCall = true;
      _isPipActive = false;
      _callDurationSeconds = 0;
      unawaited(AppSoundService.startOutgoingCallingSound());
      notifyListeners();

      // Dispatch Cloud Call Push Notification (Wakes receiver device if app is killed/closed)
      unawaited(CloudflareDbService.instance.sendCallPushNotification(
        targetUserId: receiverId,
        callerId: _currentUser!.uid,
        callerName: _currentUser!.displayName,
        callerPhoto: _currentUser!.photoUrl,
        callId: _currentCall!.callId,
        isVideo: callType == DirectCallType.video,
      ));

      if (callType == DirectCallType.video) {
        PipService.setPipEnabled(
          enabled: true,
          isPlaying: true,
          aspectRatio: 9 / 16,
          isCall: true,
        );
      }
      _listenToCallSession(_currentCall!.callId);
      return _currentCall;
    } catch (e) {
      debugPrint("makeCall error: $e");
      _isInCall = false;
      _isPipActive = false;
      _currentCall = null;
      notifyListeners();
      return null;
    }
  }

  /// Answer Incoming Call
  Future<void> answerCall(CallSessionModel call) async {
    _stopIncomingVibration();
    _currentCall = call.copyWith(status: DirectCallStatus.connected);
    _incomingCall = null;
    _isInCall = true;
    _isPipActive = false;
    _callDurationSeconds = 0;
    AppNotificationService.dismissIncomingCallNotification();
    AppNotificationService.dismissOngoingCallNotification();
    _listenToCallSession(call.callId);
    _startDurationTimer();
    notifyListeners();

    try {
      await callService.answerCall(
        callId: call.callId,
        callType: call.callType,
        callerId: call.callerId,
        onConnectionChange: (connected) {
          notifyListeners();
        },
      );
      if (call.callType == DirectCallType.video && _isInCall) {
        PipService.setPipEnabled(
          enabled: true,
          isPlaying: true,
          aspectRatio: 9 / 16,
          isCall: true,
        );
      }
    } catch (e) {
      debugPrint("answerCall error: $e");
    }
  }

  void _recordCallLog(CallSessionModel session) {
    if (_recordedCallLogIds.contains(session.callId)) return;
    _recordedCallLogIds.add(session.callId);

    final isVideo = session.callType == DirectCallType.video;
    final dur = _callDurationSeconds;

    String statusStr = 'ended';
    if (session.status == DirectCallStatus.missed) {
      statusStr = 'missed';
    } else if (session.status == DirectCallStatus.declined) {
      statusStr = 'declined';
    } else if (dur == 0) {
      statusStr = 'unanswered';
    }

    DirectChatService.instance.recordCallLog(
      callerId: session.callerId,
      callerName: session.callerName,
      callerPhoto: session.callerPhoto,
      receiverId: session.receiverId,
      receiverName: session.receiverName,
      receiverPhoto: session.receiverPhoto,
      isVideo: isVideo,
      callStatus: statusStr,
      durationSeconds: dur,
    );
  }

  /// Decline Incoming Call
  Future<void> declineIncomingCall() async {
    if (_incomingCall == null) return;
    _stopIncomingVibration();
    final call = _incomingCall!;
    final callId = call.callId;
    _incomingCall = null;
    AppNotificationService.dismissIncomingCallNotification();
    AppNotificationService.dismissOngoingCallNotification();
    _recordCallLog(call.copyWith(status: DirectCallStatus.declined));
    notifyListeners();
    await callService.declineCall(callId);
  }

  /// End Active Call
  Future<void> endCall([String? reason]) async {
    PipService.setPipEnabled(enabled: false, isPlaying: false);
    unawaited(AppSoundService.stopOutgoingCallSounds());
    unawaited(AppSoundService.stopRingtone());
    unawaited(AppSoundService.playCallEndSound());
    // 🛑 Immediately kill microphone and camera hardware so nothing runs in background
    await callService.stopLocalMedia();

    if (_currentCall != null) {
      _recordCallLog(_currentCall!);
    }
    _durationTimer?.cancel();
    _durationTimer = null;
    _callSessionSubscription?.cancel();
    _callSessionSubscription = null;
    AppNotificationService.dismissIncomingCallNotification();
    AppNotificationService.dismissOngoingCallNotification();

    final callId = _currentCall?.callId;
    final receiverId = _currentCall?.receiverId;
    final callerId = _currentCall?.callerId;
    final myUid = _currentUser?.uid;

    if (myUid != null && myUid == callerId && receiverId != null && callId != null && callId.isNotEmpty) {
      unawaited(CloudflareDbService.instance.sendCallEndPushNotification(
        targetUserId: receiverId,
        callId: callId,
      ));
    }

    _currentCall = null;
    _incomingCall = null;
    _isInCall = false;
    _isPipActive = false;
    _callDurationSeconds = 0;
    notifyListeners();

    if (callId != null && callId.isNotEmpty) {
      await callService.endCall(callId, reason);
    } else {
      await callService.cleanUp();
    }
  }

  void _listenToCallSession(String callId) {
    _callSessionSubscription?.cancel();
    _callSessionSubscription = callService.streamCallSession(callId).listen((session) {
      if (session == null) return;
      _currentCall = session;

      if (session.status == DirectCallStatus.ringing) {
        unawaited(AppSoundService.startOutgoingRingingSound());
      } else if (session.status == DirectCallStatus.calling) {
        unawaited(AppSoundService.startOutgoingCallingSound());
      } else if (session.status == DirectCallStatus.connected) {
        unawaited(AppSoundService.stopOutgoingCallSounds());
        final peerName = (_currentUser?.uid == session.callerId)
            ? session.receiverName
            : session.callerName;
        unawaited(AppNotificationService.showOngoingCallNotification(
          callId: session.callId,
          callerName: peerName,
          isVideo: session.callType == DirectCallType.video,
        ));
        if (session.callType == DirectCallType.video) {
          PipService.setPipEnabled(
            enabled: true,
            isPlaying: true,
            aspectRatio: 9 / 16,
            isCall: true,
          );
        }
        if (_durationTimer == null) {
          _startDurationTimer();
        }
      }

      if (session.status == DirectCallStatus.ended ||
          session.status == DirectCallStatus.declined ||
          session.status == DirectCallStatus.missed) {
        unawaited(AppSoundService.stopOutgoingCallSounds());
        unawaited(AppSoundService.playCallEndSound());
        PipService.setPipEnabled(enabled: false, isPlaying: false);
        _durationTimer?.cancel();
        _durationTimer = null;
        _recordCallLog(session);
        // 🛑 Kill microphone and camera capture IMMEDIATELY so nothing remains active in background!
        unawaited(callService.stopLocalMedia());
        notifyListeners();
        // Give 1.5s for user to see the end/offline/declined status before closing
        Future.delayed(const Duration(milliseconds: 1500), () {
          if (_currentCall?.callId == callId &&
              (_currentCall?.status == DirectCallStatus.ended ||
                  _currentCall?.status == DirectCallStatus.declined ||
                  _currentCall?.status == DirectCallStatus.missed)) {
            endCall();
          }
        });
        return;
      }
      notifyListeners();
    });
  }

  void _startDurationTimer() {
    _durationTimer?.cancel();
    _callDurationSeconds = 0;
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _callDurationSeconds++;
      notifyListeners();
    });
  }

  void toggleMute() {
    callService.toggleMute();
    notifyListeners();
  }

  Future<void> toggleCamera() async {
    await callService.toggleCamera();
    notifyListeners();
  }

  Future<void> switchCamera() async {
    try {
      await callService.switchCamera();
    } catch (e) {
      debugPrint("DirectCallProvider switchCamera error: $e");
    }
    notifyListeners();
  }

  void toggleSpeaker() {
    callService.toggleSpeaker();
    notifyListeners();
  }

  String formatDuration() {
    final minutes = (_callDurationSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_callDurationSeconds % 60).toString().padLeft(2, '0');
    return "$minutes:$seconds";
  }

  @override
  void dispose() {
    _stopIncomingVibration();
    _durationTimer?.cancel();
    _incomingCallSubscription?.cancel();
    _callSessionSubscription?.cancel();
    _qualitySubscription?.cancel();
    // disposeCall() is async — fire-and-forget is acceptable here since
    // Flutter's ChangeNotifier dispose runs synchronously on widget teardown.
    callService.disposeCall();
    super.dispose();
  }
}

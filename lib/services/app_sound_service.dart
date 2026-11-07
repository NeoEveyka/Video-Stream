import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// 🔊 Centralized Sound Service for App Audio Effects
/// - In-Chat Message Received: `material_notification.ogg` (30% volume reduced -> 0.70 volume)
/// - Incoming Call Ringtone: `phone_ring.mp3` (Looping)
/// - Outgoing Calling Tone: `outgoing_calling.mp3` (Connecting loop)
/// - Outgoing Ringback Tone: `outgoing_ringback.mp3` (Ringing loop)
/// - Call End Tone: `call_end.mp3`
/// - Notification Alert: `material_chat_pop.ogg`
class AppSoundService {
  AppSoundService._();

  static AudioPlayer? _ringtonePlayer;
  static AudioPlayer? _outgoingCallPlayer;
  static AudioPlayer? _chatSoundPlayer;
  static AudioPlayer? _notificationPlayer;

  /// 💬 Play In-Chat Message Received Sound
  /// Triggered when the user is actively inside the chat screen/conversation talking and a new message arrives.
  /// Volume is reduced by 30% (set to 0.70) as requested.
  static Future<void> playInChatMessageSound() async {
    try {
      _chatSoundPlayer ??= AudioPlayer()
        ..setPlayerMode(PlayerMode.lowLatency);
      // Reduce volume by 30% (0.70)
      await _chatSoundPlayer!.setVolume(0.70);
      await _chatSoundPlayer!.stop();
      await _chatSoundPlayer!.play(
        AssetSource('sounds/material_notification.ogg'),
        volume: 0.70,
      );
    } catch (e) {
      debugPrint("AppSoundService.playInChatMessageSound error: $e");
    }
  }

  /// 🔔 Play General Notification Alert Sound
  /// Uses `material_chat_pop.ogg`.
  static Future<void> playNotificationSound() async {
    try {
      _notificationPlayer ??= AudioPlayer()
        ..setPlayerMode(PlayerMode.lowLatency);
      await _notificationPlayer!.setVolume(1.0);
      await _notificationPlayer!.stop();
      await _notificationPlayer!.play(
        AssetSource('sounds/material_chat_pop.ogg'),
        volume: 1.0,
      );
    } catch (e) {
      debugPrint("AppSoundService.playNotificationSound error: $e");
    }
  }

  /// 📞 Start Looping Incoming Call Ringtone
  /// Uses `phone_ring.mp3` and loops continuously until answered or declined.
  static Future<void> startRingtone() async {
    try {
      if (_ringtonePlayer != null) {
        await _ringtonePlayer!.stop();
      } else {
        _ringtonePlayer = AudioPlayer();
      }
      await _ringtonePlayer!.setReleaseMode(ReleaseMode.loop);
      await _ringtonePlayer!.setVolume(1.0);
      await _ringtonePlayer!.play(
        AssetSource('sounds/phone_ring.mp3'),
        volume: 1.0,
      );
    } catch (e) {
      debugPrint("AppSoundService.startRingtone error: $e");
    }
  }

  /// ⏹️ Stop Incoming Call Ringtone
  static Future<void> stopRingtone() async {
    try {
      if (_ringtonePlayer != null) {
        await _ringtonePlayer!.stop();
      }
    } catch (e) {
      debugPrint("AppSoundService.stopRingtone error: $e");
    }
  }

  /// 📲 Start Outgoing "Calling..." Tone (Connecting pulse before remote device rings)
  static Future<void> startOutgoingCallingSound() async {
    try {
      _outgoingCallPlayer ??= AudioPlayer();
      await _outgoingCallPlayer!.stop();
      await _outgoingCallPlayer!.setReleaseMode(ReleaseMode.loop);
      await _outgoingCallPlayer!.setVolume(0.80);
      await _outgoingCallPlayer!.play(
        AssetSource('sounds/outgoing_calling.mp3'),
        volume: 0.80,
      );
    } catch (e) {
      debugPrint("AppSoundService.startOutgoingCallingSound error: $e");
    }
  }

  /// 📳 Start Outgoing "Ringing..." Sound (Remote phone is ringing - Ringback tone)
  static Future<void> startOutgoingRingingSound() async {
    try {
      _outgoingCallPlayer ??= AudioPlayer();
      await _outgoingCallPlayer!.stop();
      await _outgoingCallPlayer!.setReleaseMode(ReleaseMode.loop);
      await _outgoingCallPlayer!.setVolume(0.80);
      await _outgoingCallPlayer!.play(
        AssetSource('sounds/outgoing_ringback.mp3'),
        volume: 0.80,
      );
    } catch (e) {
      debugPrint("AppSoundService.startOutgoingRingingSound error: $e");
    }
  }

  /// ⏹️ Stop Any Outgoing Call Sounds (Calling / Ringing)
  static Future<void> stopOutgoingCallSounds() async {
    try {
      if (_outgoingCallPlayer != null) {
        await _outgoingCallPlayer!.stop();
      }
    } catch (e) {
      debugPrint("AppSoundService.stopOutgoingCallSounds error: $e");
    }
  }

  /// 🔴 Play Call End Beep
  static Future<void> playCallEndSound() async {
    try {
      final player = AudioPlayer()..setPlayerMode(PlayerMode.lowLatency);
      await player.play(
        AssetSource('sounds/call_end.mp3'),
        volume: 0.80,
      );
    } catch (e) {
      debugPrint("AppSoundService.playCallEndSound error: $e");
    }
  }

  /// 📤 Play Message Sent Sound (Crisp tactile feedback when sending chat message)
  static Future<void> playMessageSentSound({String? customSound}) async {
    try {
      final player = AudioPlayer()..setPlayerMode(PlayerMode.lowLatency);
      await player.setVolume(0.65);
      await player.play(
        AssetSource(customSound ?? 'sounds/message_sent_telegram.mp3'),
        volume: 0.65,
      );
    } catch (e) {
      debugPrint("AppSoundService.playMessageSentSound error: $e");
    }
  }
}

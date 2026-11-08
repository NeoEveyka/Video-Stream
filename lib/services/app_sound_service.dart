import 'dart:async';
import 'dart:io' show Platform;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 🔊 Centralized Sound Service for App Audio Effects
/// - In-Chat Message Received: `material_notification.ogg` (30% volume reduced -> 0.70 volume)
/// - Incoming Call Ringtone: `phone_ring.mp3` (Looping)
/// - Outgoing Calling Tone: `outgoing_calling.mp3` (Connecting loop)
/// - Outgoing Ringback Tone: `outgoing_ringback.mp3` (Ringing loop)
/// - Call End Tone: `call_end.mp3`
/// - Notification Alert: `material_chat_pop.ogg`
class AppSoundService {
  AppSoundService._();

  static const MethodChannel _nativeChannel =
      MethodChannel('video.play.in.link_saver/media_scanner');

  static AudioPlayer? _ringtonePlayer;
  static AudioPlayer? _outgoingCallPlayer;
  static bool _initialized = false;

  /// Configure AudioPlayer globally so it NEVER requests exclusive audio focus
  /// and NEVER interrupts or pauses background music (Spotify, YouTube, etc.)
  static void init() {
    if (_initialized) return;
    _initialized = true;
    try {
      AudioPlayer.global.setAudioContext(
        AudioContext(
          android: AudioContextAndroid(
            isSpeakerphoneOn: false,
            stayAwake: false,
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.assistanceSonification,
            audioFocus: AndroidAudioFocus.none,
          ),
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.ambient,
            options: const {
              AVAudioSessionOptions.mixWithOthers,
            },
          ),
        ),
      );
    } catch (_) {}
  }

  /// Plays short tactile sound effects via native Android SoundPool (USAGE_ASSISTANCE_SONIFICATION).
  /// This NEVER requests audio focus and NEVER pauses background music (Spotify, YouTube, etc.).
  static Future<void> _playNativeEffect(String assetPath, double volume) async {
    init();
    final fullAsset = assetPath.startsWith('assets/') ? assetPath : 'assets/$assetPath';
    if (!kIsWeb && Platform.isAndroid) {
      try {
        final success = await _nativeChannel.invokeMethod<bool>('playSoundEffect', {
          'asset': fullAsset,
          'volume': volume,
        });
        if (success == true) return;
      } catch (e) {
        debugPrint("Native playSoundEffect error, falling back: $e");
      }
    }
    // Fallback for iOS / Desktop / Web (guaranteed zero audio focus interruption)
    try {
      final subPath = fullAsset.replaceFirst('assets/', '');
      final player = AudioPlayer()..setPlayerMode(PlayerMode.lowLatency);
      await player.setAudioContext(
        AudioContext(
          android: AudioContextAndroid(
            isSpeakerphoneOn: false,
            stayAwake: false,
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.assistanceSonification,
            audioFocus: AndroidAudioFocus.none,
          ),
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.ambient,
            options: const {
              AVAudioSessionOptions.mixWithOthers,
            },
          ),
        ),
      );
      await player.play(
        AssetSource(subPath),
        volume: volume,
      );
    } catch (_) {}
  }

  /// 💬 Play In-Chat Message Received Sound
  /// Triggered when the user is actively inside the chat screen/conversation talking and a new message arrives.
  /// Volume is reduced by 30% (set to 0.70) as requested.
  static Future<void> playInChatMessageSound() async {
    await _playNativeEffect('sounds/material_notification.ogg', 0.70);
  }

  /// 🔔 Play General Notification Alert Sound
  /// Uses `material_chat_pop.ogg`.
  static Future<void> playNotificationSound() async {
    await _playNativeEffect('sounds/material_chat_pop.ogg', 0.85);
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
  /// Uses native SoundPool on Android with zero audio focus interference
  static Future<void> playMessageSentSound({String? customSound}) async {
    final asset = customSound ?? 'sounds/message_sent_telegram.mp3';
    await _playNativeEffect(asset, 0.65);
  }
}

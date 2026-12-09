import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PlaybackSettingsService {
  static const MethodChannel _platformChannel = MethodChannel('video.play.in.link_saver/media_scanner');
  static const String _keyBackgroundPlay = 'playback_background_play';
  static const String _keyShowMiniPlayer = 'playback_show_mini_player';
  static const String _keyAutoScrapeMp4 = 'playback_auto_scrape_mp4';
  static const String _keyHardwareAccel = 'playback_hardware_accel';
  static const String _keyAutoPlayNext = 'playback_auto_play_next';
  static const String _keyMuteOnStart = 'playback_mute_on_start';
  static const String _keyQuality = 'playback_quality';
  static const String _keyBufferSize = 'playback_buffer_size';
  static const String _keySmooth4kMode = 'playback_smooth_4k_mode';
  static const String _keyDefaultAudioLanguage = 'playback_default_audio_language';
  static const String _keyPreferredPlaybackSpeed = 'playback_preferred_speed';
  static const String _keyAmbientMode = 'playback_ambient_mode';

  // Privacy & Auto-Save Preferences
  static const String _keyAutoSavePlayedLinks = 'playback_auto_save_played_links';
  static const String _keyAutoSavePrivacyIsPublic = 'playback_auto_save_privacy_is_public';
  static const String _keyDefaultLinkIsPublic = 'playback_default_link_is_public';
  static const String _keyAllow18PlusContent = 'playback_allow_18_plus_content';
  static const String _keyFilterPublicFeed18Plus = 'playback_filter_public_feed_18_plus';
  static const String _keyHideAllApp18Plus = 'playback_hide_all_app_18_plus';
  static const String _keyHidePlugins18Plus = 'playback_hide_plugins_18_plus';

  static bool backgroundPlay = false;
  static bool showMiniPlayer = false;
  static bool autoScrapeMp4 = true;
  static bool hardwareAccel = true;
  static final ValueNotifier<bool> autoPlayNextNotifier = ValueNotifier<bool>(true);
  static bool get autoPlayNext => autoPlayNextNotifier.value;
  static set autoPlayNext(bool val) => autoPlayNextNotifier.value = val;
  static bool muteOnStart = false;
  static final ValueNotifier<bool> ambientModeNotifier = ValueNotifier<bool>(true);
  static bool get ambientMode => ambientModeNotifier.value;
  static set ambientMode(bool val) => ambientModeNotifier.value = val;
  static bool smooth4kMode = true;
  static double preferredPlaybackSpeed = 1.0;
  static String quality = "Ultra HD (2160p 4K / Max Quality)";
  static String bufferSize = "Maximum Data Buffer (30.0 sec - Max Speed)";
  static String defaultAudioLanguage = "Default / Auto";

  // New settings defaults
  static bool autoSavePlayedLinks = false;
  static bool autoSavePrivacyIsPublic = false;
  static bool defaultLinkIsPublic = false;
  static bool allow18PlusContent = false;
  static bool filterPublicFeed18Plus = true; // Default: Filter public feed ON
  static bool hideAllApp18Plus = false; // Default: Hide everywhere OFF
  static bool hidePlugins18Plus = false; // Default: Hide adult plugins OFF

  /// Whether 18+ adult plugins (KamaBaba, HotPic) should be concealed
  static bool get shouldHide18PlusPlugins => hideAllApp18Plus || hidePlugins18Plus;
  static bool get hideAdultContent => shouldHide18PlusPlugins;

  static bool _isLoaded = false;

  /// Sync Native Android System Picture-in-Picture (PiP)
  static Future<void> syncNativePip() async {
    try {
      await _platformChannel.invokeMethod('setPipEnabled', {
        'enabled': showMiniPlayer,
        'isPlaying': false,
      });
    } catch (_) {}
  }

  /// Enforce High-Definition Media Audio Mode (MODE_NORMAL) so movies & videos do NOT sound like tinny phone calls
  static Future<void> enforceMediaAudioMode() async {
    try {
      await _platformChannel.invokeMethod('setMediaAudioMode');
    } catch (_) {}
  }

  /// Load playback settings from SharedPreferences
  static Future<void> loadSettings() async {
    if (_isLoaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      backgroundPlay = prefs.getBool(_keyBackgroundPlay) ?? false;
      showMiniPlayer = prefs.getBool(_keyShowMiniPlayer) ?? false;
      autoScrapeMp4 = prefs.getBool(_keyAutoScrapeMp4) ?? true;
      hardwareAccel = prefs.getBool(_keyHardwareAccel) ?? true;
      autoPlayNext = prefs.getBool(_keyAutoPlayNext) ?? true;
      muteOnStart = prefs.getBool(_keyMuteOnStart) ?? false;
      ambientMode = prefs.getBool(_keyAmbientMode) ?? true;
      smooth4kMode = prefs.getBool(_keySmooth4kMode) ?? true;
      quality = prefs.getString(_keyQuality) ?? "Ultra HD (2160p 4K / Max Quality)";
      bufferSize = prefs.getString(_keyBufferSize) ?? "Maximum Data Buffer (30.0 sec - Max Speed)";
      defaultAudioLanguage = prefs.getString(_keyDefaultAudioLanguage) ?? "Default / Auto";
      preferredPlaybackSpeed = prefs.getDouble(_keyPreferredPlaybackSpeed) ?? 1.0;

      autoSavePlayedLinks = prefs.getBool(_keyAutoSavePlayedLinks) ?? false;
      autoSavePrivacyIsPublic = prefs.getBool(_keyAutoSavePrivacyIsPublic) ?? false;
      defaultLinkIsPublic = prefs.getBool(_keyDefaultLinkIsPublic) ?? false;
      allow18PlusContent = prefs.getBool(_keyAllow18PlusContent) ?? false;
      filterPublicFeed18Plus = prefs.getBool(_keyFilterPublicFeed18Plus) ?? true;
      hideAllApp18Plus = prefs.getBool(_keyHideAllApp18Plus) ?? false;
      hidePlugins18Plus = prefs.getBool(_keyHidePlugins18Plus) ?? false;

      _isLoaded = true;
      await syncNativePip();
    } catch (_) {}
  }

  static Future<void> setBackgroundPlay(bool val) async {
    backgroundPlay = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyBackgroundPlay, val);
    await syncNativePip();
  }

  static Future<void> setShowMiniPlayer(bool val) async {
    showMiniPlayer = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyShowMiniPlayer, val);
    await syncNativePip();
  }

  static Future<void> setAutoScrapeMp4(bool val) async {
    autoScrapeMp4 = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAutoScrapeMp4, val);
  }

  static Future<void> setHardwareAccel(bool val) async {
    hardwareAccel = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyHardwareAccel, val);
  }

  static Future<void> setSmooth4kMode(bool val) async {
    smooth4kMode = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keySmooth4kMode, val);
  }

  static Future<void> setAutoPlayNext(bool val) async {
    autoPlayNext = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAutoPlayNext, val);
  }

  static Future<void> setMuteOnStart(bool val) async {
    muteOnStart = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyMuteOnStart, val);
  }

  static Future<void> setAmbientMode(bool val) async {
    ambientMode = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAmbientMode, val);
  }

  static Future<void> setQuality(String val) async {
    quality = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyQuality, val);
  }

  static Future<void> setBufferSize(String val) async {
    bufferSize = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyBufferSize, val);
  }

  static Future<void> setAutoSavePlayedLinks(bool val) async {
    autoSavePlayedLinks = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAutoSavePlayedLinks, val);
  }

  static Future<void> setAutoSavePrivacyIsPublic(bool val) async {
    autoSavePrivacyIsPublic = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAutoSavePrivacyIsPublic, val);
  }

  static Future<void> setDefaultLinkIsPublic(bool val) async {
    defaultLinkIsPublic = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyDefaultLinkIsPublic, val);
  }

  static Future<void> setAllow18PlusContent(bool val) async {
    allow18PlusContent = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAllow18PlusContent, val);
  }

  static Future<void> setFilterPublicFeed18Plus(bool val) async {
    filterPublicFeed18Plus = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyFilterPublicFeed18Plus, val);
  }

  static Future<void> setHideAllApp18Plus(bool val) async {
    hideAllApp18Plus = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyHideAllApp18Plus, val);
  }

  static Future<void> setHidePlugins18Plus(bool val) async {
    hidePlugins18Plus = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyHidePlugins18Plus, val);
  }

  static Future<void> setDefaultAudioLanguage(String val) async {
    defaultAudioLanguage = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyDefaultAudioLanguage, val);
  }

  static Future<void> setPreferredPlaybackSpeed(double speed) async {
    preferredPlaybackSpeed = speed;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyPreferredPlaybackSpeed, speed);
  }
}

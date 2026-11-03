import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 🛡️ ChatPrivacyService
/// Systematic privacy controls for Direct Chat:
/// 1. Hide Live Online Status (Incognito: peers will never see 'Online' or live typing)
/// 2. Hide Last Seen (Peers will never see when user was last active)
/// 3. Auto-Save Media to Gallery (Controlled gallery visibility toggle)
class ChatPrivacyService extends ChangeNotifier {
  static final ChatPrivacyService instance = ChatPrivacyService._internal();
  ChatPrivacyService._internal();

  static const String _prefHideOnlineKey = 'chat_privacy_hide_online';
  static const String _prefHideLastSeenKey = 'chat_privacy_hide_last_seen';
  static const String _prefAutoSaveToGalleryKey = 'chat_privacy_auto_save_gallery';

  bool _hideOnlineStatus = false;
  bool _hideLastSeen = false;
  bool _autoSaveToGallery = false;
  bool _isInitialized = false;

  bool get hideOnlineStatus => _hideOnlineStatus;
  bool get hideLastSeen => _hideLastSeen;
  bool get autoSaveToGallery => _autoSaveToGallery;
  bool get isInitialized => _isInitialized;

  /// Optional callback invoked when privacy changes to immediately trigger presence re-broadcast
  VoidCallback? onPrivacyChanged;

  /// Initialize and load saved privacy preferences
  Future<void> init() async {
    if (_isInitialized) return;
    try {
      final sp = await SharedPreferences.getInstance();
      _hideOnlineStatus = sp.getBool(_prefHideOnlineKey) ?? false;
      _hideLastSeen = sp.getBool(_prefHideLastSeenKey) ?? false;
      _autoSaveToGallery = sp.getBool(_prefAutoSaveToGalleryKey) ?? false;
      _isInitialized = true;
      notifyListeners();
    } catch (e) {
      debugPrint("ChatPrivacyService init error: $e");
    }
  }

  /// Toggle Live Online Status privacy
  Future<void> setHideOnlineStatus(bool hide) async {
    if (_hideOnlineStatus == hide) return;
    _hideOnlineStatus = hide;
    notifyListeners();
    onPrivacyChanged?.call();

    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool(_prefHideOnlineKey, hide);
    } catch (e) {
      debugPrint("Save hideOnlineStatus error: $e");
    }
  }

  /// Toggle Last Seen privacy
  Future<void> setHideLastSeen(bool hide) async {
    if (_hideLastSeen == hide) return;
    _hideLastSeen = hide;
    notifyListeners();
    onPrivacyChanged?.call();

    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool(_prefHideLastSeenKey, hide);
    } catch (e) {
      debugPrint("Save hideLastSeen error: $e");
    }
  }

  /// Toggle Auto-Save Media to Phone Gallery (when off, media stays in private app storage)
  Future<void> setAutoSaveToGallery(bool autoSave) async {
    if (_autoSaveToGallery == autoSave) return;
    _autoSaveToGallery = autoSave;
    notifyListeners();

    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool(_prefAutoSaveToGalleryKey, autoSave);
    } catch (e) {
      debugPrint("Save autoSaveToGallery error: $e");
    }
  }
}

import 'dart:async';
import 'dart:io' show Platform, Directory;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/cloudflare_auth_service.dart';
import '../services/cloudflare_db_service.dart';
import '../services/go_relay_service.dart';
import '../services/app_notification_service.dart';
import '../services/direct_chat_service.dart';
import '../services/in_app_notification_store.dart';
import '../models/user_model.dart';

class AuthProvider extends ChangeNotifier {
  static const String _keyIsGuest = 'is_guest_mode';
  static const String _keyCustomName = 'auth_custom_name';
  static const String _keyCustomPhoto = 'auth_custom_photo';
  static const String _keyGuestUid = 'auth_guest_device_uid';

  final CloudflareAuthService _cfAuth = CloudflareAuthService.instance;

  UserModel? _userModel;
  bool _isLoading = false;
  bool _isGuest = false;
  bool _isAuthInitialized = false;
  String? _errorMessage;

  String? _customDisplayName;
  String? _customPhotoUrl;
  String _guestUid = 'guest_101';


  bool get isLoading => _isLoading;
  bool get isAuthenticated => _userModel != null || _isGuest;
  bool get isGuest => _isGuest;
  bool get isAuthInitialized => _isAuthInitialized;
  String? get errorMessage => _errorMessage;

  bool get isAdmin {
    final email = _userModel?.email.toLowerCase().trim() ?? '';
    return email == 'jupiterbania472@gmail.com';
  }

  UserModel get userModel {
    if (_userModel != null) {
      return _userModel!;
    }
    final defaultName = !kIsWeb && Platform.isWindows ? 'PC User' : 'Phone User';
    return UserModel(
      uid: _guestUid,
      email: 'guest@linkstream.app',
      displayName: _customDisplayName ?? defaultName,
      photoUrl: _customPhotoUrl ?? '',
      createdAt: DateTime.now(),
    );
  }

  AuthProvider() {
    _initAuth();
  }

  Future<void> _initAuth() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isGuest = prefs.getBool(_keyIsGuest) ?? false;
      _customDisplayName = prefs.getString(_keyCustomName);
      _customPhotoUrl = prefs.getString(_keyCustomPhoto);

      // Generate or load unique device guest ID
      final savedGuestUid = prefs.getString(_keyGuestUid);
      if (savedGuestUid != null && savedGuestUid.isNotEmpty) {
        _guestUid = savedGuestUid;
      } else {
        final platformTag = kIsWeb
            ? 'web'
            : (Platform.isWindows
                ? 'pc'
                : (Platform.isAndroid
                    ? 'android'
                    : (Platform.isIOS ? 'ios' : 'device')));
        final randomSuffix = (1000 + DateTime.now().millisecondsSinceEpoch % 9000).toString();
        _guestUid = "guest_${platformTag}_$randomSuffix";
        await prefs.setString(_keyGuestUid, _guestUid);
      }

      // Restore active Cloudflare user session
      final restored = await _cfAuth.restoreSession();
      if (restored != null) {
        _userModel = restored;
        _isGuest = false;
        _customDisplayName = null;
        _customPhotoUrl = null;
      }
    } catch (e) {
      debugPrint("AuthProvider prefs init error: $e");
    }

    _isAuthInitialized = true;
    if (isAuthenticated) {
      GoRelayService.instance.connect(userModel);
      unawaited(AppNotificationService.syncFCMToken(userModel.uid));
    }
    notifyListeners();
  }

  /// Sign In with Email & Password
  Future<bool> signInWithEmail(String email, String password) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final user = await _cfAuth.signInWithPassword(email: email, password: password);
      _userModel = user;
      _isGuest = false;
      _customDisplayName = null;
      _customPhotoUrl = null;
      _isLoading = false;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyIsGuest, false);
      await prefs.remove(_keyCustomName);
      await prefs.remove(_keyCustomPhoto);

      GoRelayService.instance.connect(userModel);
      unawaited(AppNotificationService.syncFCMToken(userModel.uid));
      unawaited(InAppNotificationStore.instance.recordLoginSuccess(email: email));
      notifyListeners();
      return true;
    } catch (e) {
      _isLoading = false;
      _errorMessage = _cleanErrorMessage(e);
      notifyListeners();
      return false;
    }
  }

  /// Sign Up with Email & Password
  Future<bool> signUpWithEmail(String email, String password, {String? displayName}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final user = await _cfAuth.signUpWithEmail(
        email: email,
        password: password,
        displayName: displayName,
      );
      _userModel = user;
      _isGuest = false;
      _customDisplayName = null;
      _customPhotoUrl = null;
      _isLoading = false;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyIsGuest, false);
      await prefs.remove(_keyCustomName);
      await prefs.remove(_keyCustomPhoto);

      GoRelayService.instance.connect(userModel);
      unawaited(AppNotificationService.syncFCMToken(userModel.uid));
      unawaited(InAppNotificationStore.instance.recordSignUpSuccess(email: email, displayName: displayName));
      notifyListeners();
      return true;
    } catch (e) {
      _isLoading = false;
      _errorMessage = _cleanErrorMessage(e);
      notifyListeners();
      return false;
    }
  }


  /// Send OTP for email verification or password reset
  Future<bool> sendVerificationOtp(String email, {String type = 'verification'}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _cfAuth.sendOtp(email: email, type: type);
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _isLoading = false;
      _errorMessage = _cleanErrorMessage(e);
      notifyListeners();
      return false;
    }
  }

  /// Verify OTP code
  Future<bool> verifyOtp(String email, String otpCode) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await _cfAuth.verifyOtp(email: email, otpCode: otpCode);
      _isLoading = false;
      notifyListeners();
      return res;
    } catch (e) {
      _isLoading = false;
      _errorMessage = _cleanErrorMessage(e);
      notifyListeners();
      return false;
    }
  }

  /// Clear error message
  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  /// Send password reset link / OTP
  Future<bool> resetPassword(String email) async {
    return sendVerificationOtp(email, type: 'forgot_password');
  }

  /// Continue as Guest
  void loginAsGuest() async {
    _isGuest = true;
    _userModel = null;
    _errorMessage = null;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyIsGuest, true);
    } catch (_) {}

    unawaited(AppNotificationService.syncFCMToken(_guestUid));
    notifyListeners();
  }

  /// Seamlessly apply real-time profile update received from another device over WebSocket
  Future<void> applyRemoteProfileUpdate({String? displayName, String? photoUrl}) async {
    if (_userModel == null) return;
    final cleanName = displayName?.trim();
    final cleanPhoto = photoUrl?.trim();

    final newName = (cleanName != null && cleanName.isNotEmpty) ? cleanName : _userModel!.displayName;
    final newPhoto = cleanPhoto ?? _userModel!.photoUrl;

    if (_userModel!.displayName == newName && _userModel!.photoUrl == newPhoto) {
      return; // Already identical, no need to redraw or save
    }

    _userModel = _userModel!.copyWith(
      displayName: newName,
      photoUrl: newPhoto,
    );

    // Save updated profile to local session cache
    await _cfAuth.updateLocalSessionUser(_userModel!);

    GoRelayService.instance.updateCurrentUser(userModel);
    notifyListeners();
  }

  /// Pull freshest profile from Cloudflare edge and propagate updates across the app
  Future<void> refreshUserData() async {
    if (_isGuest || _userModel == null) return;
    try {
      final updated = await _cfAuth.fetchUserProfile(
        userId: _userModel!.uid,
        email: _userModel!.email,
      );
      if (updated != null) {
        final hasChanged = _userModel!.displayName != updated.displayName ||
            _userModel!.photoUrl != updated.photoUrl;
        if (hasChanged) {
          _userModel = updated;
          GoRelayService.instance.updateCurrentUser(userModel);
          notifyListeners();

          DirectChatService.onGlobalUserProfileUpdated?.call(
            updated.uid,
            updated.displayName,
            updated.photoUrl,
          );
        }
      }
    } catch (e) {
      debugPrint("AuthProvider refreshUserData error: $e");
    }
  }

  /// Update display name and avatar
  Future<void> updateProfile({String? displayName, String? photoUrl}) async {
    final prefs = await SharedPreferences.getInstance();
    final cleanName = displayName?.trim();
    final cleanPhoto = photoUrl?.trim();

    if (_isGuest || _userModel == null) {
      if (cleanName != null) {
        _customDisplayName = cleanName.isNotEmpty ? cleanName : null;
        if (_customDisplayName != null) {
          await prefs.setString(_keyCustomName, _customDisplayName!);
        } else {
          await prefs.remove(_keyCustomName);
        }
      }
      if (cleanPhoto != null) {
        _customPhotoUrl = cleanPhoto.isNotEmpty ? cleanPhoto : null;
        if (_customPhotoUrl != null) {
          await prefs.setString(_keyCustomPhoto, _customPhotoUrl!);
        } else {
          await prefs.remove(_keyCustomPhoto);
        }
      }
    } else {
      // Authenticated user
      final updatedName = (cleanName != null && cleanName.isNotEmpty)
          ? cleanName
          : _userModel!.displayName;
      final updatedPhoto = cleanPhoto ?? _userModel!.photoUrl;

      _userModel = _userModel!.copyWith(
        displayName: updatedName,
        photoUrl: updatedPhoto,
      );

      try {
        await _cfAuth.updateProfile(displayName: updatedName, photoUrl: updatedPhoto);
      } catch (e) {
        debugPrint("AuthProvider _cfAuth.updateProfile error: $e");
      }

      if (_cfAuth.currentUserModel != null) {
        _userModel = _cfAuth.currentUserModel;
      }
    }

    GoRelayService.instance.updateCurrentUser(userModel);
    notifyListeners();
  }

  /// Sign Out
  Future<void> signOut() async {
    _isLoading = true;
    notifyListeners();

    final oldUid = _userModel?.uid ?? _guestUid;

    // 1. Broadcast offline presence to all peers and Go server BEFORE disconnecting
    if (oldUid.isNotEmpty) {
      try {
        await DirectChatService.instance.broadcastPresence(oldUid, false);
      } catch (_) {}
      try {
        await AppNotificationService.unregisterFCMToken(oldUid);
      } catch (_) {}
    }

    await _cfAuth.signOut();
    _isGuest = false;
    _userModel = null;
    _customDisplayName = null;
    _customPhotoUrl = null;
    GoRelayService.instance.disconnect();
    DirectChatService.instance.resetSession();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyIsGuest, false);
      await prefs.remove(_keyCustomName);
      await prefs.remove(_keyCustomPhoto);
    } catch (_) {}

    _isLoading = false;
    notifyListeners();
  }

  /// ⚠️ Permanently delete current user account (only this user's account and data are removed)
  Future<bool> deleteAccount() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final myUid = _userModel?.uid ?? _guestUid;

      // 1. Delete Cloudflare user connections backup for this user only
      try {
        await CloudflareDbService.instance
            .saveAppSetting("user_connections_$myUid", "[]");
      } catch (_) {}

      // 2. Clear all local chat caches on this device
      try {
        final cacheDir = await getApplicationDocumentsDirectory();
        final cDir = Directory(p.join(cacheDir.path, 'LinkStream_Chat_Cache'));
        if (cDir.existsSync()) {
          cDir.deleteSync(recursive: true);
        }
      } catch (_) {}

      if (myUid.isNotEmpty) {
        try {
          await DirectChatService.instance.broadcastPresence(myUid, false);
        } catch (_) {}
        try {
          await AppNotificationService.unregisterFCMToken(myUid);
        } catch (_) {}
      }

      // 3. Clear cloud session
      await _cfAuth.signOut();

      // 4. Disconnect WebSocket Relay
      GoRelayService.instance.disconnect();

      // 5. Clear all local preferences for this user
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyIsGuest);
      await prefs.remove(_keyCustomName);
      await prefs.remove(_keyCustomPhoto);
      await prefs.remove(_keyGuestUid);
      await prefs.remove('cf_auth_token');
      await prefs.remove('cf_auth_user_data');
      await prefs.remove('chat_muted_ids');

      _userModel = null;
      _isGuest = false;
      _customDisplayName = null;
      _customPhotoUrl = null;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _isLoading = false;
      _errorMessage = _cleanErrorMessage(e);
      notifyListeners();
      return false;
    }
  }

  String _cleanErrorMessage(dynamic e) {
    final str = e.toString();
    if (str.contains("Invalid login credentials") || str.contains("Invalid email or password")) {
      return "Incorrect email or password. Please try again.";
    }
    if (str.contains("already exists")) {
      return "An account with this email already exists. Please Sign In.";
    }
    if (str.contains("Password should be at least")) {
      return "Password must be at least 6 characters long.";
    }
    if (str.contains("Exception: ")) {
      return str.replaceAll("Exception: ", "");
    }
    return str;
  }
}

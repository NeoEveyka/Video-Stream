import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppLockProvider extends ChangeNotifier {
  static const String _keyEnabled = 'app_lock_enabled';
  static const String _keyPin = 'app_lock_pin';
  static const String _keyBiometric = 'app_lock_biometric_enabled';
  static const String _keyLockDelay = 'app_lock_delay_seconds';
  static const String _keyBlackScreenMinimize = 'app_lock_black_screen_minimize';

  final LocalAuthentication _auth = LocalAuthentication();

  bool _isLockEnabled = false;
  String _savedPin = '';
  bool _isBiometricEnabled = false;
  bool _canCheckBiometrics = false;
  bool _isUnlocked = false;
  bool _isInitialized = false;
  bool _isBlackScreenOnMinimize = true;

  // Auto-Lock Delay in seconds (-1 = On Exit Only, 0 = Instant, 1, 2, 3, 5, 10, 30, 60)
  int _lockDelaySeconds = 0;
  DateTime? _pausedTimestamp;
  bool _isAuthenticatingBiometrics = false;

  bool get isLockEnabled => _isLockEnabled;
  String get savedPin => _savedPin;
  bool get isBiometricEnabled => _isBiometricEnabled;
  bool get canCheckBiometrics => _canCheckBiometrics;
  bool get isUnlocked => _isUnlocked;
  bool get isInitialized => _isInitialized;
  bool get isBlackScreenOnMinimize => _isBlackScreenOnMinimize;
  int get lockDelaySeconds => _lockDelaySeconds;

  String get lockDelayText {
    switch (_lockDelaySeconds) {
      case -1:
        return "On App Complete Exit / Close Only";
      case 0:
        return "Instant (Immediately on minimize)";
      case 1:
        return "1 Second after minimize";
      case 2:
        return "2 Seconds after minimize";
      case 3:
        return "3 Seconds after minimize";
      case 5:
        return "5 Seconds after minimize";
      case 10:
        return "10 Seconds after minimize";
      case 30:
        return "30 Seconds after minimize";
      case 60:
        return "1 Minute after minimize";
      default:
        return "${_lockDelaySeconds}s after minimize";
    }
  }

  AppLockProvider() {
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isLockEnabled = prefs.getBool(_keyEnabled) ?? false;
      _savedPin = prefs.getString(_keyPin) ?? '';
      _isBiometricEnabled = prefs.getBool(_keyBiometric) ?? false;
      _lockDelaySeconds = prefs.getInt(_keyLockDelay) ?? 0;
      _isBlackScreenOnMinimize = prefs.getBool(_keyBlackScreenMinimize) ?? true;
      _isUnlocked = !_isLockEnabled; // If lock is disabled, app starts unlocked

      await checkBiometricSupport();
      await _applyNativeSecurityFlag();
      _isInitialized = true;
      notifyListeners();
    } catch (_) {
      _isInitialized = true;
      notifyListeners();
    }
  }

  Future<void> checkBiometricSupport() async {
    try {
      final bool canCheck = await _auth.canCheckBiometrics;
      final bool isSupported = await _auth.isDeviceSupported();
      final List<BiometricType> available = await _auth.getAvailableBiometrics();
      _canCheckBiometrics = (canCheck || isSupported) && (available.isNotEmpty || isSupported);
    } catch (e) {
      debugPrint("checkBiometricSupport error: $e");
      _canCheckBiometrics = false;
    }
    notifyListeners();
  }

  Future<bool> setLockDelaySeconds(int seconds) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_keyLockDelay, seconds);
      _lockDelaySeconds = seconds;
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> setBiometricEnabled(bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyBiometric, value);
      _isBiometricEnabled = value;
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Toggle Black Screen on Minimize (Recent Apps privacy vs normal preview)
  Future<bool> setBlackScreenOnMinimize(bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyBlackScreenMinimize, value);
      _isBlackScreenOnMinimize = value;
      await _applyNativeSecurityFlag();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Syncs Android window FLAG_SECURE flag to hide recent apps snapshot when enabled
  Future<void> _applyNativeSecurityFlag() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      const channel = MethodChannel('video.play.in.link_saver/media_scanner');
      final bool shouldSecure = _isLockEnabled && _isBlackScreenOnMinimize;
      await channel.invokeMethod('setSecureScreen', {'enabled': shouldSecure});
    } catch (e) {
      debugPrint("Native secure screen sync note: $e");
    }
  }

  Future<bool> authenticateWithBiometrics() async {
    if (_isAuthenticatingBiometrics) return false;
    _isAuthenticatingBiometrics = true;
    try {
      final bool canAuth = await _auth.canCheckBiometrics || await _auth.isDeviceSupported();
      if (!canAuth) return false;

      final bool didAuthenticate = await _auth.authenticate(
        localizedReason: 'Scan fingerprint to unlock LinkStream',
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
          useErrorDialogs: true,
        ),
      );
      if (didAuthenticate) {
        _isUnlocked = true;
        notifyListeners();
        return true;
      }
      return false;
    } catch (e) {
      debugPrint("Biometric auth error: $e");
      return false;
    } finally {
      _isAuthenticatingBiometrics = false;
    }
  }

  Future<bool> enableLock(String newPin) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyEnabled, true);
      await prefs.setString(_keyPin, newPin);
      _isLockEnabled = true;
      _savedPin = newPin;
      _isUnlocked = true;
      await _applyNativeSecurityFlag();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> disableLock() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyEnabled, false);
      await prefs.remove(_keyPin);
      await prefs.setBool(_keyBiometric, false);
      _isLockEnabled = false;
      _savedPin = '';
      _isBiometricEnabled = false;
      _isUnlocked = true;
      _pausedTimestamp = null;
      await _applyNativeSecurityFlag();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> changePin(String newPin) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyPin, newPin);
      _savedPin = newPin;
      _isUnlocked = true;
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  bool verifyPin(String inputPin) {
    if (inputPin == _savedPin) {
      _isUnlocked = true;
      notifyListeners();
      return true;
    }
    return false;
  }

  void lockApp() {
    if (_isLockEnabled) {
      _isUnlocked = false;
      notifyListeners();
    }
  }

  /// Triggered on app lifecycle pause / minimize
  void onAppPaused() {
    if (!_isLockEnabled || _isAuthenticatingBiometrics) return;
    _pausedTimestamp ??= DateTime.now();

    // 0 = Instant Lock on minimize
    if (_lockDelaySeconds == 0) {
      lockApp();
    }
  }

  /// Triggered on app lifecycle resume
  void onAppResumed() {
    if (!_isLockEnabled || _isAuthenticatingBiometrics) return;

    final pausedTime = _pausedTimestamp;
    _pausedTimestamp = null;

    if (!_isUnlocked) return;

    if (_lockDelaySeconds == -1) {
      // On Exit / Close Only -> Keep unlocked on minimize/resume
      return;
    }

    if (_lockDelaySeconds == 0) {
      lockApp();
      return;
    }

    if (_lockDelaySeconds > 0 && pausedTime != null) {
      final elapsedMillis = DateTime.now().difference(pausedTime).inMilliseconds;
      final elapsedSeconds = DateTime.now().difference(pausedTime).inSeconds;

      debugPrint("Lock timer check: Elapsed ${elapsedMillis}ms (${elapsedSeconds}s), target: ${_lockDelaySeconds}s");

      if (elapsedSeconds >= _lockDelaySeconds || elapsedMillis >= (_lockDelaySeconds * 1000 - 250)) {
        lockApp();
      }
    }
  }

  void setUnlocked(bool val) {
    _isUnlocked = val;
    notifyListeners();
  }
}

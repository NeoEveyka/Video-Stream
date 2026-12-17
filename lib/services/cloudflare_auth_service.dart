import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';
import '../utils/constants.dart';

/// Central Cloudflare Edge Auth Service with Serverless JWT & D1 Edge Database
class CloudflareAuthService {
  static final CloudflareAuthService instance = CloudflareAuthService._internal();
  CloudflareAuthService._internal();

  static const String _keyToken = 'cf_auth_token';
  static const String _keyUserData = 'cf_auth_user_data';
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();

  UserModel? _currentUser;
  String? _jwtToken;

  UserModel? get currentUserModel => _currentUser;
  String? get jwtToken => _jwtToken;
  bool get isAuthenticated => _currentUser != null;

  String get _baseUrl => AppConstants.cfWorkerHost.replaceAll(RegExp(r'/+$'), '');

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (_jwtToken != null) 'Authorization': 'Bearer $_jwtToken',
      };

  static bool _isJwtExpired(String? token) {
    if (token == null || token.isEmpty) return true;
    final parts = token.split('.');
    if (parts.length != 3) return true;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final payloadJson = utf8.decode(base64Url.decode(normalized));
      final payload = jsonDecode(payloadJson) as Map<String, dynamic>;
      final exp = payload['exp'];
      if (exp is num) {
        final nowSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        return exp.toInt() <= nowSeconds;
      }
      return false;
    } catch (_) {
      return true;
    }
  }

  /// Initialize and restore stored session from FlutterSecureStorage (with SharedPreferences migration)
  Future<UserModel?> restoreSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();

      String? token = await _secureStorage.read(key: _keyToken);
      final legacyToken = prefs.getString(_keyToken);
      if ((token == null || token.isEmpty) && legacyToken != null && legacyToken.isNotEmpty) {
        token = legacyToken;
        await _secureStorage.write(key: _keyToken, value: token);
      }
      if (legacyToken != null) {
        await prefs.remove(_keyToken);
      }

      if (_isJwtExpired(token)) {
        debugPrint("⚠️ Stored Cloudflare JWT is missing or expired; clearing session.");
        await signOut();
        return null;
      }

      _jwtToken = token;
      final rawUser = prefs.getString(_keyUserData);

      if (rawUser != null && rawUser.isNotEmpty) {
        final data = jsonDecode(rawUser) as Map<String, dynamic>;
        _currentUser = UserModel(
          uid: data['uid'] ?? 'guest',
          email: data['email'] ?? '',
          displayName: data['displayName'] ?? 'User',
          photoUrl: data['photoUrl'] ?? '',
          createdAt: data['createdAt'] != null
              ? DateTime.tryParse(data['createdAt']) ?? DateTime.now()
              : DateTime.now(),
        );
        debugPrint("✅ Restored Cloudflare session for: ${_currentUser?.email}");
        return _currentUser;
      }
    } catch (e) {
      debugPrint("CloudflareAuthService restoreSession error: $e");
    }
    return null;
  }

  /// Sign Up with Email & Password
  Future<UserModel> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final uri = Uri.parse("$_baseUrl/api/auth/register");
    final body = jsonEncode({
      'email': email.trim(),
      'password': password,
      'displayName': displayName?.trim() ?? email.split('@').first,
    });

    try {
      final res = await http.post(uri, headers: _headers, body: body).timeout(const Duration(seconds: 20));
      final json = jsonDecode(res.body) as Map<String, dynamic>;

      if (res.statusCode >= 200 && res.statusCode < 300 && json['success'] == true) {
        _jwtToken = json['token'];
        final u = json['user'];
        _currentUser = UserModel(
          uid: u['uid'] ?? '',
          email: u['email'] ?? email,
          displayName: u['displayName'] ?? displayName ?? 'User',
          photoUrl: u['photoUrl'] ?? '',
          createdAt: DateTime.tryParse(u['createdAt'] ?? '') ?? DateTime.now(),
        );
        await _saveSession();
        return _currentUser!;
      } else {
        throw Exception(json['error'] ?? 'Sign up failed. Please try again.');
      }
    } catch (e) {
      debugPrint("Cloudflare signUp error: $e");
      rethrow;
    }
  }

  /// Sign In with Email & Password
  Future<UserModel> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final uri = Uri.parse("$_baseUrl/api/auth/login");
    final body = jsonEncode({
      'email': email.trim(),
      'password': password,
    });

    try {
      final res = await http.post(uri, headers: _headers, body: body).timeout(const Duration(seconds: 20));
      final json = jsonDecode(res.body) as Map<String, dynamic>;

      if (res.statusCode >= 200 && res.statusCode < 300 && json['success'] == true) {
        _jwtToken = json['token'];
        final u = json['user'];
        _currentUser = UserModel(
          uid: u['uid'] ?? '',
          email: u['email'] ?? email,
          displayName: u['displayName'] ?? 'User',
          photoUrl: u['photoUrl'] ?? '',
          createdAt: DateTime.tryParse(u['createdAt'] ?? '') ?? DateTime.now(),
        );
        await _saveSession();
        return _currentUser!;
      } else {
        throw Exception(json['error'] ?? 'Invalid email or password.');
      }
    } catch (e) {
      debugPrint("Cloudflare signIn error: $e");
      rethrow;
    }
  }

  /// Send 6-Digit OTP Email (For Verification or Password Reset)
  Future<Map<String, dynamic>> sendOtp({
    required String email,
    String type = 'verification', // 'verification' or 'forgot_password'
  }) async {
    final uri = Uri.parse("$_baseUrl/api/auth/send-otp");
    final body = jsonEncode({
      'email': email.trim(),
      'type': type,
    });

    try {
      final res = await http.post(uri, headers: _headers, body: body).timeout(const Duration(seconds: 20));
      final json = jsonDecode(res.body) as Map<String, dynamic>;

      if (res.statusCode >= 200 && res.statusCode < 300 && json['success'] == true) {
        return json;
      } else {
        throw Exception(json['error'] ?? 'Failed to send OTP email.');
      }
    } catch (e) {
      debugPrint("Cloudflare sendOtp error: $e");
      rethrow;
    }
  }

  /// Verify 6-Digit OTP Code
  Future<bool> verifyOtp({
    required String email,
    required String otpCode,
  }) async {
    final uri = Uri.parse("$_baseUrl/api/auth/verify-otp");
    final body = jsonEncode({
      'email': email.trim(),
      'otpCode': otpCode.trim(),
    });

    try {
      final res = await http.post(uri, headers: _headers, body: body).timeout(const Duration(seconds: 15));
      final json = jsonDecode(res.body) as Map<String, dynamic>;

      if (res.statusCode >= 200 && res.statusCode < 300 && json['success'] == true) {
        return true;
      } else {
        throw Exception(json['error'] ?? 'Invalid OTP code.');
      }
    } catch (e) {
      debugPrint("Cloudflare verifyOtp error: $e");
      rethrow;
    }
  }

  /// Reset Password with Verified OTP Code
  Future<void> resetPasswordWithOtp({
    required String email,
    required String otpCode,
    required String newPassword,
  }) async {
    final uri = Uri.parse("$_baseUrl/api/auth/reset-password");
    final body = jsonEncode({
      'email': email.trim(),
      'otpCode': otpCode.trim(),
      'newPassword': newPassword,
    });

    try {
      final res = await http.post(uri, headers: _headers, body: body).timeout(const Duration(seconds: 20));
      final json = jsonDecode(res.body) as Map<String, dynamic>;

      if (res.statusCode >= 200 && res.statusCode < 300 && json['success'] == true) {
        return;
      } else {
        throw Exception(json['error'] ?? 'Failed to reset password.');
      }
    } catch (e) {
      debugPrint("Cloudflare resetPassword error: $e");
      rethrow;
    }
  }

  /// Update User Profile (Display Name / Photo URL)
  Future<void> updateProfile({
    String? displayName,
    String? photoUrl,
  }) async {
    if (_currentUser == null) return;
    final uri = Uri.parse("$_baseUrl/api/auth/update-profile");
    final body = jsonEncode({
      'userId': _currentUser!.uid,
      'displayName': displayName,
      'photoUrl': photoUrl,
    });

    try {
      await http.post(uri, headers: _headers, body: body);
      _currentUser = UserModel(
        uid: _currentUser!.uid,
        email: _currentUser!.email,
        displayName: displayName ?? _currentUser!.displayName,
        photoUrl: photoUrl ?? _currentUser!.photoUrl,
        createdAt: _currentUser!.createdAt,
      );
      await _saveSession();
    } catch (e) {
      debugPrint("Cloudflare updateProfile error: $e");
    }
  }

  /// Update locally cached session user model without re-posting to server
  Future<void> updateLocalSessionUser(UserModel updatedUser) async {
    _currentUser = updatedUser;
    await _saveSession();
  }

  /// Fetch fresh user profile from Cloudflare Edge D1 database
  Future<UserModel?> fetchUserProfile({String? userId, String? email}) async {
    final targetId = userId ?? _currentUser?.uid;
    final targetEmail = email?.trim().toLowerCase() ?? _currentUser?.email.trim().toLowerCase();
    if ((targetId == null || targetId.isEmpty) && (targetEmail == null || targetEmail.isEmpty)) {
      return null;
    }

    // 1. Direct Edge endpoint: /api/auth/profile
    try {
      final queryParams = <String, String>{};
      if (targetId != null && targetId.isNotEmpty) queryParams['userId'] = targetId;
      if (targetEmail != null && targetEmail.isNotEmpty) queryParams['email'] = targetEmail;
      final uri = Uri.parse("$_baseUrl/api/auth/profile").replace(queryParameters: queryParams);

      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 8));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final json = jsonDecode(res.body) as Map<String, dynamic>;
        if (json['success'] == true && json['user'] != null) {
          final uMap = json['user'] as Map<String, dynamic>;
          final fetched = UserModel(
            uid: uMap['uid'] ?? targetId ?? '',
            email: uMap['email'] ?? targetEmail ?? '',
            displayName: uMap['displayName'] ?? 'User',
            photoUrl: uMap['photoUrl'] ?? '',
            createdAt: uMap['createdAt'] != null
                ? DateTime.tryParse(uMap['createdAt']) ?? DateTime.now()
                : DateTime.now(),
          );
          if (_currentUser != null && (_currentUser!.uid == fetched.uid || _currentUser!.email.toLowerCase() == fetched.email.toLowerCase())) {
            _currentUser = fetched;
            await _saveSession();
          }
          return fetched;
        }
      }
    } catch (_) {}

    // 2. High-reliability fallback: /api/admin/users
    try {
      final fallbackUri = Uri.parse("$_baseUrl/api/admin/users");
      final res = await http.get(fallbackUri, headers: _headers).timeout(const Duration(seconds: 8));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final json = jsonDecode(res.body) as Map<String, dynamic>;
        final list = json['users'] as List?;
        if (list != null) {
          for (final item in list) {
            final u = item as Map<String, dynamic>;
            final id = u['id']?.toString() ?? '';
            final em = u['email']?.toString().toLowerCase().trim() ?? '';
            if ((targetId != null && targetId == id) ||
                (targetEmail != null && targetEmail == em)) {
              final fetched = UserModel(
                uid: id,
                email: u['email'] ?? '',
                displayName: u['display_name'] ?? 'User',
                photoUrl: u['photo_url'] ?? '',
                createdAt: u['created_at'] != null
                    ? (u['created_at'] is int
                        ? DateTime.fromMillisecondsSinceEpoch(u['created_at'])
                        : DateTime.tryParse(u['created_at'].toString()) ?? DateTime.now())
                    : DateTime.now(),
              );
              if (_currentUser != null && (_currentUser!.uid == fetched.uid || _currentUser!.email.toLowerCase() == fetched.email.toLowerCase())) {
                _currentUser = fetched;
                await _saveSession();
              }
              return fetched;
            }
          }
        }
      }
    } catch (e) {
      debugPrint("Cloudflare fetchUserProfile fallback error: $e");
    }
    return null;
  }

  /// Sign Out
  Future<void> signOut() async {
    _currentUser = null;
    _jwtToken = null;
    await _secureStorage.delete(key: _keyToken);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyToken);
    await prefs.remove(_keyUserData);
  }

  Future<void> _saveSession() async {
    if (_currentUser == null) return;
    if (_jwtToken != null) {
      await _secureStorage.write(key: _keyToken, value: _jwtToken!);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyToken);
    await prefs.setString(
      _keyUserData,
      jsonEncode({
        'uid': _currentUser!.uid,
        'email': _currentUser!.email,
        'displayName': _currentUser!.displayName,
        'photoUrl': _currentUser!.photoUrl,
        'createdAt': _currentUser!.createdAt.toIso8601String(),
      }),
    );
  }
}

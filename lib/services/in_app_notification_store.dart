import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_update_model.dart';
import '../models/in_app_notification_item.dart';

class InAppNotificationStore extends ChangeNotifier {
  static final InAppNotificationStore instance = InAppNotificationStore._internal();
  InAppNotificationStore._internal() {
    _loadFromDisk();
  }

  static const String _storageKey = 'cnevoz_in_app_notifications_v2';
  List<InAppNotificationItem> _notifications = [];
  bool _isLoaded = false;

  List<InAppNotificationItem> get notifications => List.unmodifiable(_notifications);
  bool get isLoaded => _isLoaded;

  int get unreadCount => _notifications.where((n) => !n.isRead).length;

  int getCategoryCount(NotificationCategory category) {
    if (category == NotificationCategory.all) return _notifications.length;
    return _notifications.where((n) => n.category == category).length;
  }

  List<InAppNotificationItem> getByCategory(NotificationCategory category) {
    if (category == NotificationCategory.all) return _notifications;
    return _notifications.where((n) => n.category == category).toList();
  }

  Future<void> _loadFromDisk() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);

      if (raw != null && raw.isNotEmpty) {
        final List decoded = jsonDecode(raw);
        _notifications = decoded
            .map((e) => InAppNotificationItem.fromJson(e as Map<String, dynamic>))
            .toList();
      }

      // If empty (e.g. first launch), seed initial welcome & security active notifications
      if (_notifications.isEmpty) {
        _notifications = [
          InAppNotificationItem(
            id: 'sys_welcome_streams',
            category: NotificationCategory.system,
            title: 'Welcome to CNEVOZ Streams',
            message:
                'Explore live streams, synchronized watch parties with friends, and direct audio/video calling.',
            timestamp: DateTime.now(),
            isRead: false,
            metadata: const {'source': 'system_default'},
          ),
          InAppNotificationItem(
            id: 'sec_active_guard',
            category: NotificationCategory.security,
            title: 'Security Active & TLS 1.3 Encryption',
            message:
                'Your account and stream URLs are end-to-end isolated with Cloudflare SSL and Zero-Knowledge encryption.',
            timestamp: DateTime.now().subtract(const Duration(minutes: 5)),
            isRead: true,
            metadata: {'status': 'active', 'device': _getDeviceName()},
          ),
        ];
        await _saveToDisk();
      }
    } catch (e) {
      debugPrint("InAppNotificationStore load error: $e");
    } finally {
      _isLoaded = true;
      notifyListeners();
    }
  }

  Future<void> _saveToDisk() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(_notifications.map((n) => n.toJson()).toList());
      await prefs.setString(_storageKey, encoded);
    } catch (e) {
      debugPrint("InAppNotificationStore save error: $e");
    }
  }

  static String _getDeviceName() {
    if (kIsWeb) return 'Web Browser';
    if (Platform.isAndroid) return 'Android Phone';
    if (Platform.isIOS) return 'iPhone / iPad';
    if (Platform.isWindows) return 'Windows PC';
    if (Platform.isMacOS) return 'Mac Desktop';
    return 'Active Device';
  }

  /// 🔒 Record Successful Login
  Future<void> recordLoginSuccess({
    required String email,
    String? deviceName,
  }) async {
    final dev = deviceName ?? _getDeviceName();
    final now = DateTime.now();

    // Prevent duplicate login card within 3 minutes for identical email
    final recentIdx = _notifications.indexWhere((n) =>
        n.category == NotificationCategory.security &&
        n.metadata['type'] == 'login' &&
        n.metadata['email'] == email &&
        now.difference(n.timestamp).inMinutes < 3);

    if (recentIdx != -1) return;

    final item = InAppNotificationItem(
      id: 'login_${now.millisecondsSinceEpoch}',
      category: NotificationCategory.security,
      title: 'Successful Login Detected',
      message:
          'Logged into CNEVOZ with $email on $dev. Secure session active with TLS 1.3.',
      timestamp: now,
      isRead: false,
      metadata: {
        'type': 'login',
        'email': email,
        'device': dev,
        'status': 'Verified',
      },
    );

    _notifications.insert(0, item);
    notifyListeners();
    await _saveToDisk();
  }

  /// 🛡️ Record Account Created Successfully
  Future<void> recordSignUpSuccess({
    required String email,
    String? displayName,
  }) async {
    final now = DateTime.now();
    final name = (displayName != null && displayName.trim().isNotEmpty)
        ? displayName.trim()
        : email.split('@').first;

    final item = InAppNotificationItem(
      id: 'signup_${now.millisecondsSinceEpoch}',
      category: NotificationCategory.security,
      title: 'Account Created Successfully',
      message:
          'Welcome to CNEVOZ Streams, $name! Your profile is verified, and encrypted cloud streaming is ready.',
      timestamp: now,
      isRead: false,
      metadata: {
        'type': 'signup',
        'email': email,
        'displayName': name,
        'device': _getDeviceName(),
        'status': 'Created',
      },
    );

    _notifications.insert(0, item);
    notifyListeners();
    await _saveToDisk();
  }

  /// 🔑 Record Password Changed
  Future<void> recordPasswordChanged({
    required String email,
  }) async {
    final now = DateTime.now();

    final item = InAppNotificationItem(
      id: 'pwd_${now.millisecondsSinceEpoch}',
      category: NotificationCategory.security,
      title: 'Password Changed Successfully',
      message:
          'The password for $email was successfully updated. If you did not make this change, please review your security settings immediately.',
      timestamp: now,
      isRead: false,
      metadata: {
        'type': 'password_change',
        'email': email,
        'device': _getDeviceName(),
        'isAlert': true,
        'status': 'Updated',
      },
    );

    _notifications.insert(0, item);
    notifyListeners();
    await _saveToDisk();
  }

  /// 🚀 Record App Update Available
  Future<void> recordAppUpdate(AppUpdateModel update) async {
    final updateId = 'update_${update.version}';
    final notes = update.cleanNotesLines;

    // Check if update card already exists for this version
    final existingIdx = _notifications.indexWhere((n) => n.id == updateId);

    final item = InAppNotificationItem(
      id: updateId,
      category: NotificationCategory.update,
      title: 'App Update Available: v${update.version}',
      message: notes.isNotEmpty
          ? notes.first
          : 'A new version of CNEVOZ Streams is available for direct download and install.',
      timestamp: update.publishedAt,
      isRead: false,
      metadata: {
        'version': update.version,
        'tagName': update.tagName,
        'fileSizeBytes': update.fileSizeBytes,
        'formattedSize': update.formattedSize,
        'downloadUrl': update.downloadUrl,
        'downloadFileName': update.downloadFileName,
        'isMandatory': update.isMandatory,
        'notes': notes,
      },
    );

    if (existingIdx != -1) {
      _notifications[existingIdx] = item;
    } else {
      _notifications.insert(0, item);
    }

    notifyListeners();
    await _saveToDisk();
  }

  /// 📢 Record System Notice / Announcement
  Future<void> recordSystemNotice({
    required String title,
    required String message,
    Map<String, dynamic>? metadata,
  }) async {
    final now = DateTime.now();
    final item = InAppNotificationItem(
      id: 'sys_${now.millisecondsSinceEpoch}',
      category: NotificationCategory.system,
      title: title,
      message: message,
      timestamp: now,
      isRead: false,
      metadata: metadata ?? {},
    );

    _notifications.insert(0, item);
    notifyListeners();
    await _saveToDisk();
  }

  /// Mark single notification as read
  Future<void> markAsRead(String id) async {
    final idx = _notifications.indexWhere((n) => n.id == id);
    if (idx != -1 && !_notifications[idx].isRead) {
      _notifications[idx] = _notifications[idx].copyWith(isRead: true);
      notifyListeners();
      await _saveToDisk();
    }
  }

  /// Mark all notifications as read
  Future<void> markAllAsRead() async {
    bool hasUnread = false;
    for (int i = 0; i < _notifications.length; i++) {
      if (!_notifications[i].isRead) {
        _notifications[i] = _notifications[i].copyWith(isRead: true);
        hasUnread = true;
      }
    }
    if (hasUnread) {
      notifyListeners();
      await _saveToDisk();
    }
  }

  /// Delete single notification
  Future<void> deleteNotification(String id) async {
    _notifications.removeWhere((n) => n.id == id);
    notifyListeners();
    await _saveToDisk();
  }

  /// Clear all notifications (leaves default welcome)
  Future<void> clearAll() async {
    _notifications.clear();
    notifyListeners();
    await _saveToDisk();
  }
}

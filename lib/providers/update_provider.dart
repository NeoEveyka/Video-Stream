import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import '../models/app_update_model.dart';
import '../services/app_update_service.dart';
import '../services/in_app_notification_store.dart';
import '../utils/constants.dart';

enum UpdateProcessState {
  idle,
  checking,
  upToDate,
  updateAvailable,
  downloading,
  downloadCompleted,
  installing,
  error,
}

class UpdateProvider extends ChangeNotifier {
  UpdateProcessState _state = UpdateProcessState.idle;
  AppUpdateModel? _latestUpdate;

  double _downloadProgress = 0.0;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String _speedText = '0 KB/s';
  String _timeRemaining = '--';
  String? _downloadedFilePath;
  String? _errorMessage;
  DateTime? _lastCheckedTime;
  bool _autoCheckEnabled = true;

  // Getters
  UpdateProcessState get state => _state;
  AppUpdateModel? get latestUpdate => _latestUpdate;
  double get downloadProgress => _downloadProgress;
  int get receivedBytes => _receivedBytes;
  int get totalBytes => _totalBytes;
  String get speedText => _speedText;
  String get timeRemaining => _timeRemaining;
  String? get downloadedFilePath => _downloadedFilePath;
  String? get errorMessage => _errorMessage;
  DateTime? get lastCheckedTime => _lastCheckedTime;
  bool get autoCheckEnabled => _autoCheckEnabled;
  bool get isDownloading => _state == UpdateProcessState.downloading;
  bool get isChecking => _state == UpdateProcessState.checking;
  bool get isUpdateAvailable => _state == UpdateProcessState.updateAvailable;
  bool get isUpToDate => _state == UpdateProcessState.upToDate;
  bool get isDownloadCompleted => _state == UpdateProcessState.downloadCompleted;

  String get currentVersion => AppConstants.appVersion;

  UpdateProvider() {
    _init();
  }

  Future<void> _init() async {
    _lastCheckedTime = await AppUpdateService.instance.getLastCheckTime();
    _autoCheckEnabled = await AppUpdateService.instance.isAutoCheckEnabled();
    notifyListeners();
  }

  /// Check for latest updates
  Future<AppUpdateModel?> checkForUpdates({bool force = true}) async {
    _state = UpdateProcessState.checking;
    _errorMessage = null;
    notifyListeners();

    try {
      final update = await AppUpdateService.instance.checkForUpdate(force: force);
      _lastCheckedTime = DateTime.now();

      if (update != null) {
        _latestUpdate = update;
        unawaited(InAppNotificationStore.instance.recordAppUpdate(update));
        // Check if an installer for this update is already cached on the device
        final cachedPath = await AppUpdateService.instance.getCachedInstallerPath(update);
        if (cachedPath != null) {
          _downloadedFilePath = cachedPath;
          _downloadProgress = 1.0;
          _state = UpdateProcessState.downloadCompleted;
        } else {
          _state = UpdateProcessState.updateAvailable;
        }
        notifyListeners();
        return update;
      } else {
        _latestUpdate = null;
        _state = UpdateProcessState.upToDate;
        notifyListeners();
        return null;
      }
    } catch (e) {
      _errorMessage = e.toString();
      _state = UpdateProcessState.error;
      notifyListeners();
      return null;
    }
  }

  /// Start downloading direct APK / Binary
  Future<void> startDownload({AppUpdateModel? customUpdate}) async {
    final targetUpdate = customUpdate ?? _latestUpdate;
    if (targetUpdate == null) {
      _errorMessage = "No update information available to download.";
      _state = UpdateProcessState.error;
      notifyListeners();
      return;
    }

    _latestUpdate = targetUpdate;
    _state = UpdateProcessState.downloading;
    _downloadProgress = 0.0;
    _receivedBytes = 0;
    _totalBytes = targetUpdate.fileSizeBytes;
    _speedText = '0 KB/s';
    _timeRemaining = 'Starting...';
    _errorMessage = null;
    notifyListeners();

    await AppUpdateService.instance.downloadAndInstall(
      update: targetUpdate,
      onProgress: (progress, received, total, speed, remaining) {
        _downloadProgress = progress;
        _receivedBytes = received;
        _totalBytes = total;
        _speedText = speed;
        _timeRemaining = remaining;
        notifyListeners();
      },
      onError: (err) {
        _errorMessage = err;
        _state = UpdateProcessState.error;
        notifyListeners();
      },
      onComplete: (filePath) {
        _downloadedFilePath = filePath;
        _downloadProgress = 1.0;
        _state = UpdateProcessState.downloadCompleted;
        notifyListeners();
      },
    );
  }

  /// Cancel current in-progress download
  void cancelDownload() {
    AppUpdateService.instance.cancelDownload();
    _state = _latestUpdate != null ? UpdateProcessState.updateAvailable : UpdateProcessState.idle;
    _downloadProgress = 0.0;
    _speedText = '0 KB/s';
    _timeRemaining = '--';
    notifyListeners();
  }

  /// Trigger direct install of downloaded APK
  Future<bool> installDownloadedUpdate() async {
    if (_downloadedFilePath == null || _downloadedFilePath!.isEmpty) {
      if (_latestUpdate != null) {
        final cached = await AppUpdateService.instance.getCachedInstallerPath(_latestUpdate!);
        if (cached != null) {
          _downloadedFilePath = cached;
        }
      }
    }

    if (_downloadedFilePath != null && File(_downloadedFilePath!).existsSync()) {
      _state = UpdateProcessState.installing;
      notifyListeners();
      final ok = await AppUpdateService.instance.installDownloadedUpdate(_downloadedFilePath!);
      _state = UpdateProcessState.downloadCompleted;
      notifyListeners();
      return ok;
    } else {
      _errorMessage = "Downloaded file could not be found. Please download again.";
      _state = UpdateProcessState.error;
      notifyListeners();
      return false;
    }
  }

  /// Set and download custom direct link
  Future<void> downloadFromDirectLink(String directUrl, {String? version}) async {
    if (directUrl.trim().isEmpty) return;

    final customModel = AppUpdateModel.fromDirectLink(
      directUrl: directUrl.trim(),
      version: version,
      title: "CNEVOZ Direct APK Update",
    );

    await startDownload(customUpdate: customModel);
  }

  /// Toggle Auto-Check preference
  Future<void> toggleAutoCheck(bool enabled) async {
    _autoCheckEnabled = enabled;
    await AppUpdateService.instance.setAutoCheckEnabled(enabled);
    notifyListeners();
  }

  /// Ignore this update version
  Future<void> ignoreCurrentUpdate() async {
    if (_latestUpdate != null) {
      await AppUpdateService.instance.ignoreVersion(_latestUpdate!.version);
      _latestUpdate = null;
      _state = UpdateProcessState.idle;
      notifyListeners();
    }
  }

  /// Reset state to idle
  void reset() {
    _state = UpdateProcessState.idle;
    _errorMessage = null;
    notifyListeners();
  }
}

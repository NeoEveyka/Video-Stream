import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/app_update_model.dart';
import '../utils/constants.dart';

class AppUpdateService {
  static final AppUpdateService instance = AppUpdateService._internal();
  AppUpdateService._internal();

  static const String _ignoredVersionKey = 'ev_ignored_update_version';
  static const String _lastCheckTimeKey = 'ev_last_update_check_time';
  static const String _autoCheckEnabledKey = 'ev_auto_check_updates_enabled';

  AppUpdateModel? _cachedUpdate;
  AppUpdateModel? get latestAvailableUpdate => _cachedUpdate;

  http.Client? _activeClient;
  bool _isCancelled = false;

  /// Compares semantic versions e.g. "1.0.1" > "1.0.0" -> true
  static bool isVersionNewer(String currentVersion, String newVersion) {
    try {
      final curParts = currentVersion
          .replaceAll(RegExp(r'[^0-9.]'), '')
          .split('.')
          .map((e) => int.tryParse(e) ?? 0)
          .toList();
      final newParts = newVersion
          .replaceAll(RegExp(r'[^0-9.]'), '')
          .split('.')
          .map((e) => int.tryParse(e) ?? 0)
          .toList();

      while (curParts.length < 3) {
        curParts.add(0);
      }
      while (newParts.length < 3) {
        newParts.add(0);
      }

      for (int i = 0; i < 3; i++) {
        if (newParts[i] > curParts[i]) return true;
        if (newParts[i] < curParts[i]) return false;
      }
      return false;
    } catch (e) {
      debugPrint("Version compare error: $e");
      return false;
    }
  }

  /// Get last checked timestamp
  Future<DateTime?> getLastCheckTime() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ms = prefs.getInt(_lastCheckTimeKey);
      if (ms != null && ms > 0) {
        return DateTime.fromMillisecondsSinceEpoch(ms);
      }
    } catch (_) {}
    return null;
  }

  /// Auto check preference
  Future<bool> isAutoCheckEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_autoCheckEnabledKey) ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> setAutoCheckEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoCheckEnabledKey, enabled);
  }

  /// Check GitHub Releases REST API for any newly published version
  Future<AppUpdateModel?> checkForUpdate({bool force = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_lastCheckTimeKey, DateTime.now().millisecondsSinceEpoch);

      final uri = Uri.parse(AppConstants.githubReleasesApiUrl);
      final response = await http.get(
        uri,
        headers: {
          'Accept': 'application/vnd.github.v3+json',
          'User-Agent': 'EV-App-Updater/${AppConstants.appVersion}',
        },
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final update = AppUpdateModel.fromGithubRelease(data);

        final isNewer = isVersionNewer(AppConstants.appVersion, update.version);
        final isIgnored = !force && (prefs.getString(_ignoredVersionKey) == update.version);

        if (isNewer && !isIgnored) {
          _cachedUpdate = update;
          return update;
        } else {
          _cachedUpdate = null;
          return null;
        }
      } else if (response.statusCode == 404) {
        debugPrint("No GitHub releases found for ${AppConstants.githubOwner}/${AppConstants.githubRepo}");
        return null;
      } else {
        debugPrint("GitHub Releases API returned status: ${response.statusCode}");
        return null;
      }
    } catch (e) {
      debugPrint("Check for updates error: $e");
      return null;
    }
  }

  /// Check if an installer file for this update is already cached locally
  Future<String?> getCachedInstallerPath(AppUpdateModel update) async {
    try {
      Directory dir;
      if (Platform.isAndroid) {
        dir = (await getExternalStorageDirectory()) ?? (await getTemporaryDirectory());
      } else if (Platform.isWindows) {
        dir = (await getDownloadsDirectory()) ?? (await getTemporaryDirectory());
      } else {
        dir = await getTemporaryDirectory();
      }

      final safeName = update.downloadFileName.isNotEmpty
          ? update.downloadFileName
          : (Platform.isAndroid ? "CNEVOZ-v${update.version}.apk" : "CNEVOZ-v${update.version}.exe");

      final file = File('${dir.path}/$safeName');
      if (await file.exists()) {
        final size = await file.length();
        if (size > 1024 * 50) { // At least 50KB
          return file.path;
        }
      }
    } catch (_) {}
    return null;
  }

  /// Ignore a version so user won't be prompted automatically again for this specific version
  Future<void> ignoreVersion(String version) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_ignoredVersionKey, version);
  }

  /// Cancel any active download
  void cancelDownload() {
    _isCancelled = true;
    _activeClient?.close();
    _activeClient = null;
  }

  /// Download the binary (.apk on Android / .exe on Windows) with live streaming progress & trigger install
  Future<void> downloadAndInstall({
    required AppUpdateModel update,
    required void Function(double progress, int receivedBytes, int totalBytes, String speedText, String timeRemaining) onProgress,
    required void Function(String error) onError,
    required void Function(String filePath) onComplete,
  }) async {
    _isCancelled = false;
    _activeClient?.close();
    _activeClient = http.Client();

    try {
      if (!update.hasDirectBinary || update.downloadUrl.isEmpty) {
        // Fallback to web browser release page
        await launchUrl(
          Uri.parse(update.releaseWebUrl),
          mode: LaunchMode.externalApplication,
        );
        onComplete(update.releaseWebUrl);
        return;
      }

      final request = http.Request('GET', Uri.parse(update.downloadUrl));
      request.headers['User-Agent'] = 'EV-App-Updater/${AppConstants.appVersion}';

      final response = await _activeClient!.send(request);

      if (response.statusCode != 200 && response.statusCode != 302) {
        onError("Download server returned HTTP ${response.statusCode}");
        return;
      }

      final totalBytes = response.contentLength ?? update.fileSizeBytes;

      // Prepare local destination file
      Directory targetDir;
      if (Platform.isAndroid) {
        targetDir = (await getExternalStorageDirectory()) ?? (await getTemporaryDirectory());
      } else if (Platform.isWindows) {
        targetDir = (await getDownloadsDirectory()) ?? (await getTemporaryDirectory());
      } else {
        targetDir = await getTemporaryDirectory();
      }

      final safeName = update.downloadFileName.isNotEmpty
          ? update.downloadFileName
          : (Platform.isAndroid ? "CNEVOZ-v${update.version}.apk" : "CNEVOZ-v${update.version}.exe");

      final targetFile = File('${targetDir.path}/$safeName');
      if (await targetFile.exists()) {
        try {
          await targetFile.delete();
        } catch (_) {}
      }

      final sink = targetFile.openWrite();
      int receivedBytes = 0;
      int lastTime = DateTime.now().millisecondsSinceEpoch;
      int lastBytes = 0;
      String speedText = '0 KB/s';
      String timeRemaining = '--';

      try {
        await response.stream.listen(
          (chunk) {
            if (_isCancelled) {
              sink.close();
              throw 'Download cancelled by user';
            }

            sink.add(chunk);
            receivedBytes += chunk.length;

            final now = DateTime.now().millisecondsSinceEpoch;
            if (now - lastTime >= 400) {
              final durationSec = (now - lastTime) / 1000.0;
              final bytesDelta = receivedBytes - lastBytes;
              final bps = durationSec > 0 ? bytesDelta / durationSec : 0.0;

              if (bps >= 1024 * 1024) {
                speedText = "${(bps / (1024 * 1024)).toStringAsFixed(1)} MB/s";
              } else {
                speedText = "${(bps / 1024).toStringAsFixed(0)} KB/s";
              }

              if (totalBytes > receivedBytes && bps > 0) {
                final remainingSec = ((totalBytes - receivedBytes) / bps).ceil();
                if (remainingSec < 60) {
                  timeRemaining = "$remainingSec sec left";
                } else {
                  final mins = (remainingSec / 60).floor();
                  final secs = remainingSec % 60;
                  timeRemaining = "${mins}m ${secs}s left";
                }
              }

              lastTime = now;
              lastBytes = receivedBytes;
            }

            final progress = totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;
            onProgress(progress, receivedBytes, totalBytes, speedText, timeRemaining);
          },
          cancelOnError: true,
        ).asFuture();
      } finally {
        await sink.flush();
        await sink.close();
      }

      if (_isCancelled) {
        if (await targetFile.exists()) {
          try {
            await targetFile.delete();
          } catch (_) {}
        }
        onError("Download was cancelled");
        return;
      }

      _activeClient?.close();
      _activeClient = null;

      // Verify downloaded file size
      if (await targetFile.exists()) {
        final actualSize = await targetFile.length();
        if (actualSize == 0) {
          onError("Downloaded file is empty");
          return;
        }
      }

      onComplete(targetFile.path);

      // Launch the installation automatically
      await installDownloadedUpdate(targetFile.path);
    } catch (e) {
      debugPrint("Download and install error: $e");
      if (!_isCancelled) {
        onError(e.toString());
      }
    } finally {
      _activeClient?.close();
      _activeClient = null;
    }
  }

  /// Launch OS package installer / executable
  Future<bool> installDownloadedUpdate(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        debugPrint("Installer file does not exist: $filePath");
        return false;
      }

      if (Platform.isAndroid) {
        // Request install permission on Android 8.0+ if needed
        try {
          final status = await Permission.requestInstallPackages.status;
          if (status.isDenied) {
            await Permission.requestInstallPackages.request();
          }
        } catch (e) {
          debugPrint("Install permission check error: $e");
        }

        // Open APK via OpenFilex with explicit mime-type
        final result = await OpenFilex.open(
          filePath,
          type: 'application/vnd.android.package-archive',
        );
        debugPrint("OpenFilex install result: ${result.type} - ${result.message}");
        return result.type == ResultType.done;
      } else if (Platform.isWindows) {
        // Run Windows installer / executable directly
        await Process.run(filePath, [], runInShell: true);
        return true;
      } else {
        final result = await OpenFilex.open(filePath);
        return result.type == ResultType.done;
      }
    } catch (e) {
      debugPrint("Error launching update installer: $e");
      return false;
    }
  }
}

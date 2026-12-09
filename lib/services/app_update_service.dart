import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/app_update_model.dart';
import '../utils/constants.dart';
import 'cloudflare_db_service.dart';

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

  /// Compares semantic versions e.g. "1.4.0" vs "1.4.8".
  /// Returns:
  ///   < 0 if v1 < v2
  ///   == 0 if v1 == v2
  ///   > 0 if v1 > v2
  static int compareVersions(String v1, String v2) {
    try {
      List<int> parseParts(String v) {
        String clean = v.trim();
        if (clean.toLowerCase().startsWith('v')) {
          clean = clean.substring(1).trim();
        }
        if (clean.contains('+')) {
          clean = clean.split('+').first.trim();
        }
        final parts = clean
            .split('.')
            .map((e) => int.tryParse(e.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
            .toList();
        while (parts.length < 3) {
          parts.add(0);
        }
        return parts;
      }

      final p1 = parseParts(v1);
      final p2 = parseParts(v2);

      final maxLen = p1.length > p2.length ? p1.length : p2.length;
      for (int i = 0; i < maxLen; i++) {
        final val1 = i < p1.length ? p1[i] : 0;
        final val2 = i < p2.length ? p2[i] : 0;
        if (val1 < val2) return -1;
        if (val1 > val2) return 1;
      }
      return 0;
    } catch (e) {
      debugPrint("Version compare error: $e");
      return 0;
    }
  }

  /// Returns true if newVersion is strictly higher than currentVersion
  static bool isVersionNewer(String currentVersion, String newVersion) {
    return compareVersions(currentVersion, newVersion) < 0;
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

  static const MethodChannel _platformChannel =
      MethodChannel('video.play.in.link_saver/media_scanner');

  Future<String> _resolveInstalledVersion() async {
    if (!kIsWeb && Platform.isAndroid) {
      try {
        final v = await _platformChannel
            .invokeMethod<String>('getAppVersion')
            .timeout(const Duration(seconds: 2));
        if (v != null && v.trim().isNotEmpty) {
          return v.trim();
        }
      } catch (_) {}
    }
    return AppConstants.appVersion;
  }

  /// Check remote version requirement from Cloudflare DB + GitHub Releases API
  Future<AppUpdateModel?> checkForUpdate({bool force = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_lastCheckTimeKey, DateTime.now().millisecondsSinceEpoch);

      final String currentVersion = await _resolveInstalledVersion();

      // 1. Fetch Remote Admin Settings from Cloudflare D1
      Map<String, String> remoteSettings = {};
      try {
        remoteSettings = await CloudflareDbService.instance.getAppSettings();
      } catch (e) {
        debugPrint("Cloudflare settings fetch error: $e");
      }

      final String minVersion = (remoteSettings['min_version_required'] ?? '').trim();
      final String remoteLatest = (remoteSettings['latest_version'] ?? '').trim();
      final String customDownloadUrl = (remoteSettings['app_update_url'] ?? '').trim();
      final String customTitle = (remoteSettings['app_update_title'] ?? '').trim();
      final String customNotes = (remoteSettings['app_update_notes'] ?? '').trim();
      final bool forceUpdateAll = (remoteSettings['force_update_all'] ?? '').trim().toLowerCase() == 'true';

      // 2. Fetch GitHub Releases info (as fallback or supplement)
      AppUpdateModel? githubUpdate;
      try {
        final uri = Uri.parse(AppConstants.githubReleasesApiUrl);
        final response = await http.get(
          uri,
          headers: {
            'Accept': 'application/vnd.github.v3+json',
            'User-Agent': 'EV-App-Updater/$currentVersion',
          },
        ).timeout(const Duration(seconds: 8));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          githubUpdate = AppUpdateModel.fromGithubRelease(data);
        }
      } catch (e) {
        debugPrint("GitHub Releases API check error: $e");
      }

      // 3. Resolve target version to compare against
      // Compare both GitHub release tag and remote admin setting, choosing the highest available
      String targetVersion = currentVersion;
      if (remoteLatest.isNotEmpty && compareVersions(targetVersion, remoteLatest) < 0) {
        targetVersion = remoteLatest;
      }
      if (githubUpdate != null && compareVersions(targetVersion, githubUpdate.version) < 0) {
        targetVersion = githubUpdate.version;
      }

      // If minVersion is specified and targetVersion is lower than minVersion, bump targetVersion to minVersion
      if (minVersion.isNotEmpty && compareVersions(targetVersion, minVersion) < 0) {
        targetVersion = minVersion;
      }

      // 4. Resolve download URL & package info
      // Prefer direct binary download asset from GitHub release if available
      String downloadUrl = (githubUpdate != null && githubUpdate.hasDirectBinary && githubUpdate.downloadUrl.isNotEmpty)
          ? githubUpdate.downloadUrl
          : (customDownloadUrl.isNotEmpty
              ? customDownloadUrl
              : (githubUpdate?.downloadUrl ?? AppConstants.githubReleasesWebUrl));

      String downloadFileName = githubUpdate?.downloadFileName ??
          (Platform.isAndroid ? 'CNEVOZ-v$targetVersion.apk' : 'CNEVOZ-v$targetVersion.exe');
      int fileSizeBytes = githubUpdate?.fileSizeBytes ?? 0;
      bool hasDirectBinary = (githubUpdate?.hasDirectBinary ?? false) ||
          downloadUrl.toLowerCase().contains('.apk') ||
          downloadUrl.toLowerCase().contains('.exe');

      // 5. Version comparisons:
      // A. Force update: is currentVersion strictly below minVersion?
      final bool isBelowMinRequirement = minVersion.isNotEmpty &&
          compareVersions(currentVersion, minVersion) < 0;

      final bool isMandatory = isBelowMinRequirement ||
          forceUpdateAll ||
          (githubUpdate?.isMandatory ?? false);

      // B. Is there a newer version available?
      final bool hasNewerVersion = compareVersions(currentVersion, targetVersion) < 0;

      // Needs update if either below minimum requirement OR a newer version is available
      final bool needsUpdate = isBelowMinRequirement || hasNewerVersion;

      if (!needsUpdate) {
        _cachedUpdate = null;
        return null;
      }

      // If update is optional (not mandatory), check if user skipped it
      final bool isIgnored = !force && !isMandatory &&
          (prefs.getString(_ignoredVersionKey) == targetVersion);

      if (isIgnored) {
        _cachedUpdate = null;
        return null;
      }

      // 6. Resolve Title and Notes
      String title;
      if (customTitle.isNotEmpty) {
        title = customTitle;
      } else if (isMandatory) {
        title = "Mandatory Update Required ⚠️";
      } else {
        title = githubUpdate?.title ?? "CNEVOZ Update Available (v$targetVersion)";
      }

      String releaseNotes;
      if (customNotes.isNotEmpty) {
        releaseNotes = customNotes;
      } else if (isBelowMinRequirement) {
        releaseNotes =
            "A critical app update is required to continue using CNEVOZ.\n"
            "• Minimum required version: v$minVersion\n"
            "• Your installed version: v$currentVersion\n"
            "• Enhanced playback engines & stability improvements.";
      } else {
        releaseNotes = githubUpdate?.releaseNotes ??
            "New version $targetVersion brings stability improvements and new streaming features.";
      }

      final resolved = AppUpdateModel(
        version: targetVersion,
        tagName: 'v$targetVersion',
        title: title,
        releaseNotes: releaseNotes,
        publishedAt: githubUpdate?.publishedAt ?? DateTime.now(),
        downloadUrl: downloadUrl,
        downloadFileName: downloadFileName,
        fileSizeBytes: fileSizeBytes,
        releaseWebUrl: githubUpdate?.releaseWebUrl ?? downloadUrl,
        hasDirectBinary: hasDirectBinary,
        isMandatory: isMandatory,
        minSupportedVersion: minVersion.isNotEmpty ? minVersion : null,
      );

      _cachedUpdate = resolved;
      return resolved;
    } catch (e) {
      debugPrint("Check for updates error: $e");
      return null;
    }
  }

  /// Build a version-scoped local installer filename so older cached APKs
  /// (e.g. `app-arm64-v8a-release.apk` from v1.6.2) never collide with a new release.
  String _buildVersionedFileName(AppUpdateModel update) {
    final safeVer = update.version.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final baseName = update.downloadFileName.isNotEmpty
        ? update.downloadFileName
        : (Platform.isAndroid ? "CNEVOZ.apk" : "CNEVOZ.exe");
    if (safeVer.isEmpty) return baseName;
    if (baseName.contains(safeVer)) return baseName;
    return 'v${safeVer}_$baseName';
  }

  /// Remove stale installer APKs/EXEs from previous versions in the update cache dir.
  Future<void> _cleanupStaleInstallers(Directory dir, String keepFileName) async {
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is File) {
          final name = entity.uri.pathSegments.isNotEmpty
              ? entity.uri.pathSegments.last
              : '';
          if (name == keepFileName) continue;
          if (name.endsWith('.apk') || name.endsWith('.exe')) {
            try {
              await entity.delete();
            } catch (_) {}
          }
        }
      }
    } catch (_) {}
  }

  /// Check if an installer file for this exact update version is already cached locally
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

      final safeName = _buildVersionedFileName(update);
      final file = File('${dir.path}/$safeName');
      if (await file.exists()) {
        final size = await file.length();
        final expectedSize = update.fileSizeBytes;
        final sizeMatches = expectedSize > 0
            ? (size == expectedSize)
            : (size > 1024 * 50);
        if (sizeMatches) {
          return file.path;
        }
        // Partial, corrupt, or mismatched installer -> delete it
        try {
          await file.delete();
        } catch (_) {}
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

      http.StreamedResponse response;
      Uri currentUri = Uri.parse(update.downloadUrl);
      int redirectCount = 0;

      while (true) {
        final request = http.Request('GET', currentUri);
        request.headers['User-Agent'] = 'EV-App-Updater/${AppConstants.appVersion}';
        request.followRedirects = true;
        request.maxRedirects = 10;

        response = await _activeClient!.send(request);

        if ([301, 302, 303, 307, 308].contains(response.statusCode) &&
            response.headers.containsKey('location')) {
          redirectCount++;
          if (redirectCount > 10) {
            onError("Too many download redirects");
            return;
          }
          final loc = response.headers['location']!;
          currentUri = Uri.parse(loc).isAbsolute ? Uri.parse(loc) : currentUri.resolve(loc);
          continue;
        }
        break;
      }

      if (response.statusCode != 200) {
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

      final safeName = _buildVersionedFileName(update);
      await _cleanupStaleInstallers(targetDir, safeName);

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
        if (actualSize < 1024 * 100) { // Below 100 KB is incomplete/failed
          onError("Downloaded APK file is incomplete or invalid ($actualSize bytes)");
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
          if (!status.isGranted) {
            final reqResult = await Permission.requestInstallPackages.request();
            debugPrint("RequestInstallPackages result: $reqResult");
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

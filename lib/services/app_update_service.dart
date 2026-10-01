import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/app_update_model.dart';
import '../utils/constants.dart';

class AppUpdateService {
  static final AppUpdateService instance = AppUpdateService._internal();
  AppUpdateService._internal();

  static const String _ignoredVersionKey = 'ev_ignored_update_version';
  static const String _lastCheckTimeKey = 'ev_last_update_check_time';

  AppUpdateModel? _cachedUpdate;
  AppUpdateModel? get latestAvailableUpdate => _cachedUpdate;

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
      ).timeout(const Duration(seconds: 8));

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

  /// Ignore a version so user won't be prompted automatically again for this specific version
  Future<void> ignoreVersion(String version) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_ignoredVersionKey, version);
  }

  /// Download the binary (.apk on Android / .exe on Windows) with live streaming progress & trigger install
  Future<void> downloadAndInstall({
    required AppUpdateModel update,
    required void Function(double progress, int receivedBytes, int totalBytes, String speedText) onProgress,
    required void Function(String error) onError,
    required void Function(String filePath) onComplete,
  }) async {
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

      final client = http.Client();
      final request = http.Request('GET', Uri.parse(update.downloadUrl));
      request.headers['User-Agent'] = 'EV-App-Updater/${AppConstants.appVersion}';

      final response = await client.send(request);

      if (response.statusCode != 200 && response.statusCode != 302) {
        onError("Download server returned HTTP ${response.statusCode}");
        return;
      }

      final totalBytes = response.contentLength ?? update.fileSizeBytes;

      // Prepare local destination file
      Directory tempDir;
      if (Platform.isAndroid) {
        tempDir = (await getExternalStorageDirectory()) ?? (await getTemporaryDirectory());
      } else if (Platform.isWindows) {
        tempDir = (await getDownloadsDirectory()) ?? (await getTemporaryDirectory());
      } else {
        tempDir = await getTemporaryDirectory();
      }

      final safeName = update.downloadFileName.isNotEmpty
          ? update.downloadFileName
          : (Platform.isAndroid ? "EV-v${update.version}.apk" : "EV-v${update.version}.exe");

      final targetFile = File('${tempDir.path}/$safeName');
      if (await targetFile.exists()) {
        await targetFile.delete();
      }

      final sink = targetFile.openWrite();
      int receivedBytes = 0;
      int lastTime = DateTime.now().millisecondsSinceEpoch;
      int lastBytes = 0;
      String speedText = '0 KB/s';

      await response.stream.listen(
        (chunk) {
          sink.add(chunk);
          receivedBytes += chunk.length;

          final now = DateTime.now().millisecondsSinceEpoch;
          if (now - lastTime >= 500) {
            final durationSec = (now - lastTime) / 1000.0;
            final bytesDelta = receivedBytes - lastBytes;
            final bps = durationSec > 0 ? bytesDelta / durationSec : 0.0;
            if (bps >= 1024 * 1024) {
              speedText = "${(bps / (1024 * 1024)).toStringAsFixed(1)} MB/s";
            } else {
              speedText = "${(bps / 1024).toStringAsFixed(0)} KB/s";
            }
            lastTime = now;
            lastBytes = receivedBytes;
          }

          final progress = totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;
          onProgress(progress, receivedBytes, totalBytes, speedText);
        },
        cancelOnError: true,
      ).asFuture();

      await sink.flush();
      await sink.close();
      client.close();

      onComplete(targetFile.path);

      // Launch the installation automatically
      await installDownloadedUpdate(targetFile.path);
    } catch (e) {
      debugPrint("Download and install error: $e");
      onError(e.toString());
    }
  }

  /// Launch OS package installer / executable
  Future<void> installDownloadedUpdate(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        debugPrint("Installer file does not exist: $filePath");
        return;
      }

      if (Platform.isWindows) {
        // Run Windows installer / executable directly
        await Process.run(filePath, [], runInShell: true);
      } else {
        // On Android / other platforms, open via OpenFilex
        final result = await OpenFilex.open(filePath);
        debugPrint("OpenFilex result: ${result.type} - ${result.message}");
      }
    } catch (e) {
      debugPrint("Error launching update installer: $e");
    }
  }
}

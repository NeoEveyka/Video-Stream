import 'dart:io';

class AppUpdateModel {
  final String version;
  final String tagName;
  final String title;
  final String releaseNotes;
  final DateTime publishedAt;
  final String downloadUrl;
  final String downloadFileName;
  final int fileSizeBytes;
  final String releaseWebUrl;
  final bool hasDirectBinary;
  final bool isMandatory;
  final String? minSupportedVersion;

  const AppUpdateModel({
    required this.version,
    required this.tagName,
    required this.title,
    required this.releaseNotes,
    required this.publishedAt,
    required this.downloadUrl,
    required this.downloadFileName,
    required this.fileSizeBytes,
    required this.releaseWebUrl,
    this.hasDirectBinary = false,
    this.isMandatory = false,
    this.minSupportedVersion,
  });

  String get formattedSize {
    if (fileSizeBytes <= 0) return 'Direct Download';
    final mb = fileSizeBytes / (1024 * 1024);
    if (mb >= 1.0) {
      return "${mb.toStringAsFixed(1)} MB";
    }
    final kb = fileSizeBytes / 1024;
    return "${kb.toStringAsFixed(0)} KB";
  }

  String get formattedDate {
    return "${publishedAt.day.toString().padLeft(2, '0')}/${publishedAt.month.toString().padLeft(2, '0')}/${publishedAt.year}";
  }

  List<String> get cleanNotesLines {
    if (releaseNotes.trim().isEmpty) {
      return [
        "Performance optimizations & bug fixes",
        "Improved video stream playback stability",
        "Enhanced in-app download and update experience",
      ];
    }

    final lines = releaseNotes
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('#'))
        .map((l) {
          if (l.startsWith('- ') || l.startsWith('* ') || l.startsWith('• ')) {
            return l.substring(2).trim();
          }
          return l;
        })
        .where((l) => l.isNotEmpty)
        .toList();

    if (lines.isEmpty) {
      return [releaseNotes.trim()];
    }
    return lines;
  }

  factory AppUpdateModel.fromGithubRelease(Map<String, dynamic> json) {
    final tagName = json['tag_name']?.toString().trim() ?? '1.0.0';
    // Clean tag name e.g. "v1.0.1" -> "1.0.1"
    final cleanVersion = tagName.startsWith('v') || tagName.startsWith('V')
        ? tagName.substring(1).trim()
        : tagName;

    final title = json['name']?.toString().trim().isNotEmpty == true
        ? json['name'].toString().trim()
        : "CNEVOZ Version $cleanVersion";

    final body = json['body']?.toString().trim() ?? '';
    final htmlUrl = json['html_url']?.toString().trim() ?? 'https://github.com';

    final isMandatoryUpdate = body.toLowerCase().contains('[force_update]') ||
        body.toLowerCase().contains('[mandatory]') ||
        body.toLowerCase().contains('#force');

    DateTime pubDate = DateTime.now();
    if (json['published_at'] != null) {
      pubDate = DateTime.tryParse(json['published_at'].toString()) ?? DateTime.now();
    }

    String downloadUrl = '';
    String fileName = '';
    int size = 0;
    bool hasBinary = false;

    // Detect appropriate asset for current OS (Android APK vs Windows EXE/ZIP)
    if (json['assets'] is List && (json['assets'] as List).isNotEmpty) {
      final assets = json['assets'] as List;
      final isAndroid = Platform.isAndroid;
      final isWindows = Platform.isWindows;

      Map<String, dynamic>? selectedAsset;

      if (isAndroid) {
        final apkAssets = assets
            .whereType<Map<String, dynamic>>()
            .where((a) => a['name']?.toString().toLowerCase().endsWith('.apk') == true)
            .toList();

        // 1. Prefer arm64-v8a (standard for 99%+ modern Android devices)
        selectedAsset = apkAssets.firstWhere(
          (a) => a['name']?.toString().toLowerCase().contains('arm64-v8a') == true,
          orElse: () => <String, dynamic>{},
        );

        // 2. If no arm64-v8a, prefer universal non-split APK
        if (selectedAsset.isEmpty) {
          selectedAsset = apkAssets.firstWhere(
            (a) {
              final n = a['name']?.toString().toLowerCase() ?? '';
              return !n.contains('v7a') && !n.contains('x86');
            },
            orElse: () => <String, dynamic>{},
          );
        }

        // 3. Fallback to first available APK
        if (selectedAsset.isEmpty && apkAssets.isNotEmpty) {
          selectedAsset = apkAssets.first;
        }

        if (selectedAsset.isEmpty) {
          selectedAsset = null;
        }
      } else if (isWindows) {
        selectedAsset = assets.cast<Map<String, dynamic>>().firstWhere(
          (a) {
            final n = a['name']?.toString().toLowerCase() ?? '';
            return n.endsWith('.exe') || n.endsWith('.msix') || n.endsWith('.zip');
          },
          orElse: () => <String, dynamic>{},
        );
        if (selectedAsset.isEmpty) {
          selectedAsset = null;
        }
      }

      // If no platform-specific match found, fallback to first asset
      if (selectedAsset == null && assets.isNotEmpty) {
        selectedAsset = assets.first as Map<String, dynamic>;
      }

      if (selectedAsset != null) {
        downloadUrl = selectedAsset['browser_download_url']?.toString() ?? '';
        fileName = selectedAsset['name']?.toString() ?? '';
        size = (selectedAsset['size'] as num?)?.toInt() ?? 0;
        hasBinary = downloadUrl.isNotEmpty;
      }
    }

    if (downloadUrl.isEmpty) {
      downloadUrl = htmlUrl;
      fileName = Platform.isAndroid ? "CNEVOZ-v$cleanVersion.apk" : "CNEVOZ-v$cleanVersion.exe";
    }

    return AppUpdateModel(
      version: cleanVersion,
      tagName: tagName,
      title: title,
      releaseNotes: body,
      publishedAt: pubDate,
      downloadUrl: downloadUrl,
      downloadFileName: fileName,
      fileSizeBytes: size,
      releaseWebUrl: htmlUrl,
      hasDirectBinary: hasBinary,
      isMandatory: isMandatoryUpdate,
    );
  }

  factory AppUpdateModel.fromDirectLink({
    required String directUrl,
    String? version,
    String? title,
    String? notes,
  }) {
    final uri = Uri.tryParse(directUrl);
    String fileName = uri?.pathSegments.isNotEmpty == true
        ? uri!.pathSegments.last
        : 'CNEVOZ-Update.apk';
    if (!fileName.endsWith('.apk') && Platform.isAndroid) {
      fileName = '$fileName.apk';
    }

    return AppUpdateModel(
      version: version ?? 'Latest',
      tagName: version != null ? 'v$version' : 'vLatest',
      title: title ?? 'CNEVOZ Direct Update',
      releaseNotes: notes ?? 'Custom direct APK update package.',
      publishedAt: DateTime.now(),
      downloadUrl: directUrl,
      downloadFileName: fileName,
      fileSizeBytes: 0,
      releaseWebUrl: directUrl,
      hasDirectBinary: true,
      isMandatory: false,
    );
  }
}

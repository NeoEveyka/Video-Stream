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
  });

  String get formattedSize {
    if (fileSizeBytes <= 0) return '';
    final mb = fileSizeBytes / (1024 * 1024);
    return "${mb.toStringAsFixed(1)} MB";
  }

  factory AppUpdateModel.fromGithubRelease(Map<String, dynamic> json) {
    final tagName = json['tag_name']?.toString().trim() ?? '1.0.0';
    // Clean tag name e.g. "v1.0.1" -> "1.0.1"
    final cleanVersion = tagName.startsWith('v') || tagName.startsWith('V')
        ? tagName.substring(1).trim()
        : tagName;

    final title = json['name']?.toString().trim().isNotEmpty == true
        ? json['name'].toString().trim()
        : "EV Version $cleanVersion";

    final body = json['body']?.toString().trim() ?? '';
    final htmlUrl = json['html_url']?.toString().trim() ?? 'https://github.com';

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
        selectedAsset = assets.firstWhere(
          (a) => a['name']?.toString().toLowerCase().endsWith('.apk') == true,
          orElse: () => null,
        );
      } else if (isWindows) {
        selectedAsset = assets.firstWhere(
          (a) {
            final n = a['name']?.toString().toLowerCase() ?? '';
            return n.endsWith('.exe') || n.endsWith('.msix') || n.endsWith('.zip');
          },
          orElse: () => null,
        );
      }

      // If no platform-specific match found, fallback to first asset
      selectedAsset ??= assets.first as Map<String, dynamic>;

      downloadUrl = selectedAsset['browser_download_url']?.toString() ?? '';
      fileName = selectedAsset['name']?.toString() ?? '';
      size = (selectedAsset['size'] as num?)?.toInt() ?? 0;
      hasBinary = downloadUrl.isNotEmpty;
    }

    if (downloadUrl.isEmpty) {
      downloadUrl = htmlUrl;
      fileName = "EV-v$cleanVersion";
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
    );
  }
}

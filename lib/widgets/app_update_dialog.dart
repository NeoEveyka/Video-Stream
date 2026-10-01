import 'dart:io';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/app_update_model.dart';
import '../services/app_update_service.dart';
import '../utils/constants.dart';

/// Shows modern glassmorphic in-app update dialog
Future<void> showAppUpdateDialog(
  BuildContext context, {
  required AppUpdateModel update,
  bool isMandatory = false,
}) async {
  return showDialog(
    context: context,
    barrierDismissible: !isMandatory,
    builder: (ctx) => AppUpdateDialog(
      update: update,
      isMandatory: isMandatory,
    ),
  );
}

class AppUpdateDialog extends StatefulWidget {
  final AppUpdateModel update;
  final bool isMandatory;

  const AppUpdateDialog({
    super.key,
    required this.update,
    this.isMandatory = false,
  });

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  bool _isDownloading = false;
  double _progress = 0.0;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String _speedText = '0 KB/s';
  String? _errorMessage;
  bool _isComplete = false;

  void _startDownload() {
    setState(() {
      _isDownloading = true;
      _errorMessage = null;
      _progress = 0.0;
      _isComplete = false;
    });

    AppUpdateService.instance.downloadAndInstall(
      update: widget.update,
      onProgress: (progress, received, total, speed) {
        if (mounted) {
          setState(() {
            _progress = progress;
            _receivedBytes = received;
            _totalBytes = total;
            _speedText = speed;
          });
        }
      },
      onError: (err) {
        if (mounted) {
          setState(() {
            _isDownloading = false;
            _errorMessage = err;
          });
        }
      },
      onComplete: (filePath) {
        if (mounted) {
          setState(() {
            _isDownloading = false;
            _isComplete = true;
          });
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final update = widget.update;
    final formattedSize = update.formattedSize;
    final isAndroid = Platform.isAndroid;
    final isWindows = Platform.isWindows;

    return PopScope(
      canPop: !widget.isMandatory && !_isDownloading,
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 440),
          decoration: BoxDecoration(
            color: const Color(0xFF17212B),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: const Color(0xFF2AABEE).withValues(alpha: 0.35),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.6),
                blurRadius: 30,
                spreadRadius: 4,
                offset: const Offset(0, 8),
              ),
              BoxShadow(
                color: const Color(0xFF2AABEE).withValues(alpha: 0.15),
                blurRadius: 20,
                spreadRadius: 1,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Top Gradient Header ─────────────────────────────────────
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        const Color(0xFF2AABEE).withValues(alpha: 0.25),
                        const Color(0xFF6C5CE7).withValues(alpha: 0.15),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            colors: [Color(0xFF2AABEE), Color(0xFF0088CC)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF2AABEE).withValues(alpha: 0.4),
                              blurRadius: 12,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.system_update_alt_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              "New Update Available! 🚀",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16.5,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.3,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    "v${AppConstants.appVersion}",
                                    style: const TextStyle(
                                      color: Colors.white60,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 6),
                                  child: Icon(Icons.arrow_forward_rounded, color: Color(0xFF2AABEE), size: 14),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF2AABEE).withValues(alpha: 0.25),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: const Color(0xFF2AABEE),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Text(
                                    "v${update.version}",
                                    style: const TextStyle(
                                      color: Color(0xFF2AABEE),
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (!widget.isMandatory && !_isDownloading)
                        IconButton(
                          icon: const Icon(Icons.close_rounded, color: Colors.white60, size: 20),
                          onPressed: () => Navigator.pop(context),
                        ),
                    ],
                  ),
                ),

                const Divider(height: 1, thickness: 1, color: Color(0xFF232E3C)),

                // ── Body Content: Changelog / Progress ──────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Release Title & File Info Row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              update.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (formattedSize.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: const Color(0xFF10B981).withValues(alpha: 0.4),
                                  width: 0.8,
                                ),
                              ),
                              child: Text(
                                formattedSize,
                                style: const TextStyle(
                                  color: Color(0xFF10B981),
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // What's New Box
                      if (update.releaseNotes.isNotEmpty) ...[
                        const Text(
                          "What's New in this Version:",
                          style: TextStyle(
                            color: Color(0xFF8E9BAE),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          constraints: const BoxConstraints(maxHeight: 140),
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0E1621),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
                          ),
                          child: SingleChildScrollView(
                            child: Text(
                              update.releaseNotes,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12.5,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],

                      // Downloading Progress State
                      if (_isDownloading) ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              "Downloading update (${(_progress * 100).toStringAsFixed(0)}%)...",
                              style: const TextStyle(
                                color: Color(0xFF2AABEE),
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              _speedText,
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: _progress > 0 ? _progress : null,
                            backgroundColor: const Color(0xFF232E3C),
                            valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF2AABEE)),
                            minHeight: 8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        if (_totalBytes > 0)
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              "${(_receivedBytes / (1024 * 1024)).toStringAsFixed(1)} MB / ${(_totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB",
                              style: const TextStyle(color: Colors.white38, fontSize: 10.5),
                            ),
                          ),
                      ],

                      // Error message if any
                      if (_errorMessage != null) ...[
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.4)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.error_outline_rounded, color: Color(0xFFEF4444), size: 16),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  "Download failed: $_errorMessage",
                                  style: const TextStyle(color: Color(0xFFEF4444), fontSize: 11.5),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],

                      // Complete state
                      if (_isComplete) ...[
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.4)),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.check_circle_outline_rounded, color: Color(0xFF10B981), size: 18),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  "Downloaded! Launching installer...",
                                  style: TextStyle(color: Color(0xFF10B981), fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ],
                  ),
                ),

                const Divider(height: 1, thickness: 1, color: Color(0xFF232E3C)),

                // ── Action Buttons ──────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  child: Row(
                    children: [
                      if (!widget.isMandatory && !_isDownloading) ...[
                        TextButton(
                          onPressed: () {
                            AppUpdateService.instance.ignoreVersion(update.version);
                            Navigator.pop(context);
                          },
                          child: const Text(
                            "Later",
                            style: TextStyle(color: Color(0xFF8E9BAE), fontSize: 13),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],

                      // GitHub link fallback button
                      IconButton(
                        tooltip: "View on GitHub",
                        icon: const Icon(Icons.open_in_new_rounded, color: Colors.white54, size: 18),
                        onPressed: () => launchUrl(Uri.parse(update.releaseWebUrl), mode: LaunchMode.externalApplication),
                      ),

                      const Spacer(),

                      // Primary Action: Download & Install
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2AABEE),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          elevation: 3,
                          shadowColor: const Color(0xFF2AABEE).withValues(alpha: 0.4),
                        ),
                        icon: _isDownloading
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : Icon(
                                _isComplete
                                    ? Icons.install_mobile_rounded
                                    : (isAndroid
                                        ? Icons.download_rounded
                                        : (isWindows ? Icons.system_update_rounded : Icons.open_in_browser_rounded)),
                                size: 18,
                              ),
                        label: Text(
                          _isDownloading
                              ? "Downloading..."
                              : (_isComplete ? "Install Again" : "Update Now"),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                        ),
                        onPressed: _isDownloading ? null : _startDownload,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

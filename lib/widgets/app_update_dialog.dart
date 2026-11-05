import 'package:flutter/material.dart';
import '../models/app_update_model.dart';
import '../services/app_update_service.dart';
import '../utils/constants.dart';
import '../views/profile/sub_screens/app_update_screen.dart';

/// Shows modern glassmorphic in-app update dialog
Future<void> showAppUpdateDialog(
  BuildContext context, {
  required AppUpdateModel update,
  bool isMandatory = false,
}) async {
  final bool effectiveMandatory = isMandatory || update.isMandatory;
  return showDialog(
    context: context,
    barrierDismissible: !effectiveMandatory,
    builder: (ctx) => AppUpdateDialog(
      update: update,
      isMandatory: effectiveMandatory,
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
  String _timeRemaining = '--';
  String? _errorMessage;
  bool _isComplete = false;
  String? _downloadedFilePath;

  @override
  void initState() {
    super.initState();
    _checkExistingCache();
  }

  Future<void> _checkExistingCache() async {
    final cached = await AppUpdateService.instance.getCachedInstallerPath(widget.update);
    if (cached != null && mounted) {
      setState(() {
        _downloadedFilePath = cached;
        _isComplete = true;
      });
    }
  }

  void _startDownload() {
    setState(() {
      _isDownloading = true;
      _errorMessage = null;
      _progress = 0.0;
      _isComplete = false;
    });

    AppUpdateService.instance.downloadAndInstall(
      update: widget.update,
      onProgress: (progress, received, total, speed, remaining) {
        if (mounted) {
          setState(() {
            _progress = progress;
            _receivedBytes = received;
            _totalBytes = total;
            _speedText = speed;
            _timeRemaining = remaining;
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
            _downloadedFilePath = filePath;
          });
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final update = widget.update;
    final formattedSize = update.formattedSize;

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
              color: widget.isMandatory
                  ? const Color(0xFFEF4444).withValues(alpha: 0.5)
                  : const Color(0xFF2AABEE).withValues(alpha: 0.35),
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
                color: widget.isMandatory
                    ? const Color(0xFFEF4444).withValues(alpha: 0.2)
                    : const Color(0xFF2AABEE).withValues(alpha: 0.15),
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
                      colors: widget.isMandatory
                          ? [
                              const Color(0xFFDC2626).withValues(alpha: 0.35),
                              const Color(0xFFB45309).withValues(alpha: 0.25),
                            ]
                          : [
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
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: widget.isMandatory
                                ? const [Color(0xFFEF4444), Color(0xFFDC2626)]
                                : const [Color(0xFF2AABEE), Color(0xFF0088CC)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (widget.isMandatory
                                      ? const Color(0xFFEF4444)
                                      : const Color(0xFF2AABEE))
                                  .withValues(alpha: 0.4),
                              blurRadius: 12,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                        child: Center(
                          child: Icon(
                            widget.isMandatory
                                ? Icons.warning_amber_rounded
                                : Icons.system_update_alt_rounded,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.isMandatory
                                  ? (update.title.isNotEmpty ? update.title : "Action Required: Update ⚠️")
                                  : (update.title.isNotEmpty ? update.title : "New Update Available! 🚀"),
                              style: const TextStyle(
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
                                  child: Icon(
                                    Icons.arrow_forward_rounded,
                                    color: Color(0xFF2AABEE),
                                    size: 13,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    color: (widget.isMandatory
                                            ? const Color(0xFFEF4444)
                                            : const Color(0xFF2AABEE))
                                        .withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: (widget.isMandatory
                                              ? const Color(0xFFEF4444)
                                              : const Color(0xFF2AABEE))
                                          .withValues(alpha: 0.5),
                                    ),
                                  ),
                                  child: Text(
                                    "v${update.version}",
                                    style: TextStyle(
                                      color: widget.isMandatory
                                          ? const Color(0xFFFCA5A5)
                                          : const Color(0xFF2AABEE),
                                      fontSize: 11,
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
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                    ],
                  ),
                ),

                // ── Update Content Body ─────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Release title & tags
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              update.title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14.5,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (formattedSize.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                formattedSize,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // What's New Box
                      Container(
                        constraints: const BoxConstraints(maxHeight: 140),
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F1820),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.06),
                          ),
                        ),
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: update.cleanNotesLines.map((line) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 5),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Padding(
                                      padding: EdgeInsets.only(top: 4, right: 6),
                                      child: Icon(
                                        Icons.check_circle_outline_rounded,
                                        size: 12,
                                        color: Color(0xFF2AABEE),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        line,
                                        style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 12,
                                          height: 1.35,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Progress Bar or Error
                      if (_isDownloading) ...[
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  "Downloading APK... ${_speedText.isNotEmpty ? '($_speedText)' : ''}",
                                  style: const TextStyle(
                                    color: Color(0xFF2AABEE),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  "${(_progress * 100).toStringAsFixed(0)}%",
                                  style: const TextStyle(
                                    color: Color(0xFF2AABEE),
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: LinearProgressIndicator(
                                value: _progress > 0 ? _progress : null,
                                minHeight: 8,
                                backgroundColor: Colors.white12,
                                valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF2AABEE)),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  "${(_receivedBytes / (1024 * 1024)).toStringAsFixed(1)} MB / ${_totalBytes > 0 ? (_totalBytes / (1024 * 1024)).toStringAsFixed(1) : '??'} MB",
                                  style: const TextStyle(color: Colors.white60, fontSize: 11),
                                ),
                                if (_timeRemaining.isNotEmpty && _timeRemaining != '--')
                                  Text(
                                    _timeRemaining,
                                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                                  ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                      ] else if (_isComplete) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 18),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  "Download complete! Package is ready to install.",
                                  style: TextStyle(
                                    color: Color(0xFF10B981),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ] else if (_errorMessage != null) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.3)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.error_outline_rounded, color: Color(0xFFEF4444), size: 18),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _errorMessage!,
                                  style: const TextStyle(color: Color(0xFFEF4444), fontSize: 11.5),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // Action Buttons
                      if (_isComplete) ...[
                        ElevatedButton.icon(
                          icon: const Icon(Icons.system_update_rounded, size: 20),
                          label: const Text(
                            "Install Update Now",
                            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            minimumSize: const Size(double.infinity, 46),
                          ),
                          onPressed: () {
                            if (_downloadedFilePath != null) {
                              AppUpdateService.instance.installDownloadedUpdate(_downloadedFilePath!);
                            }
                          },
                        ),
                      ] else ...[
                        ElevatedButton.icon(
                          icon: Icon(
                            _isDownloading ? Icons.downloading_rounded : Icons.download_rounded,
                            size: 19,
                          ),
                          label: Text(
                            _isDownloading ? "Downloading..." : "Download & Install Now",
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: widget.isMandatory ? const Color(0xFFDC2626) : const Color(0xFF2AABEE),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            minimumSize: const Size(double.infinity, 46),
                          ),
                          onPressed: _isDownloading ? null : _startDownload,
                        ),
                      ],
                      const SizedBox(height: 8),

                      if (widget.isMandatory) ...[
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.3)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.lock_rounded, size: 14, color: Color(0xFFF87171)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  update.minSupportedVersion != null
                                      ? "Minimum requirement: v${update.minSupportedVersion}. App update is mandatory."
                                      : "App update is mandatory to continue using CNEVOZ.",
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 11.5, color: Color(0xFFFCA5A5), fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ] else ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            TextButton.icon(
                              icon: const Icon(Icons.open_in_full_rounded, size: 14),
                              label: const Text("Full Update Screen", style: TextStyle(fontSize: 12)),
                              style: TextButton.styleFrom(foregroundColor: const Color(0xFF2AABEE)),
                              onPressed: () {
                                Navigator.of(context).pop();
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const AppUpdateScreen(),
                                  ),
                                );
                              },
                            ),
                            TextButton(
                              style: TextButton.styleFrom(foregroundColor: Colors.white54),
                              onPressed: () {
                                AppUpdateService.instance.ignoreVersion(update.version);
                                Navigator.of(context).pop();
                              },
                              child: const Text("Skip", style: TextStyle(fontSize: 12)),
                            ),
                          ],
                        ),
                      ],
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

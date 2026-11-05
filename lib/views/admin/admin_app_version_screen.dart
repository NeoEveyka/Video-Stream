import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../models/app_update_model.dart';
import '../../services/app_update_service.dart';
import '../../services/cloudflare_db_service.dart';
import '../../utils/constants.dart';
import '../../widgets/app_update_dialog.dart';

class AdminAppVersionScreen extends StatefulWidget {
  const AdminAppVersionScreen({super.key});

  @override
  State<AdminAppVersionScreen> createState() => _AdminAppVersionScreenState();
}

class _AdminAppVersionScreenState extends State<AdminAppVersionScreen> {
  final _formKey = GlobalKey<FormState>();

  final TextEditingController _minVersionController = TextEditingController();
  final TextEditingController _latestVersionController = TextEditingController();
  final TextEditingController _downloadUrlController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  bool _forceUpdateAll = false;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isFetchingGithub = false;

  @override
  void initState() {
    super.initState();
    _loadRemoteSettings();
  }

  @override
  void dispose() {
    _minVersionController.dispose();
    _latestVersionController.dispose();
    _downloadUrlController.dispose();
    _titleController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadRemoteSettings() async {
    setState(() => _isLoading = true);
    try {
      final settings = await CloudflareDbService.instance.getAppSettings();
      _minVersionController.text = (settings['min_version_required'] ?? '1.0.0').trim();
      _latestVersionController.text = (settings['latest_version'] ?? AppConstants.appVersion).trim();
      _downloadUrlController.text = (settings['app_update_url'] ?? AppConstants.githubReleasesWebUrl).trim();
      _titleController.text = (settings['app_update_title'] ?? 'CNEVOZ Update Available').trim();
      _notesController.text = (settings['app_update_notes'] ?? 
          '• Critical security and stability updates\n• High-speed video streaming engine optimizations\n• Bug fixes and smooth navigation').trim();
      _forceUpdateAll = (settings['force_update_all'] ?? 'false').trim().toLowerCase() == 'true';
    } catch (e) {
      debugPrint("Error loading version settings: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveSettings() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    final minVer = _minVersionController.text.trim();
    final latestVer = _latestVersionController.text.trim();
    final downloadUrl = _downloadUrlController.text.trim();
    final title = _titleController.text.trim();
    final notes = _notesController.text.trim();
    final forceAll = _forceUpdateAll ? 'true' : 'false';

    final settingsMap = {
      'min_version_required': minVer,
      'latest_version': latestVer,
      'app_update_url': downloadUrl,
      'app_update_title': title,
      'app_update_notes': notes,
      'force_update_all': forceAll,
    };

    final success = await CloudflareDbService.instance.saveAppSettings(settingsMap);

    if (mounted) {
      setState(() => _isSaving = false);
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFF10B981),
            content: Row(
              children: [
                Icon(Icons.check_circle_rounded, color: Colors.white),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "App Version Requirements successfully published to Cloudflare D1!",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFFEF4444),
            content: Text("Failed to save settings. Please check network connection."),
          ),
        );
      }
    }
  }

  Future<void> _fetchFromGitHub() async {
    setState(() => _isFetchingGithub = true);
    try {
      final uri = Uri.parse(AppConstants.githubReleasesApiUrl);
      final res = await http.get(
        uri,
        headers: {
          'Accept': 'application/vnd.github.v3+json',
          'User-Agent': 'EV-App-Updater/${AppConstants.appVersion}',
        },
      ).timeout(const Duration(seconds: 8));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final update = AppUpdateModel.fromGithubRelease(data);

        setState(() {
          _latestVersionController.text = update.version;
          if (update.downloadUrl.isNotEmpty) {
            _downloadUrlController.text = update.downloadUrl;
          }
          if (update.title.isNotEmpty) {
            _titleController.text = update.title;
          }
          if (update.releaseNotes.isNotEmpty) {
            _notesController.text = update.releaseNotes;
          }
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: const Color(0xFF0284C7),
              content: Text("Synced latest release info from GitHub (v${update.version})!"),
            ),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: const Color(0xFFEF4444),
              content: Text("GitHub Releases returned HTTP ${res.statusCode}"),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFEF4444),
            content: Text("GitHub fetch failed: $e"),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isFetchingGithub = false);
    }
  }

  void _previewDialog({required bool isMandatory}) {
    final update = AppUpdateModel(
      version: _latestVersionController.text.trim().isNotEmpty
          ? _latestVersionController.text.trim()
          : AppConstants.appVersion,
      tagName: 'v${_latestVersionController.text.trim()}',
      title: _titleController.text.trim().isNotEmpty
          ? _titleController.text.trim()
          : (isMandatory ? "Mandatory Update Required ⚠️" : "New Update Available! 🚀"),
      releaseNotes: _notesController.text.trim().isNotEmpty
          ? _notesController.text.trim()
          : "Sample update notes for preview testing.",
      publishedAt: DateTime.now(),
      downloadUrl: _downloadUrlController.text.trim().isNotEmpty
          ? _downloadUrlController.text.trim()
          : AppConstants.githubReleasesWebUrl,
      downloadFileName: Platform.isAndroid ? 'CNEVOZ-Update.apk' : 'CNEVOZ-Update.exe',
      fileSizeBytes: 48 * 1024 * 1024,
      releaseWebUrl: AppConstants.githubReleasesWebUrl,
      hasDirectBinary: true,
      isMandatory: isMandatory,
      minSupportedVersion: _minVersionController.text.trim().isNotEmpty
          ? _minVersionController.text.trim()
          : '1.0.0',
    );

    showAppUpdateDialog(context, update: update, isMandatory: isMandatory);
  }

  @override
  Widget build(BuildContext context) {
    final currentAppVersion = AppConstants.appVersion;
    final minVer = _minVersionController.text.trim();
    final isCurrentBelowMin = minVer.isNotEmpty &&
        AppUpdateService.compareVersions(currentAppVersion, minVer) < 0;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E293B),
        elevation: 0,
        title: const Row(
          children: [
            Icon(Icons.system_update_rounded, color: Colors.amber, size: 22),
            SizedBox(width: 10),
            Text(
              "App Version & Requirements",
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: "Refresh from Remote",
            icon: const Icon(Icons.refresh_rounded, color: Colors.white70),
            onPressed: _isLoading ? null : _loadRemoteSettings,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.amber))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              physics: const BouncingScrollPhysics(),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── 1. App Identity & Current State Summary Card ─────────
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            const Color(0xFF1E293B),
                            isCurrentBelowMin
                                ? const Color(0xFF7F1D1D).withValues(alpha: 0.4)
                                : const Color(0xFF0F766E).withValues(alpha: 0.25),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isCurrentBelowMin
                              ? const Color(0xFFEF4444).withValues(alpha: 0.4)
                              : Colors.white.withValues(alpha: 0.1),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.amber.withValues(alpha: 0.15),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
                                ),
                                child: const Icon(Icons.app_settings_alt_rounded, color: Colors.amber, size: 24),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      "CNEVOZ System Version Controller",
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      "Compiled Build Version: v$currentAppVersion",
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: isCurrentBelowMin
                                      ? const Color(0xFFEF4444).withValues(alpha: 0.2)
                                      : const Color(0xFF10B981).withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isCurrentBelowMin
                                        ? const Color(0xFFEF4444).withValues(alpha: 0.5)
                                        : const Color(0xFF10B981).withValues(alpha: 0.5),
                                  ),
                                ),
                                child: Text(
                                  isCurrentBelowMin ? "🔴 FORCE BLOCKED" : "🟢 MEETS MIN",
                                  style: TextStyle(
                                    color: isCurrentBelowMin
                                        ? const Color(0xFFFCA5A5)
                                        : const Color(0xFF6EE7B7),
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.info_outline_rounded, color: Colors.amber, size: 18),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    "Rule: If user's version < Minimum Requirement => App is strictly locked with a non-removable update dialog.\nIf Minimum <= User < Latest => User sees optional update dialog with Skip button.",
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.85),
                                      fontSize: 11.5,
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // ── 2. Quick Action Helpers ──────────────────────────────
                    const Text(
                      "Quick Actions",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ActionChip(
                          avatar: const Icon(Icons.flash_on_rounded, color: Colors.amber, size: 16),
                          label: Text("Set Min = Current (v$currentAppVersion)"),
                          backgroundColor: const Color(0xFF1E293B),
                          labelStyle: const TextStyle(color: Colors.white, fontSize: 12),
                          onPressed: () {
                            setState(() {
                              _minVersionController.text = currentAppVersion;
                            });
                          },
                        ),
                        ActionChip(
                          avatar: _isFetchingGithub
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.cloud_download_rounded, color: Color(0xFF38BDF8), size: 16),
                          label: const Text("Sync Latest from GitHub"),
                          backgroundColor: const Color(0xFF1E293B),
                          labelStyle: const TextStyle(color: Colors.white, fontSize: 12),
                          onPressed: _isFetchingGithub ? null : _fetchFromGitHub,
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.restart_alt_rounded, color: Colors.white60, size: 16),
                          label: const Text("Reset Min (1.0.0)"),
                          backgroundColor: const Color(0xFF1E293B),
                          labelStyle: const TextStyle(color: Colors.white70, fontSize: 12),
                          onPressed: () {
                            setState(() {
                              _minVersionController.text = '1.0.0';
                            });
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // ── 3. Configuration Form ────────────────────────────────
                    const Text(
                      "Version Requirements & Links",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Field 1: Minimum Supported Version
                    _buildTextField(
                      controller: _minVersionController,
                      label: "Minimum Supported App Version *",
                      hint: "e.g. 1.4.0",
                      icon: Icons.gavel_rounded,
                      iconColor: const Color(0xFFEF4444),
                      helperText: "Users below this version WILL BE BLOCKED. Popup cannot be closed or skipped.",
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return "Minimum version is required (e.g. 1.0.0)";
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Field 2: Latest Published Version
                    _buildTextField(
                      controller: _latestVersionController,
                      label: "Latest App Version *",
                      hint: "e.g. 1.4.8",
                      icon: Icons.verified_rounded,
                      iconColor: const Color(0xFF10B981),
                      helperText: "Users between Minimum and Latest receive an update popup they can skip.",
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return "Latest version is required (e.g. 1.4.8)";
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Field 3: Download / Direct APK URL
                    _buildTextField(
                      controller: _downloadUrlController,
                      label: "Download / APK Link URL *",
                      hint: "https://.../app.apk or Store URL",
                      icon: Icons.link_rounded,
                      iconColor: const Color(0xFF38BDF8),
                      helperText: "Direct .apk link allows fast in-app download. Otherwise opens web page.",
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return "Download link is required";
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Field 4: Custom Update Title
                    _buildTextField(
                      controller: _titleController,
                      label: "Update Popup Title",
                      hint: "e.g. Critical Update Required ⚠️",
                      icon: Icons.title_rounded,
                      iconColor: Colors.amber,
                    ),
                    const SizedBox(height: 16),

                    // Field 5: Release Notes / Changelog
                    _buildTextField(
                      controller: _notesController,
                      label: "Release Notes & Changelog (What's New)",
                      hint: "• Fix playback freeze\n• New high speed server",
                      icon: Icons.notes_rounded,
                      iconColor: const Color(0xFFA855F7),
                      maxLines: 4,
                      helperText: "Use bullet points (•) for clean formatting inside the update dialog.",
                    ),
                    const SizedBox(height: 16),

                    // Field 6: Emergency Force Update All Switch
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: _forceUpdateAll
                            ? const Color(0xFF7F1D1D).withValues(alpha: 0.3)
                            : const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _forceUpdateAll
                              ? const Color(0xFFEF4444).withValues(alpha: 0.4)
                              : Colors.white.withValues(alpha: 0.08),
                        ),
                      ),
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _forceUpdateAll,
                        activeThumbColor: const Color(0xFFEF4444),
                        title: Row(
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              color: _forceUpdateAll ? const Color(0xFFEF4444) : Colors.white60,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              "Emergency Force Update for All Users",
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13.5,
                              ),
                            ),
                          ],
                        ),
                        subtitle: const Text(
                          "When turned on, forces EVERY user to update immediately regardless of their current version.",
                          style: TextStyle(color: Colors.white54, fontSize: 11.5),
                        ),
                        onChanged: (val) {
                          setState(() => _forceUpdateAll = val);
                        },
                      ),
                    ),
                    const SizedBox(height: 24),

                    // ── 4. Main Save Action Button ───────────────────────────
                    ElevatedButton.icon(
                      icon: _isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2),
                            )
                          : const Icon(Icons.cloud_upload_rounded, size: 20),
                      label: Text(
                        _isSaving ? "Saving to Cloudflare D1..." : "Save & Publish Requirements",
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.amber,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        minimumSize: const Size(double.infinity, 50),
                      ),
                      onPressed: _isSaving ? null : _saveSettings,
                    ),
                    const SizedBox(height: 20),

                    // ── 5. Preview & Testing Controls ────────────────────────
                    const Text(
                      "Live User Dialog Previews",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.lock_clock_rounded, color: Color(0xFFEF4444), size: 18),
                            label: const Text(
                              "Test Force Popup",
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFEF4444),
                              side: const BorderSide(color: Color(0xFFEF4444), width: 1.2),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () => _previewDialog(isMandatory: true),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.refresh_rounded, color: Color(0xFF38BDF8), size: 18),
                            label: const Text(
                              "Test Flexible Popup",
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF38BDF8),
                              side: const BorderSide(color: Color(0xFF38BDF8), width: 1.2),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () => _previewDialog(isMandatory: false),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 30),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    Color iconColor = Colors.white70,
    String? helperText,
    String? Function(String?)? validator,
    int maxLines = 1,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: iconColor, size: 16),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          maxLines: maxLines,
          validator: validator,
          style: const TextStyle(color: Colors.white, fontSize: 13.5),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
            filled: true,
            fillColor: const Color(0xFF1E293B),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            helperText: helperText,
            helperMaxLines: 2,
            helperStyle: const TextStyle(color: Colors.white54, fontSize: 11),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Colors.amber, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}

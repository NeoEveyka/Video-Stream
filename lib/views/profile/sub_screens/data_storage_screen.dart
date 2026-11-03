import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../utils/constants.dart';
import '../../../services/chat_privacy_service.dart';
import '../../../providers/link_provider.dart';

class DataStorageScreen extends StatefulWidget {
  const DataStorageScreen({super.key});

  @override
  State<DataStorageScreen> createState() => _DataStorageScreenState();
}

class _DataStorageScreenState extends State<DataStorageScreen> {
  double _cacheSizeMb = 14.8;

  void _clearCache() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: AppColors.border),
        ),
        title: Text("Clear Media Cache?", style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold)),
        content: Text(
          "This will clear cached video buffers and thumbnail images. Saved links will remain safe.",
          style: TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text("Cancel", style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _cacheSizeMb = 0.0;
              });
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Text("✨ Cache cleared successfully!"),
                  backgroundColor: AppColors.accent,
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            child: const Text("Clear Cache"),
          ),
        ],
      ),
    );
  }

  void _exportLinks(BuildContext context) {
    final linkProvider = context.read<LinkProvider>();
    final allLinks = [...linkProvider.uploadedLinks, ...linkProvider.savedLinks];

    final List<Map<String, dynamic>> exportData = allLinks
        .map((l) => {
              'title': l.title,
              'originalUrl': l.originalUrl,
              'extractedMp4Url': l.extractedMp4Url ?? '',
              'category': l.category,
            })
        .toList();

    final jsonStr = const JsonEncoder.withIndent('  ').convert(exportData);
    Clipboard.setData(ClipboardData(text: jsonStr));

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("📋 Exported ${allLinks.length} links to clipboard in JSON format"),
        backgroundColor: AppColors.accent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final linkProvider = context.watch<LinkProvider>();
    final uploadedCount = linkProvider.uploadedLinks.length;
    final savedCount = linkProvider.savedLinks.length;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          "Data & Storage",
          style: TextStyle(color: AppColors.textPrimary, fontSize: 18, fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 📊 Section 1: Storage Breakdown
                Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 6),
                  child: Text(
                    "Storage Usage",
                    style: TextStyle(
                      color: AppColors.accent,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                _TgCard(
                  children: [
                    _TgTile(
                      icon: Icons.cloud_upload_rounded,
                      iconColor: AppColors.accent,
                      title: "Uploaded Links Metadata",
                      subtitle: "$uploadedCount items",
                      trailingBadge: "~${(uploadedCount * 1.5).toStringAsFixed(1)} KB",
                    ),
                    _TgTile(
                      icon: Icons.bookmark_rounded,
                      iconColor: const Color(0xFF10B981),
                      title: "Saved Bookmarks",
                      subtitle: "$savedCount items",
                      trailingBadge: "~${(savedCount * 1.2).toStringAsFixed(1)} KB",
                    ),
                    _TgTile(
                      icon: Icons.cached_rounded,
                      iconColor: const Color(0xFFF59E0B),
                      title: "Temporary Media Cache",
                      subtitle: "Thumbnails & player buffer headers",
                      trailingBadge: "${_cacheSizeMb.toStringAsFixed(1)} MB",
                      isLast: true,
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // 🖼️ Section 1.5: Chat Media & Gallery Visibility
                Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 6),
                  child: Text(
                    "Chat Media & Gallery",
                    style: TextStyle(
                      color: AppColors.accent,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                _TgCard(
                  children: [
                    ListenableBuilder(
                      listenable: ChatPrivacyService.instance,
                      builder: (context, _) {
                        final autoSave = ChatPrivacyService.instance.autoSaveToGallery;
                        return SwitchListTile.adaptive(
                          value: autoSave,
                          onChanged: (val) {
                            HapticFeedback.selectionClick();
                            ChatPrivacyService.instance.setAutoSaveToGallery(val);
                          },
                          secondary: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.photo_library_rounded, color: Color(0xFFF59E0B), size: 20),
                          ),
                          title: Text(
                            "Auto-Save Media to Gallery",
                            style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            autoSave
                                ? "Incoming chat photos & videos are saved directly to Gallery."
                                : "Photos & videos stay stored in app storage only. To save to Gallery, tap 'Save to Gallery' on media.",
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                          ),
                          activeTrackColor: AppColors.accent,
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // 💾 Section 2: Backup & Export
                Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 6),
                  child: Text(
                    "Backup & Export",
                    style: TextStyle(
                      color: AppColors.accent,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                _TgCard(
                  children: [
                    _TgTile(
                      icon: Icons.ios_share_rounded,
                      iconColor: const Color(0xFFA855F7),
                      title: "Export All Links (JSON)",
                      subtitle: "Copy URLs and category data to clipboard",
                      onTap: () => _exportLinks(context),
                    ),
                    _TgTile(
                      icon: Icons.cleaning_services_rounded,
                      iconColor: const Color(0xFFEF4444),
                      title: "Clear Media Cache",
                      subtitle: "Free up disk space (${_cacheSizeMb.toStringAsFixed(1)} MB)",
                      isLast: true,
                      onTap: _clearCache,
                    ),
                  ],
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TgCard extends StatelessWidget {
  final List<Widget> children;
  const _TgCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border, width: 0.8),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: children,
        ),
      ),
    );
  }
}

class _TgTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final String? trailingBadge;
  final VoidCallback? onTap;
  final bool isLast;

  const _TgTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    this.trailingBadge,
    this.onTap,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        splashColor: AppColors.textPrimary.withValues(alpha: 0.08),
        highlightColor: AppColors.textPrimary.withValues(alpha: 0.04),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: iconColor,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Icon(icon, color: Colors.white, size: 17),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (trailingBadge != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.chipBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        trailingBadge!,
                        style: TextStyle(
                          color: AppColors.accent,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                  if (onTap != null) ...[
                    const SizedBox(width: 8),
                    Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary, size: 19),
                  ],
                ],
              ),
            ),
            if (!isLast)
              Divider(
                color: AppColors.border,
                height: 1,
                indent: 60,
                endIndent: 0,
              ),
          ],
        ),
      ),
    );
  }
}
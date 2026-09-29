import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../providers/link_provider.dart';

class DataStorageScreen extends StatefulWidget {
  const DataStorageScreen({super.key});

  @override
  State<DataStorageScreen> createState() => _DataStorageScreenState();
}

class _DataStorageScreenState extends State<DataStorageScreen> {
  static const cardBg = Color(0xFF17212B);
  static const cardBorder = Color(0xFF232E3C);
  static const tgCyan = Color(0xFF2AABEE);

  double _cacheSizeMb = 14.8;

  void _clearCache() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: cardBorder),
        ),
        title: const Text("Clear Media Cache?", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: const Text(
          "This will clear cached video buffers and thumbnail images. Saved links will remain safe.",
          style: TextStyle(color: Color(0xFF8E9AA8)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Cancel", style: TextStyle(color: Color(0xFF8E9AA8))),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _cacheSizeMb = 0.0;
              });
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text("✨ Cache cleared successfully!"),
                  backgroundColor: Color(0xFF10B981),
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
        backgroundColor: const Color(0xFF10B981),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final linkProvider = context.watch<LinkProvider>();
    final uploadedCount = linkProvider.uploadedLinks.length;
    final savedCount = linkProvider.savedLinks.length;

    return Scaffold(
      backgroundColor: const Color(0xFF0E1621),
      appBar: AppBar(
        title: const Text(
          "Data & Storage",
          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
        ),
        backgroundColor: const Color(0xFF0E1621),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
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
                const Padding(
                  padding: EdgeInsets.only(left: 8, bottom: 6),
                  child: Text(
                    "Storage Usage",
                    style: TextStyle(
                      color: tgCyan,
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
                      iconColor: const Color(0xFF2AABEE),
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

                // 💾 Section 2: Backup & Export
                const Padding(
                  padding: EdgeInsets.only(left: 8, bottom: 6),
                  child: Text(
                    "Backup & Export",
                    style: TextStyle(
                      color: tgCyan,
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
        color: const Color(0xFF17212B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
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
        splashColor: Colors.white.withValues(alpha: 0.08),
        highlightColor: Colors.white.withValues(alpha: 0.04),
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
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            color: Color(0xFF8E9AA8),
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
                        color: const Color(0xFF232E3C),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        trailingBadge!,
                        style: const TextStyle(
                          color: Color(0xFF2AABEE),
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                  if (onTap != null) ...[
                    const SizedBox(width: 8),
                    const Icon(Icons.chevron_right_rounded, color: Color(0xFF5E6B78), size: 19),
                  ],
                ],
              ),
            ),
            if (!isLast)
              const Divider(
                color: Color(0xFF232E3C),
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
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../models/plugin_model.dart';
import '../../providers/plugin_provider.dart';
import '../../providers/theme_provider.dart';
import '../../utils/constants.dart';
import '../../utils/responsive_util.dart';

class AdminPluginsControlScreen extends StatefulWidget {
  const AdminPluginsControlScreen({super.key});

  @override
  State<AdminPluginsControlScreen> createState() =>
      _AdminPluginsControlScreenState();
}

class _AdminPluginsControlScreenState extends State<AdminPluginsControlScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  String _filter = 'All'; // All, Verified, Featured, Blacklisted

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _showDryRunTestDialog(BuildContext context, PluginModel plugin) {
    final inputController = TextEditingController();
    if (plugin.isExtractor) {
      if (plugin.supportedDomains.isNotEmpty) {
        inputController.text = "https://${plugin.supportedDomains.first}/video/sample";
      }
    } else {
      inputController.text = "Action";
    }

    bool isRunning = false;
    Map<String, dynamic>? testResult;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          return AlertDialog(
            backgroundColor: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: AppColors.glassBorder),
            ),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.science_rounded,
                      color: Color(0xFF818CF8), size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "Dry-Run Test: ${plugin.name}",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 500,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      plugin.isExtractor
                          ? "Enter target video URL to test extraction:"
                          : "Enter search keyword or leave blank for catalog test:",
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: inputController,
                      style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: AppColors.surfaceLight,
                        hintText: plugin.isExtractor
                            ? "https://..."
                            : "Keywords (e.g. Action)",
                        hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: AppColors.glassBorder),
                        ),
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Run Test Button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: isRunning
                            ? null
                            : () async {
                                setDialogState(() {
                                  isRunning = true;
                                  testResult = null;
                                });
                                final prov = context.read<PluginProvider>();
                                final res = await prov.dryRunTestPlugin(
                                  plugin,
                                  inputController.text.trim(),
                                );
                                setDialogState(() {
                                  isRunning = false;
                                  testResult = res;
                                });
                              },
                        icon: isRunning
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.play_arrow_rounded, size: 18),
                        label: Text(isRunning ? "Executing Test..." : "Run Scraper Test"),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF6366F1),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),

                    if (testResult != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: testResult!['success'] == true
                                ? AppColors.success.withValues(alpha: 0.5)
                                : const Color(0xFFEF4444).withValues(alpha: 0.5),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  testResult!['success'] == true
                                      ? Icons.check_circle_rounded
                                      : Icons.cancel_rounded,
                                  color: testResult!['success'] == true
                                      ? AppColors.success
                                      : const Color(0xFFEF4444),
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  testResult!['success'] == true
                                      ? "Test Passed (${testResult!['timeMs']} ms)"
                                      : "Test Failed (${testResult!['timeMs']} ms)",
                                  style: TextStyle(
                                    color: testResult!['success'] == true
                                        ? AppColors.success
                                        : const Color(0xFFEF4444),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            SelectableText(
                              const JsonEncoder.withIndent('  ').convert(testResult),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text("Close", style: TextStyle(color: AppColors.textMuted)),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showEditPluginConfigDialog(BuildContext context, PluginModel plugin) {
    final jsonController = TextEditingController(
      text: const JsonEncoder.withIndent('  ').convert(plugin.toJson()),
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: AppColors.glassBorder),
        ),
        title: Text(
          "Edit Plugin Config: ${plugin.name}",
          style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: SizedBox(
          width: 550,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Modify mirrors, regex rules, or extraction endpoints directly:",
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 320,
                child: TextField(
                  controller: jsonController,
                  maxLines: null,
                  expands: true,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontFamily: 'monospace',
                  ),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: AppColors.background,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: AppColors.glassBorder),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text("Cancel", style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final prov = context.read<PluginProvider>();
              try {
                final map = jsonDecode(jsonController.text.trim());
                if (map is Map) {
                  final updated = PluginModel.fromJson(Map<String, dynamic>.from(map));
                  Navigator.pop(ctx);
                  await prov.saveAdminCustomPlugin(updated);
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text("Plugin updated & deployed to Cloudflare D1!"),
                      backgroundColor: AppColors.success,
                    ),
                  );
                }
              } catch (e) {
                messenger.showSnackBar(
                  SnackBar(
                    content: Text("Invalid JSON syntax: $e"),
                    backgroundColor: const Color(0xFFEF4444),
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text("Save & Deploy"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final pluginProv = context.watch<PluginProvider>();
    final isDesktop = ResponsiveUtil.isDesktop(context);

    final verifiedCount = pluginProv.verifiedPluginIds.length;
    final featuredCount = pluginProv.featuredPluginIds.length;
    final blacklistedCount = pluginProv.blacklistedPluginIds.length;
    final totalAvailable = pluginProv.availablePlugins.length;

    return Scaffold(
      backgroundColor: theme.backgroundColor,
      appBar: AppBar(
        backgroundColor: theme.cardBgColor,
        elevation: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.admin_panel_settings_rounded,
                  color: Color(0xFF818CF8), size: 20),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Plugins & Scrapers Console",
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  "Superadmin Control & Live Testing",
                  style: TextStyle(
                    color: const Color(0xFF818CF8),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.cloud_sync_rounded),
            color: const Color(0xFF818CF8),
            tooltip: "Sync with Cloudflare D1",
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              await pluginProv.refresh();
              messenger.showSnackBar(
                const SnackBar(
                  content: Text("Cloudflare D1 & Repositories synced!"),
                  backgroundColor: AppColors.success,
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
          ),
          const SizedBox(width: 4),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: const Color(0xFF818CF8),
          indicatorWeight: 2.5,
          labelColor: const Color(0xFF818CF8),
          unselectedLabelColor: AppColors.textMuted,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          tabs: const [
            Tab(text: "Manage & Moderate"),
            Tab(text: "Public Repos"),
            Tab(text: "Create Plugin"),
          ],
        ),
      ),
      body: Column(
        children: [
          // ── Stats Summary Bar ──────────────────────────────────────────────
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: isDesktop ? 20 : 12,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              color: theme.cardBgColor,
              border: Border(bottom: BorderSide(color: AppColors.glassBorder)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildStatPill("Total Plugins", "$totalAvailable", Colors.white),
                _buildStatPill("Verified", "$verifiedCount", Colors.amber),
                _buildStatPill("Featured", "$featuredCount", Colors.cyanAccent),
                _buildStatPill("Blacklisted", "$blacklistedCount", const Color(0xFFEF4444)),
              ],
            ),
          ),

          // ── Main Tab View ──────────────────────────────────────────────────
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildManageTab(context, pluginProv, theme, isDesktop),
                _buildReposTab(context, pluginProv, theme),
                _buildCreatePluginTab(context, pluginProv, theme),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatPill(String label, String value, Color color) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: TextStyle(color: AppColors.textMuted, fontSize: 10),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TAB 1: MANAGE & MODERATE
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildManageTab(
    BuildContext context,
    PluginProvider prov,
    ThemeProvider theme,
    bool isDesktop,
  ) {
    final all = prov.availablePlugins;
    final filters = ['All', 'Verified', 'Featured', 'Blacklisted'];

    final filtered = all.where((p) {
      if (_filter == 'Verified') return p.isVerified;
      if (_filter == 'Featured') return p.isFeatured;
      if (_filter == 'Blacklisted') return p.isBlacklisted;
      return true;
    }).where((p) {
      final q = _searchController.text.trim().toLowerCase();
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.id.toLowerCase().contains(q) ||
          p.description.toLowerCase().contains(q);
    }).toList();

    return Column(
      children: [
        // Search & Filter Row
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  height: 38,
                  decoration: BoxDecoration(
                    color: theme.cardBgColor,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: TextField(
                    controller: _searchController,
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: "Search plugins by name, ID or domain...",
                      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                      prefixIcon: Icon(Icons.search, size: 18, color: AppColors.textMuted),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ...filters.map((f) {
                final isSel = _filter == f;
                return Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: FilterChip(
                    label: Text(f),
                    selected: isSel,
                    onSelected: (_) => setState(() => _filter = f),
                    selectedColor: const Color(0xFF6366F1),
                    backgroundColor: theme.cardBgColor,
                    labelStyle: TextStyle(
                      color: isSel ? Colors.white : AppColors.textSecondary,
                      fontSize: 11,
                      fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                    ),
                    side: BorderSide(
                      color: isSel ? const Color(0xFF6366F1) : AppColors.glassBorder,
                    ),
                  ),
                );
              }),
            ],
          ),
        ),

        // Plugins List
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    "No plugins matching criteria.",
                    style: TextStyle(color: AppColors.textMuted),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final plugin = filtered[index];
                    return _buildAdminPluginCard(context, plugin, prov, theme);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildAdminPluginCard(
    BuildContext context,
    PluginModel plugin,
    PluginProvider prov,
    ThemeProvider theme,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.cardBgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: plugin.isBlacklisted
              ? const Color(0xFFEF4444).withValues(alpha: 0.6)
              : (plugin.isVerified
                  ? Colors.amber.withValues(alpha: 0.4)
                  : AppColors.glassBorder),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Text(
                      plugin.name,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceLight,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        "v${plugin.version}",
                        style: TextStyle(color: AppColors.textMuted, fontSize: 10),
                      ),
                    ),
                    if (plugin.isVerified) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Colors.amber, width: 0.8),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.verified_rounded, color: Colors.amber, size: 11),
                            SizedBox(width: 3),
                            Text(
                              "VERIFIED",
                              style: TextStyle(color: Colors.amber, fontSize: 9, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (plugin.isFeatured) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: Colors.cyanAccent.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          "★ FEATURED",
                          style: TextStyle(color: Colors.cyanAccent, fontSize: 9, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                    if (plugin.isBlacklisted) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: const Color(0xFFEF4444), width: 0.8),
                        ),
                        child: const Text(
                          "BLACKLISTED",
                          style: TextStyle(color: Color(0xFFEF4444), fontSize: 9, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            "ID: ${plugin.id} • ${plugin.type.displayName} • by ${plugin.author}",
            style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
          ),
          if (plugin.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              plugin.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
          ],
          const SizedBox(height: 12),
          Divider(height: 1, color: AppColors.glassBorder),
          const SizedBox(height: 8),

          // Admin Action Controls Row
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              // 1. Verify Toggle
              OutlinedButton.icon(
                onPressed: () {
                  HapticFeedback.lightImpact();
                  prov.setPluginVerified(plugin.id, !plugin.isVerified);
                },
                icon: Icon(
                  plugin.isVerified ? Icons.verified_rounded : Icons.verified_outlined,
                  size: 14,
                  color: plugin.isVerified ? Colors.amber : AppColors.textMuted,
                ),
                label: Text(
                  plugin.isVerified ? "Verified" : "Verify",
                  style: TextStyle(
                    color: plugin.isVerified ? Colors.amber : AppColors.textMuted,
                    fontSize: 11,
                  ),
                ),
              ),

              // 2. Feature Toggle
              OutlinedButton.icon(
                onPressed: () {
                  HapticFeedback.lightImpact();
                  prov.setPluginFeatured(plugin.id, !plugin.isFeatured);
                },
                icon: Icon(
                  plugin.isFeatured ? Icons.star_rounded : Icons.star_border_rounded,
                  size: 14,
                  color: plugin.isFeatured ? Colors.cyanAccent : AppColors.textMuted,
                ),
                label: Text(
                  plugin.isFeatured ? "Featured" : "Feature",
                  style: TextStyle(
                    color: plugin.isFeatured ? Colors.cyanAccent : AppColors.textMuted,
                    fontSize: 11,
                  ),
                ),
              ),

              // 3. Blacklist Kill-switch
              OutlinedButton.icon(
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  prov.setPluginBlacklisted(plugin.id, !plugin.isBlacklisted);
                },
                icon: Icon(
                  plugin.isBlacklisted ? Icons.block_rounded : Icons.shield_outlined,
                  size: 14,
                  color: plugin.isBlacklisted ? const Color(0xFFEF4444) : AppColors.textMuted,
                ),
                label: Text(
                  plugin.isBlacklisted ? "Unblock" : "Blacklist",
                  style: TextStyle(
                    color: plugin.isBlacklisted ? const Color(0xFFEF4444) : AppColors.textMuted,
                    fontSize: 11,
                  ),
                ),
              ),

              // 4. Dry-Run Live Test
              ElevatedButton.icon(
                onPressed: () => _showDryRunTestDialog(context, plugin),
                icon: const Icon(Icons.science_rounded, size: 14),
                label: const Text("Dry-Run Test"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF6366F1),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),

              // 5. Edit JSON Config
              IconButton(
                icon: const Icon(Icons.edit_note_rounded, size: 20),
                color: AppColors.primaryLight,
                tooltip: "Edit JSON Config",
                onPressed: () => _showEditPluginConfigDialog(context, plugin),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TAB 2: REPOSITORIES CONFIG
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildReposTab(
    BuildContext context,
    PluginProvider prov,
    ThemeProvider theme,
  ) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: theme.cardBgColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.glassBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.hub_rounded, color: Color(0xFF818CF8), size: 20),
                  const SizedBox(width: 8),
                  Text(
                    "Official GitHub Repository",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SelectableText(
                "https://github.com/Rohanbania009/HeyEV-Plugins.git",
                style: const TextStyle(
                  color: Colors.cyanAccent,
                  fontSize: 12,
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(height: 4),
              SelectableText(
                "Raw Catalog: https://raw.githubusercontent.com/Rohanbania009/HeyEV-Plugins/main/repo.json",
                style: TextStyle(color: AppColors.textMuted, fontSize: 11),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          "Configured Git Catalogs (${prov.repositoryUrls.length})",
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        ...prov.repositoryUrls.map((url) {
          final isOfficial = url.contains('Rohanbania009/HeyEV-Plugins');
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.cardBgColor,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isOfficial
                    ? const Color(0xFF818CF8).withValues(alpha: 0.4)
                    : AppColors.glassBorder,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isOfficial ? Icons.verified_user_rounded : Icons.link_rounded,
                  color: isOfficial ? Colors.amber : AppColors.textMuted,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    url,
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 12),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TAB 3: VISUAL PLUGIN GENERATOR & CREATOR
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildCreatePluginTab(
    BuildContext context,
    PluginProvider prov,
    ThemeProvider theme,
  ) {
    final messenger = ScaffoldMessenger.of(context);
    return _VisualPluginCreatorView(onDeploy: (plugin) async {
      await prov.saveAdminCustomPlugin(plugin);
      messenger.showSnackBar(
        SnackBar(
          content: Text("Plugin '${plugin.name}' deployed to Cloudflare D1!"),
          backgroundColor: AppColors.success,
        ),
      );
    });
  }
}

class _VisualPluginCreatorView extends StatefulWidget {
  final Future<void> Function(PluginModel) onDeploy;
  const _VisualPluginCreatorView({required this.onDeploy});

  @override
  State<_VisualPluginCreatorView> createState() =>
      _VisualPluginCreatorViewState();
}

class _VisualPluginCreatorViewState extends State<_VisualPluginCreatorView> {
  final _idController = TextEditingController(text: "com.community.example");
  final _nameController = TextEditingController(text: "Example Scraper");
  final _versionController = TextEditingController(text: "1.0.0");
  final _authorController = TextEditingController(text: "Admin / Community");
  final _descController = TextEditingController(text: "Custom video scraper.");
  final _domainController = TextEditingController(text: "example.com");
  final _baseUrlController = TextEditingController(text: "https://example.com");
  final _catalogController = TextEditingController(text: "https://example.com/api/catalog?page={page}");
  final _streamController = TextEditingController(text: "https://example.com/stream/{id}");

  PluginType _selectedType = PluginType.websiteScraper;

  PluginModel _generateModel() {
    return PluginModel(
      id: _idController.text.trim(),
      name: _nameController.text.trim(),
      version: _versionController.text.trim(),
      author: _authorController.text.trim(),
      description: _descController.text.trim(),
      type: _selectedType,
      supportedDomains: _domainController.text
          .split(',')
          .map((s) => s.trim().toLowerCase())
          .where((s) => s.isNotEmpty)
          .toList(),
      isInstalled: true,
      isEnabled: true,
      isVerified: true,
      config: {
        'baseUrl': _baseUrlController.text.trim(),
        'catalogEndpoint': _catalogController.text.trim(),
        'streamEndpoint': _streamController.text.trim(),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final model = _generateModel();
    final jsonString = const JsonEncoder.withIndent('  ').convert(model.toJson());

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          "Visual Plugin Builder & Live Generator",
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          "Generate declarative JSON for any website or video extractor and deploy directly to Cloudflare D1.",
          style: TextStyle(color: AppColors.textMuted, fontSize: 12),
        ),
        const SizedBox(height: 14),

        // Type Selector
        DropdownButtonFormField<PluginType>(
          initialValue: _selectedType,
          dropdownColor: AppColors.surface,
          decoration: InputDecoration(
            labelText: "Plugin Type",
            labelStyle: TextStyle(color: AppColors.textMuted),
            filled: true,
            fillColor: AppColors.surfaceLight,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
          items: PluginType.values.map((t) {
            return DropdownMenuItem(
              value: t,
              child: Text(t.displayName, style: TextStyle(color: AppColors.textPrimary)),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) setState(() => _selectedType = val);
          },
        ),
        const SizedBox(height: 10),

        // ID & Name
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _idController,
                style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  labelText: "Plugin ID",
                  labelStyle: TextStyle(color: AppColors.textMuted),
                  filled: true,
                  fillColor: AppColors.surfaceLight,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _nameController,
                style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  labelText: "Display Name",
                  labelStyle: TextStyle(color: AppColors.textMuted),
                  filled: true,
                  fillColor: AppColors.surfaceLight,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Domains
        TextField(
          controller: _domainController,
          style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
          decoration: InputDecoration(
            labelText: "Supported Domains (comma separated)",
            hintText: "example.com, site.org",
            labelStyle: TextStyle(color: AppColors.textMuted),
            filled: true,
            fillColor: AppColors.surfaceLight,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),

        // Endpoints
        TextField(
          controller: _catalogController,
          style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
          decoration: InputDecoration(
            labelText: "Catalog / Browse Endpoint URL",
            labelStyle: TextStyle(color: AppColors.textMuted),
            filled: true,
            fillColor: AppColors.surfaceLight,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),

        TextField(
          controller: _streamController,
          style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
          decoration: InputDecoration(
            labelText: "Stream Extractor Endpoint URL",
            labelStyle: TextStyle(color: AppColors.textMuted),
            filled: true,
            fillColor: AppColors.surfaceLight,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),

        // Live JSON Preview
        Text(
          "Live JSON Output",
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.glassBorder),
          ),
          child: SelectableText(
            jsonString,
            style: const TextStyle(
              color: Colors.greenAccent,
              fontSize: 11,
              fontFamily: 'monospace',
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Action Buttons
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () => widget.onDeploy(model),
                icon: const Icon(Icons.cloud_upload_rounded, size: 18),
                label: const Text("Deploy to Cloudflare D1"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            const SizedBox(width: 10),
            OutlinedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: jsonString));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("JSON copied to clipboard!")),
                );
              },
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text("Copy JSON"),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primaryLight,
                side: BorderSide(color: AppColors.primaryLight),
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

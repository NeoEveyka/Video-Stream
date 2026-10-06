import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../models/plugin_model.dart';
import '../../providers/plugin_provider.dart';
import '../../providers/theme_provider.dart';
import '../../utils/constants.dart';
import '../../services/plugin_service.dart';
import 'plugin_catalog_screen.dart';

class PluginsScreen extends StatefulWidget {
  const PluginsScreen({super.key});

  @override
  State<PluginsScreen> createState() => _PluginsScreenState();
}

class _PluginsScreenState extends State<PluginsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  String _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _showAddRepositoryDialog(BuildContext context) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: AppColors.glassBorder),
        ),
        title: Row(
          children: [
            Icon(Icons.add_link_rounded, color: AppColors.primaryLight),
            const SizedBox(width: 8),
            Text(
              "Add Public Git Repo",
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Paste the raw GitHub URL or repo.json link of the community repository:",
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              style: TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(
                hintText: "https://raw.githubusercontent.com/.../repo.json",
                hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                filled: true,
                fillColor: AppColors.surfaceLight,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppColors.glassBorder),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text("Cancel", style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            onPressed: () async {
              final text = controller.text.trim();
              if (text.isNotEmpty) {
                Navigator.pop(ctx);
                final messenger = ScaffoldMessenger.of(context);
                final prov = context.read<PluginProvider>();
                final success = await prov.addRepository(text);
                if (mounted) {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(success
                          ? "Repository added successfully!"
                          : "Failed to connect to repository. Check the link."),
                      backgroundColor:
                          success ? AppColors.success : const Color(0xFFEF4444),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text("Add Repo"),
          ),
        ],
      ),
    );
  }

  void _showImportCustomPluginDialog(BuildContext context) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: AppColors.glassBorder),
        ),
        title: Row(
          children: [
            Icon(Icons.code_rounded, color: AppColors.primaryLight),
            const SizedBox(width: 8),
            Text(
              "Import Custom Plugin",
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Paste custom plugin JSON manifest or direct HTTP URL to install:",
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLines: 6,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontFamily: 'monospace',
              ),
              decoration: InputDecoration(
                hintText: '{\n  "id": "my.custom.website",\n  "name": "My Site Scraper",\n  "type": "website_scraper"\n}',
                hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                filled: true,
                fillColor: AppColors.surfaceLight,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppColors.glassBorder),
                ),
                contentPadding: const EdgeInsets.all(12),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text("Cancel", style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            onPressed: () async {
              final raw = controller.text.trim();
              if (raw.isNotEmpty) {
                Navigator.pop(ctx);
                final messenger = ScaffoldMessenger.of(context);
                final prov = context.read<PluginProvider>();
                bool success = false;
                if (raw.startsWith('http://') || raw.startsWith('https://')) {
                  success = await prov.importFromUrl(raw);
                } else {
                  success = await prov.importFromJson(raw);
                }
                if (mounted) {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(success
                          ? "Custom plugin installed successfully!"
                          : "Invalid plugin format. Please check JSON syntax."),
                      backgroundColor:
                          success ? AppColors.success : const Color(0xFFEF4444),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text("Install"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final pluginProv = context.watch<PluginProvider>();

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
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.extension_rounded, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Plugins & Extensions",
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  "Public Community Ecosystem",
                  style: TextStyle(
                    color: AppColors.primaryLight,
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
            icon: const Icon(Icons.refresh_rounded),
            color: AppColors.textSecondary,
            tooltip: "Refresh Repositories",
            onPressed: () => pluginProv.refresh(),
          ),
          IconButton(
            icon: const Icon(Icons.add_box_outlined),
            color: AppColors.primaryLight,
            tooltip: "Import Custom Plugin",
            onPressed: () => _showImportCustomPluginDialog(context),
          ),
          const SizedBox(width: 4),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.primaryLight,
          indicatorWeight: 2.5,
          labelColor: AppColors.primaryLight,
          unselectedLabelColor: AppColors.textMuted,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          tabs: [
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text("Installed"),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      "${pluginProv.installedPlugins.length}",
                      style: TextStyle(
                        color: AppColors.primaryLight,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Tab(text: "Discover"),
            const Tab(text: "Repositories"),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildInstalledTab(context, pluginProv, theme),
          _buildDiscoverTab(context, pluginProv, theme),
          _buildRepositoriesTab(context, pluginProv, theme),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TAB 1: INSTALLED PLUGINS
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildInstalledTab(
    BuildContext context,
    PluginProvider prov,
    ThemeProvider theme,
  ) {
    final list = prov.installedPlugins;

    if (list.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.extension_off_rounded, size: 64, color: AppColors.textMuted.withValues(alpha: 0.4)),
            const SizedBox(height: 16),
            Text(
              "No Plugins Installed",
              style: TextStyle(color: AppColors.textPrimary, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              "Discover community scrapers and extractors in the Discover tab.",
              style: TextStyle(color: AppColors.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => _tabController.animateTo(1),
              icon: const Icon(Icons.explore_rounded, size: 18),
              label: const Text("Explore Plugins"),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: list.length,
      itemBuilder: (context, index) {
        final plugin = list[index];
        return _buildInstalledPluginCard(context, plugin, prov, theme);
      },
    );
  }

  Widget _buildInstalledPluginCard(
    BuildContext context,
    PluginModel plugin,
    PluginProvider prov,
    ThemeProvider theme,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: theme.cardBgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: plugin.isEnabled
              ? AppColors.primary.withValues(alpha: 0.3)
              : AppColors.glassBorder,
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Row: Icon, Title, Version, Switch
            Row(
              children: [
                _buildPluginIcon(plugin),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              plugin.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 15.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceLight,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: AppColors.glassBorder),
                            ),
                            child: Text(
                              "v${plugin.version}",
                              style: TextStyle(color: AppColors.textMuted, fontSize: 10, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "${plugin.type.displayName} • by ${plugin.author}",
                        style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: plugin.isEnabled,
                  activeThumbColor: AppColors.primaryLight,
                  activeTrackColor: AppColors.primary.withValues(alpha: 0.5),
                  onChanged: (val) {
                    HapticFeedback.lightImpact();
                    prov.togglePlugin(plugin.id, val);
                  },
                ),
              ],
            ),
            if (plugin.description.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                plugin.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
              ),
            ],
            if (plugin.supportedDomains.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: plugin.supportedDomains.take(3).map((d) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      d,
                      style: TextStyle(color: AppColors.primaryLight, fontSize: 10),
                    ),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 12),
            Divider(height: 1, color: AppColors.glassBorder),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // If it's a website scraper, show "Browse Catalog"
                if (plugin.isScraper)
                  ElevatedButton.icon(
                    onPressed: plugin.isEnabled
                        ? () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => PluginCatalogScreen(plugin: plugin),
                              ),
                            );
                          }
                        : null,
                    icon: const Icon(Icons.travel_explore_rounded, size: 16),
                    label: const Text("Browse Site"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  )
                else
                  Text(
                    plugin.isEnabled ? "● Active in URL Extractor" : "○ Disabled",
                    style: TextStyle(
                      color: plugin.isEnabled ? AppColors.success : AppColors.textMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),

                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444), size: 20),
                  tooltip: "Uninstall Plugin",
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        backgroundColor: AppColors.surface,
                        title: const Text("Uninstall Plugin?"),
                        content: Text("Are you sure you want to remove ${plugin.name}?"),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text("Cancel"),
                          ),
                          ElevatedButton(
                            onPressed: () {
                              Navigator.pop(ctx);
                              prov.uninstallPlugin(plugin.id);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFEF4444),
                              foregroundColor: Colors.white,
                            ),
                            child: const Text("Uninstall"),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPluginIcon(PluginModel plugin) {
    if (plugin.iconUrl.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.network(
          plugin.iconUrl,
          width: 42,
          height: 42,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _buildFallbackIcon(plugin),
        ),
      );
    }
    return _buildFallbackIcon(plugin);
  }

  Widget _buildFallbackIcon(PluginModel plugin) {
    IconData iconData;
    Color color;

    switch (plugin.type) {
      case PluginType.moviesScraper:
        iconData = Icons.movie_filter_rounded;
        color = const Color(0xFFF59E0B);
        break;
      case PluginType.websiteScraper:
        iconData = Icons.language_rounded;
        color = const Color(0xFF38BDF8);
        break;
      case PluginType.videoExtractor:
        iconData = Icons.offline_bolt_rounded;
        color = const Color(0xFF10B981);
        break;
      case PluginType.iptv:
        iconData = Icons.live_tv_rounded;
        color = const Color(0xFFEC4899);
        break;
      default:
        iconData = Icons.extension_rounded;
        color = AppColors.primaryLight;
    }

    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Center(
        child: Icon(iconData, color: color, size: 22),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TAB 2: DISCOVER / STORE
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildDiscoverTab(
    BuildContext context,
    PluginProvider prov,
    ThemeProvider theme,
  ) {
    final available = prov.availablePlugins;
    final categories = ['All', 'Scrapers', 'Extractors', 'Live TV'];

    final filtered = available.where((p) {
      if (_selectedCategory == 'All') return true;
      if (_selectedCategory == 'Scrapers') return p.isScraper;
      if (_selectedCategory == 'Extractors') return p.isExtractor;
      if (_selectedCategory == 'Live TV') return p.isIptv;
      return true;
    }).toList();

    return Column(
      children: [
        // Category Filter Chips
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: categories.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final cat = categories[i];
              final isSel = _selectedCategory == cat;
              return ChoiceChip(
                label: Text(cat),
                selected: isSel,
                onSelected: (_) => setState(() => _selectedCategory = cat),
                selectedColor: AppColors.primary,
                backgroundColor: theme.cardBgColor,
                labelStyle: TextStyle(
                  color: isSel ? Colors.white : AppColors.textSecondary,
                  fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                  fontSize: 12,
                ),
                side: BorderSide(
                  color: isSel ? AppColors.primary : AppColors.glassBorder,
                ),
              );
            },
          ),
        ),

        Expanded(
          child: prov.isLoading
              ? const Center(child: CircularProgressIndicator())
              : filtered.isEmpty
                  ? Center(
                      child: Text(
                        "No plugins found for this category.",
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final plugin = filtered[index];
                        final isInstalled = prov.installedPlugins
                            .any((ip) => ip.id == plugin.id);
                        return _buildDiscoverPluginCard(
                          context,
                          plugin,
                          isInstalled,
                          prov,
                          theme,
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Widget _buildDiscoverPluginCard(
    BuildContext context,
    PluginModel plugin,
    bool isInstalled,
    PluginProvider prov,
    ThemeProvider theme,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.cardBgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPluginIcon(plugin),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        plugin.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      "v${plugin.version}",
                      style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  "${plugin.type.displayName} • ${plugin.author}",
                  style: TextStyle(color: AppColors.primaryLight, fontSize: 11),
                ),
                const SizedBox(height: 6),
                Text(
                  plugin.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: isInstalled
                ? null
                : () async {
                    HapticFeedback.mediumImpact();
                    final messenger = ScaffoldMessenger.of(context);
                    final success = await prov.installPlugin(plugin);
                    if (mounted) {
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(success
                              ? "Installed ${plugin.name}!"
                              : "Failed to install plugin."),
                          backgroundColor:
                              success ? AppColors.success : const Color(0xFFEF4444),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  },
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  isInstalled ? AppColors.surfaceLight : AppColors.primary,
              foregroundColor:
                  isInstalled ? AppColors.textMuted : Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              elevation: 0,
            ),
            child: Text(
              isInstalled ? "Installed" : "Install",
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TAB 3: REPOSITORIES
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildRepositoriesTab(
    BuildContext context,
    PluginProvider prov,
    ThemeProvider theme,
  ) {
    final repos = prov.repositories;
    final urls = prov.repositoryUrls;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Action banner: Add custom repo
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppColors.primary.withValues(alpha: 0.15),
                const Color(0xFF6366F1).withValues(alpha: 0.15),
              ],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.public_rounded, color: AppColors.primaryLight, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Public Git Repositories",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "Anyone can create and host plugins on GitHub. Add any public repo URL.",
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                onPressed: () => _showAddRepositoryDialog(context),
                icon: const Icon(Icons.add, size: 16),
                label: const Text("Add"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 18),
        Text(
          "Configured Repositories (${urls.length})",
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),

        ...urls.map((url) {
          final isOfficial = url == PluginService.officialRepoUrl;
          final repoModel = repos.firstWhere(
            (r) => r.repositoryUrl == url,
            orElse: () => PluginRepositoryModel(
              repositoryName: isOfficial ? "HeyEV Official Plugins" : "Custom Git Repo",
              repositoryUrl: url,
            ),
          );

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.cardBgColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isOfficial
                    ? AppColors.primary.withValues(alpha: 0.3)
                    : AppColors.glassBorder,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isOfficial ? Icons.verified_rounded : Icons.folder_shared_outlined,
                  color: isOfficial ? AppColors.primaryLight : AppColors.textMuted,
                  size: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              repoModel.repositoryName,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (isOfficial) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                "OFFICIAL",
                                style: TextStyle(
                                  color: AppColors.primaryLight,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        url,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                      ),
                      if (repoModel.plugins.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          "${repoModel.plugins.length} plugins available",
                          style: TextStyle(
                            color: AppColors.success,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!isOfficial)
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444), size: 20),
                    onPressed: () => prov.removeRepository(url),
                  ),
              ],
            ),
          );
        }),
      ],
    );
  }
}

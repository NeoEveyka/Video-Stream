import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../models/plugin_model.dart';
import '../../providers/plugin_provider.dart';
import '../../providers/theme_provider.dart';
import '../../utils/constants.dart';
import '../../utils/responsive_util.dart';
import '../../services/plugin_service.dart';
import '../../services/playback_settings_service.dart';
import 'plugin_catalog_screen.dart';
import 'hotpic/hotpic_explorer_screen.dart';
import 'vegamovies/vegamovies_explorer_screen.dart';
import 'gaiaflix/gaiaflix_explorer_screen.dart';
import 'framextv/framextv_explorer_screen.dart';
import 'kamababa/kamababa_explorer_screen.dart';
import 'desi49/desi49_explorer_screen.dart';
import 'mydesi/mydesi_explorer_screen.dart';

import 'pornhub/pornhub_explorer_screen.dart';
import 'xhamster/xhamster_explorer_screen.dart';
import 'pimpbunny/pimpbunny_explorer_screen.dart';
import 'tikporn/tikporn_explorer_screen.dart';
import '../study/study_home_screen.dart';
import '../profile/sub_screens/adult_content_settings_screen.dart';
import '../hd_movies/hd_movies_screen.dart';
import '../../utils/back_to_top_helper.dart';

class PluginsScreen extends StatefulWidget {
  const PluginsScreen({super.key});

  @override
  State<PluginsScreen> createState() => _PluginsScreenState();
}

class _PluginsScreenState extends State<PluginsScreen>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _installedSearchController = TextEditingController();

  // Filter States
  String _installedStatusFilter = 'All'; // 'All', 'Active', 'Disabled'
  String _selectedInstalledCategory = 'All';
  String _selectedDiscoverCategory = 'All';
  String _searchQuery = '';
  String _installedSearchQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    _installedSearchController.dispose();
    super.dispose();
  }

  // ── Category Definitions ──────────────────────────────────────────────────

  static const List<String> _categoryKeys = [
    'All',
    'Movies & Series',
    'Live TV',
    'Extractors',
    '18+ Adult',
    'Study',
    'Scrapers',
  ];

  List<String> _getAvailableCategories({required bool hideAdult}) {
    return _categoryKeys.where((cat) {
      if (cat == '18+ Adult' && hideAdult) return false;
      return true;
    }).toList();
  }

  String _getCategoryPureTitle(String cat) {
    switch (cat) {
      case 'Movies & Series':
        return 'Movies & Series';
      case 'Live TV':
        return 'Live TV';
      case 'Extractors':
        return 'Video Extractors';
      case '18+ Adult':
        return '18+ Adult Content';
      case 'Study':
        return 'Study & Courses';
      case 'Scrapers':
        return 'Web Scrapers';
      default:
        return 'All';
    }
  }

  IconData _getCategoryIcon(String cat) {
    switch (cat) {
      case 'Movies & Series':
        return Icons.movie_filter_rounded;
      case 'Live TV':
        return Icons.live_tv_rounded;
      case 'Extractors':
        return Icons.bolt_rounded;
      case '18+ Adult':
        return Icons.eighteen_up_rating_rounded;
      case 'Study':
        return Icons.school_rounded;
      case 'Scrapers':
        return Icons.language_rounded;
      default:
        return Icons.grid_view_rounded;
    }
  }

  Color _getCategoryColor(String cat) {
    switch (cat) {
      case 'Movies & Series':
        return const Color(0xFFE50914);
      case 'Live TV':
        return const Color(0xFFEC4899);
      case 'Extractors':
        return const Color(0xFF10B981);
      case '18+ Adult':
        return const Color(0xFFFF1744);
      case 'Study':
        return const Color(0xFF6366F1);
      case 'Scrapers':
        return const Color(0xFF38BDF8);
      default:
        return AppColors.primary;
    }
  }

  bool _pluginMatchesCategory(PluginModel p, String cat) {
    if (cat == 'All') return true;
    if (cat == '18+ Adult') return p.is18Plus;
    if (cat == 'Movies & Series') return p.isMoviesScraper && !p.is18Plus;
    if (cat == 'Live TV') return p.isIptv && !p.is18Plus;
    if (cat == 'Extractors') return p.isExtractor && !p.is18Plus;
    if (cat == 'Study') return p.isPWStudy && !p.is18Plus;
    if (cat == 'Scrapers') {
      return !p.is18Plus &&
          !p.isMoviesScraper &&
          !p.isIptv &&
          !p.isExtractor &&
          !p.isPWStudy;
    }
    return true;
  }

  String _getPluginCategoryDisplayName(PluginModel p) {
    if (p.is18Plus) return '18+ Adult';
    if (p.isPWStudy) return 'Study';
    if (p.isMoviesScraper) return 'Movies & Series';
    if (p.isIptv) return 'Live TV';
    if (p.isExtractor) return 'Extractor';
    return 'Web Scraper';
  }

  // ── Dialogs ───────────────────────────────────────────────────────────────

  void _showAddRepositoryDialog(BuildContext context) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: AppColors.glassBorder),
        ),
        title: Row(
          children: [
            Icon(Icons.add_link_rounded, color: AppColors.primaryLight, size: 20),
            const SizedBox(width: 8),
            Text(
              "Add Public Git Repo",
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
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
              "Paste GitHub URL or raw repo.json link:",
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
              decoration: InputDecoration(
                hintText: "https://raw.githubusercontent.com/.../repo.json",
                hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 11),
                filled: true,
                fillColor: AppColors.surfaceLight,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: AppColors.glassBorder),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
            child: const Text("Add"),
          ),
        ],
      ),
    );
  }

  void _showAddWebsitePluginDialog(BuildContext context) {
    final nameController = TextEditingController();
    final urlController = TextEditingController();
    bool isAdult = false;
    String detectedDomain = '';
    String? nameError;
    String? urlError;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: AppColors.glassBorder),
            ),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.language_rounded, color: Colors.white, size: 18),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "Add Website Plugin",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Any website can be added as a plugin with just its Name and URL. It will automatically show in your default Plugins list.",
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5, height: 1.3),
                  ),
                  const SizedBox(height: 14),

                  // Website Name field
                  Text(
                    "Website Name",
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: nameController,
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                    onChanged: (_) {
                      if (nameError != null) {
                        setDialogState(() => nameError = null);
                      }
                    },
                    decoration: InputDecoration(
                      hintText: "e.g. VegaMovies, CineBloom, BollyFlix",
                      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                      errorText: nameError,
                      prefixIcon: Icon(Icons.title_rounded, color: AppColors.primaryLight, size: 18),
                      filled: true,
                      fillColor: AppColors.surfaceLight,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: AppColors.glassBorder),
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Website URL field
                  Text(
                    "Website URL",
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: urlController,
                    keyboardType: TextInputType.url,
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                    onChanged: (val) {
                      setDialogState(() {
                        urlError = null;
                        var clean = val.trim();
                        if (clean.isNotEmpty && !clean.startsWith('http://') && !clean.startsWith('https://')) {
                          clean = 'https://$clean';
                        }
                        final parsed = Uri.tryParse(clean);
                        detectedDomain = parsed?.host ?? '';
                      });
                    },
                    decoration: InputDecoration(
                      hintText: "e.g. https://vegamovies.im or example.com",
                      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                      errorText: urlError,
                      prefixIcon: Icon(Icons.link_rounded, color: AppColors.primaryLight, size: 18),
                      filled: true,
                      fillColor: AppColors.surfaceLight,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: AppColors.glassBorder),
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),

                  // Live Domain & Favicon Preview
                  if (detectedDomain.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceLight.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.glassBorder),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: CachedNetworkImage(
                              imageUrl: 'https://www.google.com/s2/favicons?domain=$detectedDomain&sz=64',
                              width: 16,
                              height: 16,
                              memCacheWidth: 48,
                              fadeInDuration: const Duration(milliseconds: 120),
                              errorWidget: (_, _, _) => const Icon(Icons.public_rounded, size: 16, color: Colors.white70),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              detectedDomain,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: AppColors.primaryLight, fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: AppColors.success.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text("AUTO DETECTED", style: TextStyle(color: AppColors.success, fontSize: 8.5, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 12),
                  // 18+ Adult Toggle
                  Row(
                    children: [
                      Icon(Icons.eighteen_up_rating_rounded, color: isAdult ? const Color(0xFFFF1744) : AppColors.textMuted, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          "Mark as 18+ Adult Content",
                          style: TextStyle(color: AppColors.textPrimary, fontSize: 12),
                        ),
                      ),
                      Switch(
                        value: isAdult,
                        activeThumbColor: const Color(0xFFFF1744),
                        activeTrackColor: const Color(0xFFFF1744).withValues(alpha: 0.4),
                        onChanged: (v) {
                          setDialogState(() {
                            isAdult = v;
                          });
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text("Cancel", style: TextStyle(color: AppColors.textMuted)),
              ),
              ElevatedButton.icon(
                onPressed: () async {
                  final name = nameController.text.trim();
                  final rawUrl = urlController.text.trim();
                  if (name.isEmpty || rawUrl.isEmpty) {
                    setDialogState(() {
                      nameError = name.isEmpty ? "Please enter website name" : null;
                      urlError = rawUrl.isEmpty ? "Please enter website URL" : null;
                    });
                    return;
                  }

                  Navigator.pop(ctx);
                  final prov = context.read<PluginProvider>();
                  final messenger = ScaffoldMessenger.of(context);
                  final plugin = await prov.addQuickWebsitePlugin(
                    name: name,
                    url: rawUrl,
                    is18Plus: isAdult,
                  );

                  if (mounted) {
                    if (plugin != null) {
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text("🎉 '${plugin.name}' website plugin added successfully!"),
                          backgroundColor: AppColors.success,
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                      _tabController.animateTo(0);
                    } else {
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text("Failed to add website. Please check the URL format."),
                          backgroundColor: Color(0xFFEF4444),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  }
                },
                icon: const Icon(Icons.add_task_rounded, size: 16),
                label: const Text("Add Website Plugin"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          );
        },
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
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: AppColors.glassBorder),
        ),
        title: Row(
          children: [
            Icon(Icons.code_rounded, color: AppColors.primaryLight, size: 20),
            const SizedBox(width: 8),
            Text(
              "Import Custom Plugin",
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: () {
                Navigator.pop(ctx);
                _showAddWebsitePluginDialog(context);
              },
              borderRadius: BorderRadius.circular(10),
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.language_rounded, color: AppColors.primaryLight, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text("Add Website by Name & URL", style: TextStyle(color: AppColors.textPrimary, fontSize: 11.5, fontWeight: FontWeight.bold)),
                          Text("No JSON needed — 1-click install", style: TextStyle(color: AppColors.textSecondary, fontSize: 10)),
                        ],
                      ),
                    ),
                    Icon(Icons.arrow_forward_ios_rounded, color: AppColors.primaryLight, size: 12),
                  ],
                ),
              ),
            ),
            Text(
              "Or paste custom plugin JSON manifest / direct HTTP URL to install:",
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              maxLines: 5,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 11,
                fontFamily: 'monospace',
              ),
              decoration: InputDecoration(
                hintText: '{\n  "id": "my.custom.website",\n  "name": "My Site Scraper",\n  "type": "website_scraper"\n}',
                hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 11),
                filled: true,
                fillColor: AppColors.surfaceLight,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: AppColors.glassBorder),
                ),
                contentPadding: const EdgeInsets.all(10),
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

  void _showPluginInfoDialog(BuildContext context, PluginModel plugin) {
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
            _buildPluginIcon(plugin, size: 32),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    plugin.name,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    "v${plugin.version} • ${plugin.author}",
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (plugin.description.isNotEmpty) ...[
                Text(
                  plugin.description,
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 12),
              ],
              _buildInfoRow("Plugin ID", plugin.id),
              _buildInfoRow("Category", _getPluginCategoryDisplayName(plugin)),
              _buildInfoRow("Plugin Type", plugin.type.displayName),
              _buildInfoRow(
                "Status",
                plugin.isEnabled ? "Active (ON)" : "Disabled (OFF)",
                color: plugin.isEnabled ? AppColors.success : const Color(0xFFEF4444),
              ),
              if (plugin.supportedDomains.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  "Domains:",
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: plugin.supportedDomains.map((d) {
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceLight,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: AppColors.glassBorder),
                      ),
                      child: Text(
                        d,
                        style: TextStyle(color: AppColors.primaryLight, fontSize: 10),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Close"),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: color ?? AppColors.textPrimary,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Plugin Options Menu (Unified Single Button Header) ────────────────────

  void _showPluginOptionsMenu(
    BuildContext context,
    PluginProvider prov,
    bool hideAdult,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final theme = Provider.of<ThemeProvider>(ctx, listen: false);
        return Container(
          decoration: BoxDecoration(
            color: theme.cardBgColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            border: Border.all(color: AppColors.glassBorder),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 20,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Drag handle
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.textMuted.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Header
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF38BDF8), Color(0xFF6366F1)],
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.extension_rounded, color: Colors.white, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Plugins & Extensions",
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            "Tools, custom scrapers and preferences",
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      color: AppColors.textMuted,
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Divider(height: 1, color: AppColors.glassBorder),
                const SizedBox(height: 10),

                // Option 1: Add Website as Plugin
                _buildMenuActionTile(
                  icon: Icons.add_link_rounded,
                  iconColor: const Color(0xFF38BDF8),
                  title: "Add Any Website as Plugin",
                  subtitle: "Turn any streaming website into a custom plugin",
                  onTap: () {
                    Navigator.pop(ctx);
                    _showAddWebsitePluginDialog(context);
                  },
                ),

                // Option 2: Import Custom Plugin
                _buildMenuActionTile(
                  icon: Icons.file_download_outlined,
                  iconColor: const Color(0xFF8B5CF6),
                  title: "Import Custom Plugin",
                  subtitle: "Import plugin from JSON manifest or GitHub URL",
                  onTap: () {
                    Navigator.pop(ctx);
                    _showImportCustomPluginDialog(context);
                  },
                ),

                // Option 3: Refresh Repositories
                _buildMenuActionTile(
                  icon: Icons.refresh_rounded,
                  iconColor: const Color(0xFF10B981),
                  title: "Refresh Repositories",
                  subtitle: "Check for updates and re-sync all plugins",
                  onTap: () {
                    Navigator.pop(ctx);
                    prov.refresh();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("Refreshing plugins & repositories..."),
                        behavior: SnackBarBehavior.floating,
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                ),

                // Option 4: Add Git Repository
                _buildMenuActionTile(
                  icon: Icons.public_rounded,
                  iconColor: const Color(0xFFF59E0B),
                  title: "Add Git Repository",
                  subtitle: "Add a new GitHub community repository",
                  onTap: () {
                    Navigator.pop(ctx);
                    _showAddRepositoryDialog(context);
                  },
                ),

                // Option 5: 18+ Adult Filter
                _buildMenuActionTile(
                  icon: hideAdult ? Icons.shield_rounded : Icons.eighteen_up_rating_rounded,
                  iconColor: hideAdult ? const Color(0xFF10B981) : const Color(0xFFFF1744),
                  title: "18+ Adult Content Filter",
                  subtitle: hideAdult ? "Safe Mode is ON (Adult plugins hidden)" : "Adult content is currently ALLOWED",
                  badge: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: (hideAdult ? const Color(0xFF10B981) : const Color(0xFFFF1744)).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: (hideAdult ? const Color(0xFF10B981) : const Color(0xFFFF1744)).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      hideAdult ? "SAFE" : "18+ ON",
                      style: TextStyle(
                        color: hideAdult ? const Color(0xFF10B981) : const Color(0xFFFF1744),
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const AdultContentSettingsScreen(),
                      ),
                    );
                    if (mounted) setState(() {});
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMenuActionTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    Widget? badge,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: iconColor.withValues(alpha: 0.25)),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: 8),
                badge,
              ],
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }

  // ── Main Build (Overflow Fixed) ───────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = context.watch<ThemeProvider>();
    final pluginProv = context.watch<PluginProvider>();

    // Check adult content filter settings
    final bool hideAdult = PlaybackSettingsService.shouldHide18PlusPlugins;

    // Filter plugins based on adult setting
    final installedAll = pluginProv.installedPlugins.where((p) {
      if (p.id.toLowerCase().contains('auntymaza') || p.name.toLowerCase().contains('auntymaza')) return false;
      if (hideAdult && p.is18Plus) return false;
      return true;
    }).toList();

    return AutoScrollBackScope(
      child: Scaffold(
        backgroundColor: theme.backgroundColor,
        appBar: AppBar(
          backgroundColor: theme.cardBgColor,
          elevation: 0,
          titleSpacing: 0,
          leading: Navigator.canPop(context)
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_rounded, size: 22),
                  color: AppColors.textPrimary,
                  tooltip: "Back",
                  onPressed: () => BackToTopHelper.pop(context),
                )
              : null,
          title: Row(
            children: [
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF38BDF8), Color(0xFF6366F1)],
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.extension_rounded, color: Colors.white, size: 17),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  "Plugins & Extensions",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.surfaceLight,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.glassBorder),
                ),
                child: const Icon(Icons.more_vert_rounded, size: 19),
              ),
              tooltip: "Plugin Options & Tools",
              onPressed: () => _showPluginOptionsMenu(context, pluginProv, hideAdult),
            ),
            const SizedBox(width: 8),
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
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        "${installedAll.length}",
                        style: TextStyle(
                          color: AppColors.primaryLight,
                          fontSize: 10,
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
            _buildInstalledTab(context, pluginProv, theme, hideAdult),
            _buildDiscoverTab(context, pluginProv, theme, hideAdult),
            _buildRepositoriesTab(context, pluginProv, theme),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TAB 1: INSTALLED PLUGINS (COMPACT & SYSTEMATIC STRUCTURE)
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildInstalledTab(
    BuildContext context,
    PluginProvider prov,
    ThemeProvider theme,
    bool hideAdult,
  ) {
    final all = prov.installedPlugins.where((p) {
      if (p.id.toLowerCase().contains('auntymaza') || p.name.toLowerCase().contains('auntymaza')) return false;
      if (hideAdult && p.is18Plus) return false;
      return true;
    }).toList();

    final active = all.where((p) => p.isEnabled).toList();
    final disabled = all.where((p) => !p.isEnabled).toList();

    if (all.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surfaceLight,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.extension_off_rounded,
                  size: 40,
                  color: AppColors.textMuted.withValues(alpha: 0.5),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                "No Plugins Installed",
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                "Explore Movies, Live TV, Video Extractors and 18+ Adult plugins in Discover tab.",
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () => _tabController.animateTo(1),
                icon: const Icon(Icons.explore_rounded, size: 16),
                label: const Text("Explore Plugins"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Apply Active / Disabled filter
    List<PluginModel> statusFiltered = all;
    if (_installedStatusFilter == 'Active') {
      statusFiltered = active;
    } else if (_installedStatusFilter == 'Disabled') {
      statusFiltered = disabled;
    }

    // Available categories
    final availableCats = _getAvailableCategories(hideAdult: hideAdult);

    // Apply Category & Search filters
    List<PluginModel> displayList = statusFiltered.where((p) {
      return _pluginMatchesCategory(p, _selectedInstalledCategory);
    }).toList();

    if (_installedSearchQuery.trim().isNotEmpty) {
      final q = _installedSearchQuery.trim().toLowerCase();
      displayList = displayList.where((p) {
        return p.name.toLowerCase().contains(q) ||
            p.description.toLowerCase().contains(q) ||
            p.author.toLowerCase().contains(q) ||
            p.supportedDomains.any((d) => d.toLowerCase().contains(q));
      }).toList();
    }

    return Column(
      children: [
        // ── Compact Single-Header Summary, Search & Filter Bar ────────────────
        Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          decoration: BoxDecoration(
            color: theme.cardBgColor,
            border: Border(
              bottom: BorderSide(color: AppColors.glassBorder.withValues(alpha: 0.4)),
            ),
          ),
          child: Column(
            children: [
              // 1. Stats line
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: active.isNotEmpty ? AppColors.success : AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        "${active.length} Active • ${disabled.length} Disabled • ${all.length} Total",
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  GestureDetector(
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const AdultContentSettingsScreen()),
                      );
                      if (mounted) setState(() {});
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: hideAdult
                            ? const Color(0xFF10B981).withValues(alpha: 0.12)
                            : const Color(0xFFFF1744).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: hideAdult
                              ? const Color(0xFF10B981).withValues(alpha: 0.3)
                              : const Color(0xFFFF1744).withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            hideAdult ? Icons.shield_rounded : Icons.eighteen_up_rating_rounded,
                            size: 11,
                            color: hideAdult ? const Color(0xFF10B981) : const Color(0xFFFF1744),
                          ),
                          const SizedBox(width: 3),
                          Text(
                            hideAdult ? "18+ Safe" : "18+ Allowed",
                            style: TextStyle(
                              color: hideAdult ? const Color(0xFF10B981) : const Color(0xFFFF1744),
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),

              // 2. Installed Search Bar
              SizedBox(
                height: 36,
                child: TextField(
                  controller: _installedSearchController,
                  onChanged: (val) => setState(() => _installedSearchQuery = val),
                  style: TextStyle(color: AppColors.textPrimary, fontSize: 12.5),
                  decoration: InputDecoration(
                    hintText: "Search installed plugins...",
                    hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                    prefixIcon: Icon(Icons.search_rounded, color: AppColors.textMuted, size: 17),
                    suffixIcon: _installedSearchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 16),
                            color: AppColors.textMuted,
                            onPressed: () {
                              _installedSearchController.clear();
                              setState(() => _installedSearchQuery = '');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: AppColors.surfaceLight,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: AppColors.glassBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: AppColors.glassBorder),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                  ),
                ),
              ),
              const SizedBox(height: 7),

              // 3. Compact Unified Horizontal Filter Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildCompactChip(
                      label: "All (${all.length})",
                      isSelected: _selectedInstalledCategory == 'All' && _installedStatusFilter == 'All',
                      onTap: () {
                        setState(() {
                          _selectedInstalledCategory = 'All';
                          _installedStatusFilter = 'All';
                        });
                      },
                    ),
                    const SizedBox(width: 5),
                    _buildCompactChip(
                      label: "🟢 Active (${active.length})",
                      isSelected: _installedStatusFilter == 'Active',
                      onTap: () {
                        setState(() {
                          _installedStatusFilter = _installedStatusFilter == 'Active' ? 'All' : 'Active';
                        });
                      },
                    ),
                    const SizedBox(width: 5),
                    _buildCompactChip(
                      label: "⚪ Disabled (${disabled.length})",
                      isSelected: _installedStatusFilter == 'Disabled',
                      onTap: () {
                        setState(() {
                          _installedStatusFilter = _installedStatusFilter == 'Disabled' ? 'All' : 'Disabled';
                        });
                      },
                    ),
                    const SizedBox(width: 8),
                    Container(width: 1, height: 16, color: AppColors.glassBorder),
                    const SizedBox(width: 8),

                    // Category Chips
                    for (final cat in availableCats.where((c) => c != 'All')) ...[
                      () {
                        final count = all.where((p) => _pluginMatchesCategory(p, cat)).length;
                        final isSel = _selectedInstalledCategory == cat;
                        return _buildCompactCategoryChip(
                          cat: cat,
                          count: count,
                          isSelected: isSel,
                          onTap: () {
                            setState(() {
                              _selectedInstalledCategory = isSel ? 'All' : cat;
                            });
                          },
                        );
                      }(),
                      const SizedBox(width: 5),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),

        // ── Content Area: Compact Cards ───────────────────────────────────────
        Expanded(
          child: displayList.isEmpty
              ? _buildCompactEmptyState(
                  title: "No plugins found in this filter",
                  onReset: () {
                    _installedSearchController.clear();
                    setState(() {
                      _installedSearchQuery = '';
                      _selectedInstalledCategory = 'All';
                      _installedStatusFilter = 'All';
                    });
                  },
                )
              : (_selectedInstalledCategory == 'All' && _installedSearchQuery.trim().isEmpty)
                  ? _buildStructuredGroupedInstalledList(
                      context, statusFiltered, prov, theme, hideAdult)
                  : Builder(
                      builder: (ctx) {
                        final isDesktop = ResponsiveUtil.isDesktop(ctx);
                        final isTablet = ResponsiveUtil.isTablet(ctx);
                        final cols = isDesktop ? 3 : (isTablet ? 2 : 1);
                        if (cols > 1) {
                          return GridView.builder(
                            scrollCacheExtent: const ScrollCacheExtent.pixels(500.0),
                            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                            itemCount: displayList.length,
                            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: cols,
                              mainAxisExtent: 168,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                            ),
                            itemBuilder: (context, index) => _buildInstalledPluginCard(
                              context,
                              displayList[index],
                              prov,
                              theme,
                              margin: EdgeInsets.zero,
                            ),
                          );
                        }
                        return ListView.builder(
                          scrollCacheExtent: const ScrollCacheExtent.pixels(500.0),
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                          itemCount: displayList.length,
                          itemBuilder: (context, index) => _buildInstalledPluginCard(
                            context,
                            displayList[index],
                            prov,
                            theme,
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Widget _buildCompactChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppColors.primaryLight : AppColors.glassBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : AppColors.textSecondary,
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildCompactCategoryChip({
    required String cat,
    required int count,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final color = _getCategoryColor(cat);
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? color.withValues(alpha: 0.18) : AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? color : AppColors.glassBorder,
            width: isSelected ? 1.2 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_getCategoryIcon(cat), size: 12, color: isSelected ? color : AppColors.textMuted),
            const SizedBox(width: 4),
            Text(
              _getCategoryPureTitle(cat),
              style: TextStyle(
                color: isSelected ? AppColors.textPrimary : AppColors.textSecondary,
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0.5),
              decoration: BoxDecoration(
                color: isSelected ? color : AppColors.glassBorder,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                "$count",
                style: TextStyle(
                  color: isSelected ? Colors.white : AppColors.textMuted,
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickAddWebsiteBanner(BuildContext context, ThemeProvider theme) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.16),
            const Color(0xFF8B5CF6).withValues(alpha: 0.08),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.primaryLight.withValues(alpha: 0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(10),
              boxShadow: AppColors.glowShadow,
            ),
            child: const Icon(Icons.add_link_rounded, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Add Any Website as Plugin",
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  "Enter only Name & URL to browse in default UI",
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 10.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton.icon(
            onPressed: () => _showAddWebsitePluginDialog(context),
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text("Add Site"),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStructuredGroupedInstalledList(
    BuildContext context,
    List<PluginModel> list,
    PluginProvider prov,
    ThemeProvider theme,
    bool hideAdult,
  ) {
    final availableCats = _getAvailableCategories(hideAdult: hideAdult)
        .where((c) => c != 'All')
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 16),
      children: [
        _buildQuickAddWebsiteBanner(context, theme),
        for (final cat in availableCats) ...[
          () {
            final catPlugins = list.where((p) => _pluginMatchesCategory(p, cat)).toList();
            if (catPlugins.isEmpty) return const SizedBox.shrink();

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildCategorySectionHeader(
                  title: _getCategoryPureTitle(cat),
                  count: catPlugins.length,
                  color: _getCategoryColor(cat),
                  icon: _getCategoryIcon(cat),
                ),
                Builder(
                  builder: (ctx) {
                    final isDesktop = ResponsiveUtil.isDesktop(ctx);
                    final isTablet = ResponsiveUtil.isTablet(ctx);
                    final cols = isDesktop ? 3 : (isTablet ? 2 : 1);
                    if (cols > 1) {
                      return GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: catPlugins.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          mainAxisExtent: 168,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                        ),
                        itemBuilder: (context, i) => _buildInstalledPluginCard(
                          context,
                          catPlugins[i],
                          prov,
                          theme,
                          margin: EdgeInsets.zero,
                        ),
                      );
                    }
                    return Column(
                      children: catPlugins.map((plugin) => _buildInstalledPluginCard(
                        context,
                        plugin,
                        prov,
                        theme,
                      )).toList(),
                    );
                  },
                ),
                const SizedBox(height: 6),
              ],
            );
          }(),
        ],
      ],
    );
  }

  Widget _buildCategorySectionHeader({
    required String title,
    required int count,
    required Color color,
    required IconData icon,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(icon, color: color, size: 13),
          ),
          const SizedBox(width: 7),
          Text(
            title,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              "$count",
              style: TextStyle(
                color: color,
                fontSize: 9.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Systematic & Structured Installed Plugin Card ─────────────────────────

  Widget _buildInstalledPluginCard(
    BuildContext context,
    PluginModel plugin,
    PluginProvider prov,
    ThemeProvider theme, {
    EdgeInsetsGeometry margin = const EdgeInsets.only(bottom: 10),
  }) {
    final isEnabled = plugin.isEnabled;
    final catColor = _getCategoryColor(plugin.categoryGroup);
    final isCorePlugin = plugin.isHdhub || plugin.isFrameXTV;

    return RepaintBoundary(
      child: Container(
        margin: margin,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: theme.cardBgColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isEnabled
                ? (plugin.is18Plus
                    ? const Color(0xFFFF1744).withValues(alpha: 0.35)
                    : AppColors.primary.withValues(alpha: 0.35))
                : AppColors.glassBorder.withValues(alpha: 0.5),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isEnabled ? 0.08 : 0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Icon + Title & Badges + Switch
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildPluginIcon(plugin, size: 38),
                const SizedBox(width: 10),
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
                                color: isEnabled ? AppColors.textPrimary : AppColors.textSecondary,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          if (plugin.is18Plus) ...[
                            _build18PlusBadge(),
                            const SizedBox(width: 4),
                          ],
                          if (plugin.isPWStudy) ...[
                            _buildStudyBadge(),
                            const SizedBox(width: 4),
                          ],
                          if (isCorePlugin) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFF6366F1).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.35)),
                              ),
                              child: const Text(
                                "CORE",
                                style: TextStyle(
                                  color: Color(0xFF6366F1),
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                          ],
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceLight,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: AppColors.glassBorder),
                            ),
                            child: Text(
                              "v${plugin.version}",
                              style: TextStyle(color: AppColors.textMuted, fontSize: 9, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: isEnabled
                                  ? AppColors.success.withValues(alpha: 0.15)
                                  : Colors.red.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              isEnabled ? "● ON" : "○ OFF",
                              style: TextStyle(
                                color: isEnabled ? AppColors.success : const Color(0xFFEF4444),
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: catColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              _getPluginCategoryDisplayName(plugin),
                              style: TextStyle(color: catColor, fontSize: 9, fontWeight: FontWeight.bold),
                            ),
                          ),
                          Text(
                            "by ${plugin.author}",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: AppColors.textMuted, fontSize: 10),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Transform.scale(
                  scale: 0.78,
                  child: Switch(
                    value: isEnabled,
                    activeThumbColor: plugin.is18Plus ? const Color(0xFFFF1744) : AppColors.primaryLight,
                    activeTrackColor: plugin.is18Plus
                        ? const Color(0xFFFF1744).withValues(alpha: 0.4)
                        : AppColors.primary.withValues(alpha: 0.5),
                    inactiveThumbColor: Colors.grey.shade400,
                    inactiveTrackColor: AppColors.surfaceLight,
                    onChanged: (val) {
                      HapticFeedback.selectionClick();
                      prov.togglePlugin(plugin.id, val);
                    },
                  ),
                ),
              ],
            ),

            // Row 2: Description
            if (plugin.description.isNotEmpty) ...[
              const SizedBox(height: 7),
              Text(
                plugin.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5, height: 1.3),
              ),
            ],

            // Row 3: Systematic Bottom Actions Row
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Primary Action Button (Open / Explore)
                Flexible(
                  child: _buildPluginActionButton(context, plugin, prov, isEnabled),
                ),
                const SizedBox(width: 8),

                // Utility Actions (Info & Delete / Uninstall)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Info Button
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => _showPluginInfoDialog(context, plugin),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceLight,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppColors.glassBorder),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.info_outline_rounded, size: 14, color: AppColors.textSecondary),
                              const SizedBox(width: 3.5),
                              Text(
                                "Info",
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),

                    // Delete / Uninstall Button (Unified on EVERY card)
                    if (prov.isPluginUninstalling(plugin.id))
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFFEF4444),
                          ),
                        ),
                      )
                    else
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: prov.isPluginBusy(plugin.id)
                              ? null
                              : () => _showUninstallDialog(context, plugin, prov),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(0xFFEF4444).withValues(alpha: 0.25),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444), size: 14),
                                SizedBox(width: 3.5),
                                Text(
                                  "Delete",
                                  style: TextStyle(
                                    color: Color(0xFFEF4444),
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPluginActionButton(
    BuildContext context,
    PluginModel plugin,
    PluginProvider prov,
    bool isEnabled,
  ) {
    String label;
    IconData icon;
    Color color;
    VoidCallback onTap;

    if (plugin.isHotPic) {
      label = isEnabled ? "Explore HotPic" : "Turn ON & Explore";
      icon = Icons.local_fire_department_rounded;
      color = const Color(0xFFFF1744);
      onTap = () {
        if (!isEnabled) prov.togglePlugin(plugin.id, true);
        Navigator.push(context, MaterialPageRoute(builder: (_) => const HotPicExplorerScreen()));
      };
    } else if (plugin.isKamaBaba) {
      label = isEnabled ? "Explore KamaBaba" : "Turn ON & Explore";
      icon = Icons.play_circle_fill_rounded;
      color = const Color(0xFFFF6D00);
      onTap = () {
        if (!isEnabled) prov.togglePlugin(plugin.id, true);
        Navigator.push(context, MaterialPageRoute(builder: (_) => const KamaBabaExplorerScreen()));
      };
    } else if (plugin.isDesi49) {
      label = isEnabled ? "Explore Desi49" : "Turn ON & Explore";
      icon = Icons.bolt_rounded;
      color = const Color(0xFFE91E63);
      onTap = () {
        if (!isEnabled) prov.togglePlugin(plugin.id, true);
        Navigator.push(context, MaterialPageRoute(builder: (_) => const Desi49ExplorerScreen()));
      };

    } else if (plugin.isMydesi) {
      label = isEnabled ? "Explore Mydesi" : "Turn ON & Explore";
      icon = Icons.bolt_rounded;
      color = const Color(0xFFE91E63);
      onTap = () {
        if (!isEnabled) prov.togglePlugin(plugin.id, true);
        Navigator.push(context, MaterialPageRoute(builder: (_) => const MydesiExplorerScreen()));
      };

    } else if (plugin.isPornhub) {
      label = isEnabled ? "Explore Pornhub" : "Turn ON & Explore";
      icon = Icons.play_circle_fill_rounded;
      color = const Color(0xFFFFA31A);
      onTap = () {
        if (!isEnabled) prov.togglePlugin(plugin.id, true);
        Navigator.push(context, MaterialPageRoute(builder: (_) => const PornhubExplorerScreen()));
      };

    } else if (plugin.isXHamster) {
      label = isEnabled ? "Explore xHamster" : "Turn ON & Explore";
      icon = Icons.play_circle_fill_rounded;
      color = const Color(0xFFFF2D55);
      onTap = () {
        if (!isEnabled) prov.togglePlugin(plugin.id, true);
        Navigator.push(context, MaterialPageRoute(builder: (_) => const XHamsterExplorerScreen()));
      };
    } else if (plugin.isPimpbunny) {
      label = isEnabled ? "Explore PimpBunny" : "Turn ON & Explore";
      icon = Icons.play_circle_fill_rounded;
      color = const Color(0xFFFF1B79);
      onTap = () {
        if (!isEnabled) prov.togglePlugin(plugin.id, true);
        Navigator.push(context, MaterialPageRoute(builder: (_) => const PimpbunnyExplorerScreen()));
      };
    } else if (plugin.isTikPorn) {
      label = isEnabled ? "Explore TikPorn Reels" : "Turn ON & Explore";
      icon = Icons.play_circle_fill_rounded;
      color = const Color(0xFFFF1744);
      onTap = () {
        if (!isEnabled) prov.togglePlugin(plugin.id, true);
        Navigator.push(context, MaterialPageRoute(builder: (_) => const TikPornExplorerScreen()));
      };
    } else if (plugin.isPWStudy) {
      label = isEnabled ? "Open Study" : "Turn ON & Open";
      icon = Icons.school_rounded;
      color = const Color(0xFF6366F1);
      onTap = () {
        if (!isEnabled) prov.togglePlugin(plugin.id, true);
        Navigator.push(context, MaterialPageRoute(builder: (_) => const StudyHomeScreen()));
      };
    } else if (plugin.isVegaMovies) {
      label = isEnabled ? "Explore Vega" : "Turn ON & Explore";
      icon = Icons.movie_filter_rounded;
      color = const Color(0xFFE50914);
      onTap = () {
        if (!isEnabled) prov.togglePlugin(plugin.id, true);
        Navigator.push(context, MaterialPageRoute(builder: (_) => const VegaMoviesExplorerScreen()));
      };
    } else if (plugin.isGaiaFlix) {
      label = isEnabled ? "Explore Gaia" : "Turn ON & Explore";
      icon = Icons.movie_creation_rounded;
      color = const Color(0xFF6366F1);
      onTap = () {
        if (!isEnabled) prov.togglePlugin(plugin.id, true);
        Navigator.push(context, MaterialPageRoute(builder: (_) => const GaiaFlixExplorerScreen()));
      };
    } else if (plugin.isHdhub) {
      label = isEnabled ? "Explore HDHub" : "Turn ON & Explore";
      icon = Icons.movie_filter_rounded;
      color = const Color(0xFFE50914);
      onTap = () {
        if (!isEnabled) prov.togglePlugin(plugin.id, true);
        Navigator.push(context, MaterialPageRoute(builder: (_) => const HdMoviesScreen()));
      };
    } else if (plugin.isFrameXTV) {
      label = isEnabled ? "Explore FrameX" : "Turn ON & Explore";
      icon = Icons.movie_filter_rounded;
      color = const Color(0xFF6366F1);
      onTap = () {
        if (!isEnabled) prov.togglePlugin(plugin.id, true);
        Navigator.push(context, MaterialPageRoute(builder: (_) => const FrameXTVExplorerScreen()));
      };
    } else if (plugin.isScraper || plugin.isIptv) {
      label = isEnabled ? (plugin.isIptv ? "Watch TV" : "Browse") : "Turn ON";
      icon = plugin.isIptv ? Icons.live_tv_rounded : Icons.travel_explore_rounded;
      color = isEnabled ? AppColors.primary : AppColors.surfaceLight;
      onTap = () {
        if (!isEnabled) prov.togglePlugin(plugin.id, true);
        Navigator.push(context, MaterialPageRoute(builder: (_) => PluginCatalogScreen(plugin: plugin)));
      };
    } else {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: isEnabled ? AppColors.success.withValues(alpha: 0.12) : Colors.grey.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isEnabled ? AppColors.success.withValues(alpha: 0.3) : AppColors.glassBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(isEnabled ? Icons.check_circle_rounded : Icons.radio_button_unchecked, color: isEnabled ? AppColors.success : AppColors.textMuted, size: 13),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                isEnabled ? "Active in Extractor" : "Disabled in Extractor",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: isEnabled ? AppColors.success : AppColors.textMuted, fontSize: 10.5, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      );
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.3),
                blurRadius: 4,
                offset: const Offset(0, 1.5),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: Colors.white),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showUninstallDialog(BuildContext context, PluginModel plugin, PluginProvider prov) {
    if (plugin.isHdhub || plugin.isFrameXTV) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: AppColors.glassBorder),
          ),
          title: Row(
            children: const [
              Icon(Icons.shield_rounded, color: Color(0xFF6366F1), size: 22),
              SizedBox(width: 8),
              Text("Core Built-in Plugin", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Text(
            "${plugin.name} is a core built-in system plugin and cannot be uninstalled. However, you can easily disable it using the switch toggle if you do not want to use it.",
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text("Got it"),
            ),
            if (plugin.isEnabled)
              ElevatedButton.icon(
                icon: const Icon(Icons.power_settings_new_rounded, size: 14),
                onPressed: () {
                  Navigator.pop(ctx);
                  prov.togglePlugin(plugin.id, false);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text("Disabled ${plugin.name}"),
                      behavior: SnackBarBehavior.floating,
                      duration: const Duration(seconds: 2),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEF4444),
                  foregroundColor: Colors.white,
                ),
                label: const Text("Turn OFF"),
              ),
          ],
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: AppColors.glassBorder),
        ),
        title: Row(
          children: const [
            Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444), size: 22),
            SizedBox(width: 8),
            Text("Uninstall Plugin?", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          "Are you sure you want to remove ${plugin.name}? You can reinstall it anytime from the Discover tab.",
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Cancel"),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.delete_forever_rounded, size: 14),
            onPressed: () async {
              Navigator.pop(ctx);
              final messenger = ScaffoldMessenger.of(context);
              await prov.uninstallPlugin(plugin.id);
              if (context.mounted) {
                messenger.showSnackBar(
                  SnackBar(
                    content: Text("Uninstalled ${plugin.name}"),
                    behavior: SnackBarBehavior.floating,
                    duration: const Duration(seconds: 2),
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            label: const Text("Uninstall"),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TAB 2: DISCOVER (COMPACT & SYSTEMATIC STRUCTURE)
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildDiscoverTab(
    BuildContext context,
    PluginProvider prov,
    ThemeProvider theme,
    bool hideAdult,
  ) {
    final available = prov.availablePlugins.where((p) {
      if (p.id.toLowerCase().contains('auntymaza') || p.name.toLowerCase().contains('auntymaza')) return false;
      if (hideAdult && p.is18Plus) return false;
      return true;
    }).toList();

    final categories = _getAvailableCategories(hideAdult: hideAdult);

    // Filter by category
    List<PluginModel> filtered = available.where((p) {
      return _pluginMatchesCategory(p, _selectedDiscoverCategory);
    }).toList();

    // Filter by search
    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.trim().toLowerCase();
      filtered = filtered.where((p) {
        return p.name.toLowerCase().contains(q) ||
            p.description.toLowerCase().contains(q) ||
            p.author.toLowerCase().contains(q) ||
            p.supportedDomains.any((d) => d.toLowerCase().contains(q));
      }).toList();
    }

    return Column(
      children: [
        // Compact Search & Category bar
        Container(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
          color: theme.cardBgColor,
          child: Column(
            children: [
              SizedBox(
                height: 38,
                child: TextField(
                  controller: _searchController,
                  onChanged: (val) => setState(() => _searchQuery = val),
                  style: TextStyle(color: AppColors.textPrimary, fontSize: 12.5),
                  decoration: InputDecoration(
                    hintText: "Search plugins by name, domain, tag...",
                    hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                    prefixIcon: Icon(Icons.search_rounded, color: AppColors.textMuted, size: 18),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 16),
                            color: AppColors.textMuted,
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: AppColors.surfaceLight,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: AppColors.glassBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: AppColors.glassBorder),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildCompactChip(
                      label: "All (${available.length})",
                      isSelected: _selectedDiscoverCategory == 'All',
                      onTap: () => setState(() => _selectedDiscoverCategory = 'All'),
                    ),
                    const SizedBox(width: 5),
                    for (final cat in categories.where((c) => c != 'All')) ...[
                      () {
                        final count = available.where((p) => _pluginMatchesCategory(p, cat)).length;
                        final isSel = _selectedDiscoverCategory == cat;
                        return _buildCompactCategoryChip(
                          cat: cat,
                          count: count,
                          isSelected: isSel,
                          onTap: () => setState(() => _selectedDiscoverCategory = isSel ? 'All' : cat),
                        );
                      }(),
                      const SizedBox(width: 5),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),

        // Content Area
        Expanded(
          child: prov.isLoading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: () => prov.refresh(),
                  color: AppColors.primaryLight,
                  child: filtered.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            const SizedBox(height: 80),
                            _buildCompactEmptyState(
                              title: "No plugins found",
                              onReset: () {
                                _searchController.clear();
                                setState(() {
                                  _searchQuery = '';
                                  _selectedDiscoverCategory = 'All';
                                });
                              },
                            ),
                          ],
                        )
                      : (_selectedDiscoverCategory == 'All' && _searchQuery.isEmpty)
                          ? _buildStructuredGroupedDiscoverList(context, available, prov, theme, hideAdult)
                          : Builder(
                              builder: (ctx) {
                                final isDesktop = ResponsiveUtil.isDesktop(ctx);
                                final isTablet = ResponsiveUtil.isTablet(ctx);
                                final cols = isDesktop ? 3 : (isTablet ? 2 : 1);
                                if (cols > 1) {
                                  return GridView.builder(
                                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                                    itemCount: filtered.length,
                                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: cols,
                                      mainAxisExtent: 168,
                                      crossAxisSpacing: 10,
                                      mainAxisSpacing: 10,
                                    ),
                                    itemBuilder: (context, index) {
                                      final plugin = filtered[index];
                                      final isInstalled = prov.installedPlugins.any((ip) => ip.id == plugin.id);
                                      return _buildDiscoverPluginCard(
                                        context,
                                        plugin,
                                        isInstalled,
                                        prov,
                                        theme,
                                        margin: EdgeInsets.zero,
                                      );
                                    },
                                  );
                                }
                                return ListView.builder(
                                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                                  itemCount: filtered.length,
                                  itemBuilder: (context, index) {
                                    final plugin = filtered[index];
                                    final isInstalled = prov.installedPlugins.any((ip) => ip.id == plugin.id);
                                    return _buildDiscoverPluginCard(context, plugin, isInstalled, prov, theme);
                                  },
                                );
                              },
                            ),
                ),
        ),
      ],
    );
  }

  Widget _buildStructuredGroupedDiscoverList(
    BuildContext context,
    List<PluginModel> list,
    PluginProvider prov,
    ThemeProvider theme,
    bool hideAdult,
  ) {
    final availableCats = _getAvailableCategories(hideAdult: hideAdult)
        .where((c) => c != 'All')
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 16),
      children: [
        for (final cat in availableCats) ...[
          () {
            final catPlugins = list.where((p) => _pluginMatchesCategory(p, cat)).toList();
            if (catPlugins.isEmpty) return const SizedBox.shrink();

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildCategorySectionHeader(
                  title: _getCategoryPureTitle(cat),
                  count: catPlugins.length,
                  color: _getCategoryColor(cat),
                  icon: _getCategoryIcon(cat),
                ),
                Builder(
                  builder: (ctx) {
                    final isDesktop = ResponsiveUtil.isDesktop(ctx);
                    final isTablet = ResponsiveUtil.isTablet(ctx);
                    final cols = isDesktop ? 3 : (isTablet ? 2 : 1);
                    if (cols > 1) {
                      return GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: catPlugins.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          mainAxisExtent: 168,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                        ),
                        itemBuilder: (context, i) {
                          final plugin = catPlugins[i];
                          final isInstalled = prov.installedPlugins.any((ip) => ip.id == plugin.id);
                          return _buildDiscoverPluginCard(
                            context,
                            plugin,
                            isInstalled,
                            prov,
                            theme,
                            margin: EdgeInsets.zero,
                          );
                        },
                      );
                    }
                    return Column(
                      children: catPlugins.map((plugin) {
                        final isInstalled = prov.installedPlugins.any((ip) => ip.id == plugin.id);
                        return _buildDiscoverPluginCard(context, plugin, isInstalled, prov, theme);
                      }).toList(),
                    );
                  },
                ),
                const SizedBox(height: 6),
              ],
            );
          }(),
        ],
      ],
    );
  }

  Widget _buildDiscoverPluginCard(
    BuildContext context,
    PluginModel plugin,
    bool isInstalled,
    PluginProvider prov,
    ThemeProvider theme, {
    EdgeInsetsGeometry margin = const EdgeInsets.only(bottom: 10),
  }) {
    final catColor = _getCategoryColor(plugin.categoryGroup);
    final isCorePlugin = plugin.isHdhub || plugin.isFrameXTV;

    return RepaintBoundary(
      child: Container(
        margin: margin,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: theme.cardBgColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: plugin.is18Plus
                ? const Color(0xFFFF1744).withValues(alpha: 0.35)
                : AppColors.glassBorder.withValues(alpha: 0.6),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Icon + Title & Badges
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildPluginIcon(plugin, size: 38),
                const SizedBox(width: 10),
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
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          if (plugin.is18Plus) ...[
                            _build18PlusBadge(),
                            const SizedBox(width: 4),
                          ],
                          if (plugin.isPWStudy) ...[
                            _buildStudyBadge(),
                            const SizedBox(width: 4),
                          ],
                          if (isCorePlugin) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFF6366F1).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.35)),
                              ),
                              child: const Text(
                                "CORE",
                                style: TextStyle(
                                  color: Color(0xFF6366F1),
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                          ],
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceLight,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: AppColors.glassBorder),
                            ),
                            child: Text(
                              "v${plugin.version}",
                              style: TextStyle(color: AppColors.textMuted, fontSize: 9, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: catColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              _getPluginCategoryDisplayName(plugin),
                              style: TextStyle(color: catColor, fontSize: 9.5, fontWeight: FontWeight.bold),
                            ),
                          ),
                          Text(
                            "by ${plugin.author}",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: AppColors.textMuted, fontSize: 10),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // Description
            if (plugin.description.isNotEmpty) ...[
              const SizedBox(height: 7),
              Text(
                plugin.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5, height: 1.3),
              ),
            ],

            // Action Row: Systematic & Consistent
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Left: Primary Action (Install OR Open)
                if (isInstalled)
                  () {
                    final installedPlugin = prov.installedPlugins.firstWhere(
                      (p) => p.id == plugin.id,
                      orElse: () => plugin,
                    );
                    return Flexible(
                      child: _buildPluginActionButton(
                        context,
                        installedPlugin,
                        prov,
                        installedPlugin.isEnabled,
                      ),
                    );
                  }()
                else if (prov.isPluginInstalling(plugin.id))
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: (plugin.is18Plus ? const Color(0xFFFF1744) : AppColors.primary).withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(width: 6),
                        Text(
                          "Installing...",
                          style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  )
                else
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: prov.isPluginBusy(plugin.id)
                          ? null
                          : () async {
                              HapticFeedback.mediumImpact();
                              final messenger = ScaffoldMessenger.of(context);
                              final success = await prov.installPlugin(plugin);
                              if (context.mounted) {
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(success ? "Installed ${plugin.name}!" : "Failed to install plugin."),
                                    backgroundColor: success ? AppColors.success : const Color(0xFFEF4444),
                                    behavior: SnackBarBehavior.floating,
                                    duration: const Duration(seconds: 2),
                                  ),
                                );
                              }
                            },
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: plugin.is18Plus
                                ? [const Color(0xFFFF1744), const Color(0xFFFF5252)]
                                : [AppColors.primary, AppColors.primaryLight],
                          ),
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: (plugin.is18Plus ? const Color(0xFFFF1744) : AppColors.primary).withValues(alpha: 0.3),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.download_rounded, size: 14, color: Colors.white),
                            SizedBox(width: 5),
                            Text(
                              "Install",
                              style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                const SizedBox(width: 8),

                // Right: Utility Actions (Info & Delete if installed)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Info Button
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => _showPluginInfoDialog(context, plugin),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceLight,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppColors.glassBorder),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.info_outline_rounded, size: 14, color: AppColors.textSecondary),
                              const SizedBox(width: 3.5),
                              Text(
                                "Info",
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    if (isInstalled) ...[
                      const SizedBox(width: 6),
                      // Delete / Uninstall button
                      if (prov.isPluginUninstalling(plugin.id))
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFFEF4444),
                            ),
                          ),
                        )
                      else
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: prov.isPluginBusy(plugin.id)
                                ? null
                                : () => _showUninstallDialog(context, plugin, prov),
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: const Color(0xFFEF4444).withValues(alpha: 0.25),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444), size: 14),
                                  SizedBox(width: 3.5),
                                  Text(
                                    "Delete",
                                    style: TextStyle(
                                      color: Color(0xFFEF4444),
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── Badges & Helpers ──────────────────────────────────────────────────────

  Widget _build18PlusBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFF1744), Color(0xFFFF5252)],
        ),
        borderRadius: BorderRadius.circular(4),
      ),
      child: const Text(
        "18+",
        style: TextStyle(
          color: Colors.white,
          fontSize: 8.5,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }

  Widget _buildStudyBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
        ),
        borderRadius: BorderRadius.circular(4),
      ),
      child: const Text(
        "STUDY",
        style: TextStyle(
          color: Colors.white,
          fontSize: 8.5,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }

  Widget _buildPluginIcon(PluginModel plugin, {double size = 36}) {
    if (plugin.isMydesi) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFE11D48), Color(0xFFFB7185)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(8),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFE11D48).withValues(alpha: 0.35),
              blurRadius: 4,
              offset: const Offset(0, 1.5),
            ),
          ],
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              RichText(
                text: const TextSpan(
                  children: [
                    TextSpan(
                      text: "My",
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 9.5,
                        letterSpacing: -0.5,
                      ),
                    ),
                    TextSpan(
                      text: "desi",
                      style: TextStyle(
                        color: Color(0xFFFFD54F),
                        fontWeight: FontWeight.w900,
                        fontSize: 9.5,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ],
                ),
              ),
              const Text(
                "18+",
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 6.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (plugin.iconUrl.isNotEmpty && !plugin.iconUrl.toLowerCase().endsWith('.svg')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: CachedNetworkImage(
          imageUrl: plugin.iconUrl,
          width: size,
          height: size,
          fit: BoxFit.cover,
          memCacheWidth: 128,
          maxWidthDiskCache: 256,
          fadeInDuration: const Duration(milliseconds: 120),
          placeholder: (_, _) => _buildFallbackIcon(plugin, size: size),
          errorWidget: (_, _, _) => _buildFallbackIcon(plugin, size: size),
        ),
      );
    }
    return _buildFallbackIcon(plugin, size: size);
  }

  Widget _buildFallbackIcon(PluginModel plugin, {double size = 36}) {
    IconData iconData;
    Color color;

    if (plugin.is18Plus) {
      iconData = Icons.eighteen_up_rating_rounded;
      color = const Color(0xFFFF1744);
    } else if (plugin.isPWStudy) {
      iconData = Icons.school_rounded;
      color = const Color(0xFF6366F1);
    } else if (plugin.isMoviesScraper) {
      iconData = Icons.movie_filter_rounded;
      color = const Color(0xFFF59E0B);
    } else if (plugin.isIptv) {
      iconData = Icons.live_tv_rounded;
      color = const Color(0xFFEC4899);
    } else if (plugin.isExtractor) {
      iconData = Icons.offline_bolt_rounded;
      color = const Color(0xFF10B981);
    } else {
      iconData = Icons.language_rounded;
      color = const Color(0xFF38BDF8);
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Center(
        child: Icon(iconData, color: color, size: size * 0.52),
      ),
    );
  }

  Widget _buildCompactEmptyState({
    required String title,
    required VoidCallback onReset,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.filter_alt_off_rounded, size: 36, color: AppColors.textMuted.withValues(alpha: 0.5)),
            const SizedBox(height: 10),
            Text(
              title,
              style: TextStyle(color: AppColors.textPrimary, fontSize: 14, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: onReset,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
              ),
              child: const Text("Show All"),
            ),
          ],
        ),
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

    return RefreshIndicator(
      onRefresh: () => prov.refresh(),
      color: AppColors.primaryLight,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
        // Action banner: Add custom repo
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppColors.primary.withValues(alpha: 0.15),
                const Color(0xFF6366F1).withValues(alpha: 0.15),
              ],
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.public_rounded, color: AppColors.primaryLight, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Public Git Repositories",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      "Add community repositories from GitHub.",
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                onPressed: () => _showAddRepositoryDialog(context),
                icon: const Icon(Icons.add, size: 14),
                label: const Text("Add"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),
        Text(
          "Configured Repositories (${urls.length})",
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 12.5,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),

        ...urls.map((url) {
          final isOfficial = url == PluginService.officialRepoUrl;
          final repoModel = repos.firstWhere(
            (r) => r.repositoryUrl == url,
            orElse: () => PluginRepositoryModel(
              repositoryName: isOfficial ? "CNEVOZ Official Plugins" : "Custom Git Repo",
              repositoryUrl: url,
            ),
          );

          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.cardBgColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isOfficial
                    ? AppColors.primary.withValues(alpha: 0.3)
                    : AppColors.glassBorder.withValues(alpha: 0.6),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isOfficial ? Icons.verified_rounded : Icons.folder_shared_outlined,
                  color: isOfficial ? AppColors.primaryLight : AppColors.textMuted,
                  size: 20,
                ),
                const SizedBox(width: 10),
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
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (isOfficial) ...[
                            const SizedBox(width: 5),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                "OFFICIAL",
                                style: TextStyle(
                                  color: AppColors.primaryLight,
                                  fontSize: 8,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        url,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: AppColors.textMuted, fontSize: 10.5),
                      ),
                    ],
                  ),
                ),
                if (!isOfficial)
                  if (prov.isRepoRemoving(url))
                    const SizedBox(
                      width: 32,
                      height: 32,
                      child: Center(
                        child: SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFFEF4444),
                          ),
                        ),
                      ),
                    )
                  else
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444), size: 18),
                      onPressed: () => prov.removeRepository(url),
                    ),
              ],
            ),
          );
        }),
      ],
      ),
    );
  }
}

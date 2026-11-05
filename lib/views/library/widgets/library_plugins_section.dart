import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/plugin_model.dart';
import '../../../providers/plugin_provider.dart';
import '../../../utils/constants.dart';
import '../../plugins/plugins_screen.dart';

/// Systematic, compact installed plugins overview card for Library Screen
class LibraryPluginsSection extends StatelessWidget {
  final PluginProvider pluginProv;
  final List<PluginModel> plugins;
  final bool showViewAll;
  final void Function(PluginModel) onLaunchPlugin;

  const LibraryPluginsSection({
    super.key,
    required this.pluginProv,
    required this.plugins,
    required this.showViewAll,
    required this.onLaunchPlugin,
  });

  Widget _buildPluginAvatar(PluginModel plugin) {
    IconData icon = Icons.extension_rounded;

    if (plugin.isHotPic) {
      icon = Icons.local_fire_department_rounded;
    } else if (plugin.isVegaMovies) {
      icon = Icons.movie_filter_rounded;
    } else if (plugin.isGaiaFlix) {
      icon = Icons.live_tv_rounded;
    } else if (plugin.isFrameXTV) {
      icon = Icons.movie_filter_rounded;
    } else if (plugin.isPWStudy) {
      icon = Icons.school_rounded;
    } else if (plugin.isIptv) {
      icon = Icons.tv_rounded;
    }

    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.20)),
      ),
      child: Center(child: Icon(icon, color: AppColors.primary, size: 16)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.glassBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Section Title Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Center(
                      child: Icon(
                        Icons.extension_rounded,
                        color: AppColors.primary,
                        size: 15,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Installed Plugins",
                        style: GoogleFonts.outfit(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        "${pluginProv.activeCount} of ${pluginProv.installedPlugins.length} Enabled",
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (showViewAll)
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const PluginsScreen(),
                        ),
                      );
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.25),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.storefront_rounded,
                            size: 12,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            "Store",
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),

          if (plugins.isEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              alignment: Alignment.center,
              child: Text(
                "No plugins found.",
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
            ),
          ] else ...[
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: plugins.length,
              separatorBuilder: (_, _) =>
                  Divider(height: 12, color: AppColors.glassBorder),
              itemBuilder: (ctx, idx) {
                final plugin = plugins[idx];
                final isEnabled = plugin.isEnabled;

                return Row(
                  children: [
                    // Plugin Icon Container
                    _buildPluginAvatar(plugin),
                    const SizedBox(width: 10),

                    // Plugin Name & Type
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  plugin.cleanDisplayName.isNotEmpty
                                      ? plugin.cleanDisplayName
                                      : plugin.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: isEnabled
                                        ? AppColors.textPrimary
                                        : AppColors.textMuted,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 5),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4.5,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: isEnabled
                                      ? AppColors.onlineGreen.withValues(
                                          alpha: 0.12,
                                        )
                                      : AppColors.textMuted.withValues(
                                          alpha: 0.12,
                                        ),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  isEnabled ? "ON" : "OFF",
                                  style: TextStyle(
                                    color: isEnabled
                                        ? AppColors.onlineGreen
                                        : AppColors.textMuted,
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 1),
                          Text(
                            "${plugin.type.displayName} • v${plugin.version}",
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Launch Button if active
                    if (isEnabled) ...[
                      IconButton(
                        tooltip: "Launch Plugin",
                        icon: const Icon(Icons.arrow_outward_rounded, size: 16),
                        color: AppColors.primary,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 30,
                          minHeight: 30,
                        ),
                        onPressed: () => onLaunchPlugin(plugin),
                      ),
                    ],

                    // Direct Toggle Switch (scaled compact)
                    Transform.scale(
                      scale: 0.75,
                      child: Switch(
                        value: isEnabled,
                        activeThumbColor: AppColors.primary,
                        activeTrackColor: AppColors.primary.withValues(
                          alpha: 0.35,
                        ),
                        inactiveThumbColor: Colors.grey.shade400,
                        inactiveTrackColor: Colors.grey.shade300,
                        onChanged: (val) {
                          HapticFeedback.mediumImpact();
                          pluginProv.togglePlugin(plugin.id, val);
                          ScaffoldMessenger.of(context).hideCurrentSnackBar();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                val
                                    ? "⚡ '${plugin.name}' turned ON!"
                                    : "🔌 '${plugin.name}' turned OFF.",
                              ),
                              duration: const Duration(seconds: 2),
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: val
                                  ? AppColors.success
                                  : Colors.grey.shade900,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

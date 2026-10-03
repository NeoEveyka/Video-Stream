import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../utils/constants.dart';
import '../../chat/widgets/chat_theme_picker_sheet.dart';

class AppearanceSettingsScreen extends StatelessWidget {
  const AppearanceSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final themeMode = themeProvider.themeMode;
    final selectedThemeIndex = themeProvider.selectedThemeIndex;
    final selectedColorIndex = themeProvider.selectedColorIndex;
    final enableAnimations = themeProvider.enableAnimations;
    final cornerRadius = themeProvider.cornerRadius;
    final primaryColor = themeProvider.primaryColor;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          "Appearance & Themes",
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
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
                // ⚙️ Section 0: Theme Mode (System / Light / Dark)
                Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 8),
                  child: Text(
                    "Theme Mode",
                    style: TextStyle(
                      color: primaryColor,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                _TgCard(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Expanded(
                            child: _buildModeOption(
                              context: context,
                              title: "System",
                              subtitle: "Auto match device",
                              icon: Icons.brightness_auto_rounded,
                              isSelected: themeMode == ThemeMode.system,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                context.read<ThemeProvider>().setThemeMode(ThemeMode.system);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildModeOption(
                              context: context,
                              title: "Light",
                              subtitle: "Clean & bright",
                              icon: Icons.light_mode_rounded,
                              isSelected: themeMode == ThemeMode.light,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                context.read<ThemeProvider>().setThemeMode(ThemeMode.light);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildModeOption(
                              context: context,
                              title: "Dark",
                              subtitle: "Easy on eyes",
                              icon: Icons.dark_mode_rounded,
                              isSelected: themeMode == ThemeMode.dark,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                context.read<ThemeProvider>().setThemeMode(ThemeMode.dark);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // 💬 Section 1: Chat Wallpaper & Custom Theme Sheet Trigger
                Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 6),
                  child: Text(
                    "Chat Background & Wallpaper",
                    style: TextStyle(
                      color: primaryColor,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                _TgCard(
                  children: [
                    _TgTile(
                      icon: Icons.wallpaper_rounded,
                      iconColor: primaryColor,
                      title: "Chat Wallpaper & Brightness",
                      subtitle: "Change chat background, dimming & doodle patterns",
                      trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textMuted, size: 20),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        ChatThemePickerSheet.show(context);
                      },
                      isLast: true,
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // 🎨 Section 2: App Color Scheme & Presets
                Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 6),
                  child: Text(
                    "App Theme Presets",
                    style: TextStyle(
                      color: primaryColor,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                _TgCard(
                  children: List.generate(ThemeProvider.themes.length, (index) {
                    final theme = ThemeProvider.themes[index];
                    final isSelected = selectedThemeIndex == index;
                    final isLast = index == ThemeProvider.themes.length - 1;

                    return Column(
                      children: [
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                          leading: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: theme.background,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isSelected ? primaryColor : AppColors.glassBorder,
                                width: isSelected ? 2 : 1,
                              ),
                            ),
                            child: isSelected
                                ? Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: theme.name.contains("Light") ? Colors.black : Colors.white,
                                  )
                                : null,
                          ),
                          title: Text(
                            theme.name,
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 14,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                          subtitle: Text(
                            theme.desc,
                            style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                          ),
                          trailing: isSelected
                              ? Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: primaryColor.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: primaryColor.withValues(alpha: 0.5)),
                                  ),
                                  child: Text(
                                    "ACTIVE",
                                    style: TextStyle(color: primaryColor, fontSize: 10, fontWeight: FontWeight.bold),
                                  ),
                                )
                              : null,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            context.read<ThemeProvider>().setThemeIndex(index);
                          },
                        ),
                        if (!isLast)
                          Divider(
                            color: AppColors.glassBorder,
                            height: 1,
                            indent: 60,
                            endIndent: 0,
                          ),
                      ],
                    );
                  }),
                ),

                const SizedBox(height: 20),

                // 🌈 Section 3: Accent Highlight Color
                Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 6),
                  child: Text(
                    "Accent Highlight Color",
                    style: TextStyle(
                      color: primaryColor,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                _TgCard(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        alignment: WrapAlignment.center,
                        children: List.generate(ThemeProvider.colorPresets.length, (index) {
                          final item = ThemeProvider.colorPresets[index];
                          final color = item.primaryLight;
                          final isSelected = selectedColorIndex == index;

                          return GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              context.read<ThemeProvider>().setColorIndex(index);
                            },
                            child: Column(
                              children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: color,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: isSelected ? Colors.white : Colors.transparent,
                                      width: 2.5,
                                    ),
                                    boxShadow: isSelected
                                        ? [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 8, spreadRadius: 1)]
                                        : null,
                                  ),
                                  child: isSelected ? const Icon(Icons.check_rounded, color: Colors.white, size: 20) : null,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  item.name,
                                  style: TextStyle(
                                    color: isSelected ? AppColors.textPrimary : AppColors.textMuted,
                                    fontSize: 10.5,
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // 🎚️ Section 4: Card Corner Radius
                Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 6),
                  child: Text(
                    "Card Corner Radius (${cornerRadius.toInt()}px)",
                    style: TextStyle(
                      color: primaryColor,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                _TgCard(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Column(
                        children: [
                          SliderTheme(
                            data: SliderThemeData(
                              activeTrackColor: primaryColor,
                              thumbColor: primaryColor,
                              inactiveTrackColor: AppColors.glassBorder,
                            ),
                            child: Slider(
                              value: cornerRadius,
                              min: 4,
                              max: 24,
                              divisions: 10,
                              label: "${cornerRadius.toInt()}px",
                              onChanged: (val) => context.read<ThemeProvider>().setCornerRadius(val),
                            ),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text("Sharp (4px)", style: TextStyle(color: AppColors.textMuted, fontSize: 10.5)),
                              Text("Standard (14px)", style: TextStyle(color: AppColors.textMuted, fontSize: 10.5)),
                              Text("Ultra Rounded (24px)", style: TextStyle(color: AppColors.textMuted, fontSize: 10.5)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // ✨ Section 5: UI Animations
                Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 6),
                  child: Text(
                    "Animations & Effects",
                    style: TextStyle(
                      color: primaryColor,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                _TgCard(
                  children: [
                    SwitchListTile(
                      activeTrackColor: primaryColor,
                      value: enableAnimations,
                      onChanged: (val) => context.read<ThemeProvider>().setEnableAnimations(val),
                      title: Text(
                        "UI Micro-Animations",
                        style: TextStyle(color: AppColors.textPrimary, fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        "Smooth card entrance & button responsive transitions",
                        style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                      ),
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

  Widget _buildModeOption({
    required BuildContext context,
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final theme = context.watch<ThemeProvider>();
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected ? theme.primaryColor.withValues(alpha: 0.15) : AppColors.background.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? theme.primaryColor : AppColors.glassBorder,
            width: isSelected ? 1.8 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 24,
              color: isSelected ? theme.primaryColor : AppColors.textMuted,
            ),
            const SizedBox(height: 6),
            Text(
              title,
              style: TextStyle(
                color: isSelected ? AppColors.textPrimary : AppColors.textMuted,
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 9.5,
              ),
            ),
          ],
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
        border: Border.all(color: AppColors.glassBorder, width: 0.8),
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
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool isLast;

  const _TgTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        splashColor: AppColors.primary.withValues(alpha: 0.12),
        highlightColor: AppColors.primary.withValues(alpha: 0.06),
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
                      color: iconColor.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Icon(icon, color: iconColor, size: 17),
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
                            color: AppColors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
            if (!isLast)
              Divider(
                color: AppColors.glassBorder,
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

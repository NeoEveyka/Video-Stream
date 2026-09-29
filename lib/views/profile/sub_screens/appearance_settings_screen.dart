import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../providers/theme_provider.dart';
import '../../chat/widgets/chat_theme_picker_sheet.dart';

class AppearanceSettingsScreen extends StatelessWidget {
  const AppearanceSettingsScreen({super.key});

  static const cardBg = Color(0xFF17212B);
  static const cardBorder = Color(0xFF232E3C);
  static const tgCyan = Color(0xFF2AABEE);

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final selectedThemeIndex = themeProvider.selectedThemeIndex;
    final selectedColorIndex = themeProvider.selectedColorIndex;
    final enableAnimations = themeProvider.enableAnimations;
    final cornerRadius = themeProvider.cornerRadius;

    return Scaffold(
      backgroundColor: const Color(0xFF0E1621),
      appBar: AppBar(
        title: const Text(
          "Appearance & Themes",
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
                // 💬 Section 1: Chat Wallpaper & Custom Theme Sheet Trigger
                const Padding(
                  padding: EdgeInsets.only(left: 8, bottom: 6),
                  child: Text(
                    "Chat Background & Wallpaper",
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
                      icon: Icons.wallpaper_rounded,
                      iconColor: const Color(0xFF2AABEE),
                      title: "Chat Wallpaper & Brightness",
                      subtitle: "Change chat background, dimming & doodle patterns",
                      trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF5E6B78), size: 20),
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
                const Padding(
                  padding: EdgeInsets.only(left: 8, bottom: 6),
                  child: Text(
                    "App Theme Presets",
                    style: TextStyle(
                      color: tgCyan,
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
                          leading: CircleAvatar(
                            backgroundColor: theme.background,
                            radius: 13,
                            child: isSelected
                                ? Icon(Icons.check_rounded, size: 14, color: theme.name.contains("Light") ? Colors.black : Colors.white)
                                : null,
                          ),
                          title: Text(
                            theme.name,
                            style: TextStyle(
                              color: isSelected ? Colors.white : const Color(0xFFE2E8F0),
                              fontSize: 14,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                          subtitle: Text(
                            theme.desc,
                            style: const TextStyle(color: Color(0xFF8E9AA8), fontSize: 11.5),
                          ),
                          trailing: isSelected
                              ? Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: tgCyan.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: tgCyan.withValues(alpha: 0.5)),
                                  ),
                                  child: const Text(
                                    "ACTIVE",
                                    style: TextStyle(color: tgCyan, fontSize: 10, fontWeight: FontWeight.bold),
                                  ),
                                )
                              : null,
                          onTap: () {
                            context.read<ThemeProvider>().setThemeIndex(index);
                          },
                        ),
                        if (!isLast)
                          const Divider(
                            color: Color(0xFF232E3C),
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
                const Padding(
                  padding: EdgeInsets.only(left: 8, bottom: 6),
                  child: Text(
                    "Accent Highlight Color",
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
                                    color: isSelected ? Colors.white : const Color(0xFF8E9AA8),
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
                    style: const TextStyle(
                      color: tgCyan,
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
                              activeTrackColor: tgCyan,
                              thumbColor: tgCyan,
                              inactiveTrackColor: Colors.white12,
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
                          const Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text("Sharp (4px)", style: TextStyle(color: Color(0xFF8E9AA8), fontSize: 10.5)),
                              Text("Standard (14px)", style: TextStyle(color: Color(0xFF8E9AA8), fontSize: 10.5)),
                              Text("Ultra Rounded (24px)", style: TextStyle(color: Color(0xFF8E9AA8), fontSize: 10.5)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // ✨ Section 5: UI Animations
                const Padding(
                  padding: EdgeInsets.only(left: 8, bottom: 6),
                  child: Text(
                    "Animations & Effects",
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
                    SwitchListTile(
                      activeTrackColor: tgCyan,
                      value: enableAnimations,
                      onChanged: (val) => context.read<ThemeProvider>().setEnableAnimations(val),
                      title: const Text("UI Micro-Animations", style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
                      subtitle: const Text(
                        "Smooth card entrance & button responsive transitions",
                        style: TextStyle(color: Color(0xFF8E9AA8), fontSize: 11.5),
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
                  if (trailing != null) trailing!,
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

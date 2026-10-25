import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../../providers/theme_provider.dart';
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
    final isLight = themeProvider.isLightTheme;

    return Scaffold(
      backgroundColor: themeProvider.backgroundColor,
      appBar: AppBar(
        title: Text(
          "Appearance & Themes",
          style: GoogleFonts.outfit(
            color: themeProvider.textPrimaryColor,
            fontSize: 18,
            fontWeight: FontWeight.bold,
            letterSpacing: -0.2,
          ),
        ),
        backgroundColor: themeProvider.surfaceColor,
        elevation: 0,
        centerTitle: false,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: themeProvider.textPrimaryColor),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── 1. THEME MODE (System / Light / Dark) ──────────────────
                _buildSectionHeader("THEME MODE", primaryColor),
                _AppearanceCard(
                  theme: themeProvider,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: _buildModeOption(
                            theme: themeProvider,
                            title: "System",
                            subtitle: "Match device",
                            icon: Icons.brightness_auto_rounded,
                            isSelected: themeMode == ThemeMode.system,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              themeProvider.setThemeMode(ThemeMode.system);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildModeOption(
                            theme: themeProvider,
                            title: "Light",
                            subtitle: "Clean & bright",
                            icon: Icons.light_mode_rounded,
                            isSelected: themeMode == ThemeMode.light,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              themeProvider.setThemeMode(ThemeMode.light);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildModeOption(
                            theme: themeProvider,
                            title: "Dark",
                            subtitle: "Easy on eyes",
                            icon: Icons.dark_mode_rounded,
                            isSelected: themeMode == ThemeMode.dark,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              themeProvider.setThemeMode(ThemeMode.dark);
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // ── 2. CHAT WALLPAPER & CUSTOMIZATION ─────────────────────
                _buildSectionHeader("CHAT WALLPAPER & BACKGROUND", primaryColor),
                _AppearanceCard(
                  theme: themeProvider,
                  child: _AppearanceActionTile(
                    theme: themeProvider,
                    icon: Icons.wallpaper_rounded,
                    iconColor: primaryColor,
                    title: "Chat Wallpaper & Brightness",
                    subtitle: "Customize chat background, dimming & doodle patterns",
                    trailing: Icon(
                      Icons.arrow_forward_ios_rounded,
                      color: themeProvider.textMutedColor.withValues(alpha: 0.6),
                      size: 14,
                    ),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ChatThemePickerSheet.show(context);
                    },
                  ),
                ),

                const SizedBox(height: 20),

                // ── 3. APP THEME PRESETS ───────────────────────────────────
                _buildSectionHeader("APP THEME PRESETS", primaryColor),
                _AppearanceCard(
                  theme: themeProvider,
                  child: Column(
                    children: List.generate(ThemeProvider.themes.length, (index) {
                      final theme = ThemeProvider.themes[index];
                      final isSelected = selectedThemeIndex == index;
                      final isLast = index == ThemeProvider.themes.length - 1;

                      return Column(
                        children: [
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                themeProvider.setThemeIndex(index);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                child: Row(
                                  children: [
                                    // Visual Color Palette Disc
                                    Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(
                                        color: theme.background,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: isSelected ? primaryColor : (isLight ? const Color(0xFFCBD5E1) : const Color(0xFF475569)),
                                          width: isSelected ? 2.2 : 1.2,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: isLight ? 0.08 : 0.25),
                                            blurRadius: 4,
                                            offset: const Offset(0, 1),
                                          ),
                                        ],
                                      ),
                                      child: isSelected
                                          ? Icon(
                                              Icons.check_rounded,
                                              size: 17,
                                              color: theme.name.contains("Light") ? const Color(0xFF0F172A) : Colors.white,
                                            )
                                          : null,
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            theme.name,
                                            style: TextStyle(
                                              color: isSelected ? primaryColor : themeProvider.textPrimaryColor,
                                              fontSize: 14,
                                              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            theme.desc,
                                            style: TextStyle(
                                              color: themeProvider.textMutedColor,
                                              fontSize: 11.5,
                                              height: 1.2,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    if (isSelected)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: primaryColor.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(
                                            color: primaryColor.withValues(alpha: 0.35),
                                            width: 1,
                                          ),
                                        ),
                                        child: Text(
                                          "ACTIVE",
                                          style: TextStyle(
                                            color: primaryColor,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.5,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (!isLast)
                            Divider(
                              color: themeProvider.glassBorderColor.withValues(alpha: 0.4),
                              height: 1,
                              indent: 60,
                              endIndent: 14,
                            ),
                        ],
                      );
                    }),
                  ),
                ),

                const SizedBox(height: 20),

                // ── 4. ACCENT HIGHLIGHT COLOR (Structured 3x2 Grid) ─────────
                _buildSectionHeader("ACCENT HIGHLIGHT COLOR", primaryColor),
                _AppearanceCard(
                  theme: themeProvider,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                    child: GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: ThemeProvider.colorPresets.length,
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 2.1,
                      ),
                      itemBuilder: (context, index) {
                        final item = ThemeProvider.colorPresets[index];
                        final isSelected = selectedColorIndex == index;
                        final color = isLight ? item.primary : item.primaryLight;

                        return Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              themeProvider.setColorIndex(index);
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? color.withValues(alpha: isLight ? 0.14 : 0.20)
                                    : (isLight ? const Color(0xFFF8FAFC) : const Color(0xFF1E293B).withValues(alpha: 0.5)),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isSelected
                                      ? color
                                      : (isLight ? const Color(0xFFE2E8F0) : const Color(0xFF334155)),
                                  width: isSelected ? 1.6 : 0.8,
                                ),
                              ),
                              child: Row(
                                children: [
                                  // Color Dot
                                  Container(
                                    width: 20,
                                    height: 20,
                                    decoration: BoxDecoration(
                                      color: color,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: color.withValues(alpha: 0.35),
                                          blurRadius: 4,
                                          offset: const Offset(0, 1),
                                        ),
                                      ],
                                    ),
                                    child: isSelected
                                        ? const Center(
                                            child: Icon(
                                              Icons.check_rounded,
                                              size: 13,
                                              color: Colors.white,
                                            ),
                                          )
                                        : null,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      item.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: isSelected ? color : themeProvider.textPrimaryColor,
                                        fontSize: 11,
                                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                        height: 1.15,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // ── 5. CARD CORNER RADIUS ──────────────────────────────────
                _buildSectionHeader("CARD CORNER RADIUS (${cornerRadius.toInt()}px)", primaryColor),
                _AppearanceCard(
                  theme: themeProvider,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SliderTheme(
                          data: SliderThemeData(
                            activeTrackColor: primaryColor,
                            thumbColor: primaryColor,
                            inactiveTrackColor: themeProvider.glassBorderColor.withValues(alpha: 0.4),
                            overlayColor: primaryColor.withValues(alpha: 0.16),
                            trackHeight: 4,
                            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
                          ),
                          child: Slider(
                            value: cornerRadius,
                            min: 4,
                            max: 24,
                            divisions: 10,
                            label: "${cornerRadius.toInt()}px",
                            onChanged: (val) => themeProvider.setCornerRadius(val),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                "Sharp (4px)",
                                style: TextStyle(color: themeProvider.textMutedColor, fontSize: 10.5, fontWeight: FontWeight.w500),
                              ),
                              Text(
                                "Standard (14px)",
                                style: TextStyle(color: themeProvider.textMutedColor, fontSize: 10.5, fontWeight: FontWeight.w500),
                              ),
                              Text(
                                "Ultra Rounded (24px)",
                                style: TextStyle(color: themeProvider.textMutedColor, fontSize: 10.5, fontWeight: FontWeight.w500),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // ── 6. UI ANIMATIONS ───────────────────────────────────────
                _buildSectionHeader("ANIMATIONS & EFFECTS", primaryColor),
                _AppearanceCard(
                  theme: themeProvider,
                  child: SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    activeThumbColor: primaryColor,
                    activeTrackColor: primaryColor.withValues(alpha: 0.35),
                    inactiveThumbColor: Colors.grey.shade400,
                    inactiveTrackColor: Colors.grey.shade300,
                    value: enableAnimations,
                    onChanged: (val) => themeProvider.setEnableAnimations(val),
                    title: Text(
                      "UI Micro-Animations",
                      style: TextStyle(
                        color: themeProvider.textPrimaryColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      "Smooth card entrance & button responsive transitions",
                      style: TextStyle(
                        color: themeProvider.textMutedColor,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, Color primaryColor) {
    return Padding(
      padding: const EdgeInsets.only(left: 6, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          color: primaryColor,
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildModeOption({
    required ThemeProvider theme,
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final activeBg = theme.isLightTheme
        ? theme.primaryColor.withValues(alpha: 0.12)
        : theme.primaryColor.withValues(alpha: 0.20);
    final inactiveBg = theme.isLightTheme
        ? const Color(0xFFF8FAFC)
        : const Color(0xFF1E293B).withValues(alpha: 0.4);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: BoxDecoration(
            color: isSelected ? activeBg : inactiveBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? theme.primaryColor : (theme.isLightTheme ? const Color(0xFFE2E8F0) : const Color(0xFF334155)),
              width: isSelected ? 1.6 : 0.8,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 24,
                color: isSelected ? theme.primaryColor : theme.textMutedColor,
              ),
              const SizedBox(height: 8),
              Text(
                title,
                style: TextStyle(
                  color: isSelected ? theme.primaryColor : theme.textPrimaryColor,
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: theme.textMutedColor,
                  fontSize: 10,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppearanceCard extends StatelessWidget {
  final ThemeProvider theme;
  final Widget child;

  const _AppearanceCard({
    required this.theme,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = theme.isLightTheme;
    return Container(
      decoration: BoxDecoration(
        color: theme.cardBgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.glassBorderColor.withValues(alpha: isLight ? 0.9 : 0.6),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isLight ? 0.04 : 0.25),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: child,
      ),
    );
  }
}

class _AppearanceActionTile extends StatelessWidget {
  final ThemeProvider theme;
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _AppearanceActionTile({
    required this.theme,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        splashColor: theme.primaryColor.withValues(alpha: 0.12),
        highlightColor: theme.primaryColor.withValues(alpha: 0.06),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: iconColor.withValues(alpha: 0.28),
                    width: 1,
                  ),
                ),
                child: Center(
                  child: Icon(icon, color: iconColor, size: 19),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: theme.textPrimaryColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: theme.textMutedColor,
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
      ),
    );
  }
}

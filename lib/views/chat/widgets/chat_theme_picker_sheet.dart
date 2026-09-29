import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../services/chat_theme_service.dart';

class ChatThemePickerSheet extends StatelessWidget {
  const ChatThemePickerSheet({super.key});

  static void show(BuildContext context) {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const ChatThemePickerSheet(),
    );
  }

  Future<void> _pickCustomImage(BuildContext context) async {
    try {
      final picker = ImagePicker();
      final XFile? file = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 92,
      );

      if (file != null) {
        HapticFeedback.heavyImpact();
        await ChatThemeService.instance.setCustomImage(file.path);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("✨ Custom wallpaper applied successfully!"),
              backgroundColor: Color(0xFF10B981),
              duration: Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Failed to pick image: $e"),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeService = ChatThemeService.instance;

    return AnimatedBuilder(
      animation: themeService,
      builder: (context, _) {
        final currentThemeId = themeService.currentThemeId;
        final hasCustomImage = themeService.customImagePath != null &&
            File(themeService.customImagePath!).existsSync();

        return SafeArea(
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Handle Bar
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Title
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF6366F1), Color(0xFFA855F7)],
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.palette_rounded,
                          color: Colors.white, size: 18),
                    ),
                    const SizedBox(width: 10),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Chat Themes & Wallpaper",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          "Personalize your conversation background",
                          style: TextStyle(color: Colors.white54, fontSize: 11),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // 🖼️ 1. Single-Line Custom Photo Wallpaper Island
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: hasCustomImage
                          ? const Color(0xFF6366F1)
                          : Colors.white.withValues(alpha: 0.08),
                      width: hasCustomImage ? 1.5 : 1.0,
                    ),
                  ),
                  child: Row(
                    children: [
                      // Compact 36x36 Thumbnail preview or placeholder
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: Colors.black38,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: hasCustomImage
                              ? Image.file(
                                  File(themeService.customImagePath!),
                                  fit: BoxFit.cover,
                                )
                              : const Center(
                                  child: Icon(Icons.add_photo_alternate_rounded,
                                      color: Color(0xFF818CF8), size: 20),
                                ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      // Single Line Title & Status
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                hasCustomImage
                                    ? "Custom Wallpaper"
                                    : "Custom Photo",
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (hasCustomImage)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981).withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: const Color(0xFF10B981).withValues(alpha: 0.6),
                                    width: 0.8,
                                  ),
                                ),
                                child: const Text(
                                  "ACTIVE",
                                  style: TextStyle(
                                    color: Color(0xFF10B981),
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      // Single Line Action Buttons
                      if (hasCustomImage) ...[
                        IconButton(
                          tooltip: "Remove photo",
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                          icon: const Icon(Icons.delete_outline_rounded,
                              color: Color(0xFFEF4444), size: 20),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            themeService.clearCustomImage();
                          },
                        ),
                        const SizedBox(width: 4),
                      ],
                      ElevatedButton.icon(
                        icon: Icon(
                          hasCustomImage
                              ? Icons.sync_rounded
                              : Icons.image_rounded,
                          size: 14,
                        ),
                        label: Text(hasCustomImage ? "Change" : "Choose"),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF6366F1),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          visualDensity: VisualDensity.compact,
                          textStyle: const TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.bold),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: () => _pickCustomImage(context),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // ☀️ 2. Custom Wallpaper Brightness / Dimming Management Slider
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF59E0B).withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.wb_sunny_rounded,
                                color: Color(0xFFFBBF24), size: 15),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            "Wallpaper Brightness",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            "${((1.0 - themeService.wallpaperDim) * 100).round()}%",
                            style: const TextStyle(
                              color: Color(0xFFFBBF24),
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 3.5,
                          activeTrackColor: const Color(0xFFFBBF24),
                          inactiveTrackColor: Colors.white12,
                          thumbColor: const Color(0xFFFBBF24),
                          overlayColor: const Color(0xFFFBBF24).withValues(alpha: 0.2),
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 6.5,
                          ),
                        ),
                        child: Slider(
                          value: (1.0 - themeService.wallpaperDim).clamp(0.15, 1.0),
                          min: 0.15,
                          max: 1.0,
                          onChanged: (val) {
                            // Convert brightness (0.15 to 1.0) to dim (0.85 to 0.0)
                            final newDim = 1.0 - val;
                            themeService.setWallpaperDim(newDim);
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 🎨 3. Preset Theme Gradient Carousels
                const Text(
                  "Preset Color Themes:",
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),

                SizedBox(
                  height: 130,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: ChatThemeService.themes.length,
                    itemBuilder: (context, index) {
                      final theme = ChatThemeService.themes[index];
                      final isSelected =
                          theme.id == currentThemeId && !hasCustomImage;

                      return GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          if (hasCustomImage) {
                            themeService.clearCustomImage();
                          }
                          themeService.setTheme(theme.id);
                        },
                        child: Container(
                          width: 96,
                          margin: const EdgeInsets.only(right: 10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isSelected
                                  ? theme.accentColor
                                  : Colors.white.withValues(alpha: 0.1),
                              width: isSelected ? 2.0 : 1.0,
                            ),
                            boxShadow: isSelected
                                ? [
                                    BoxShadow(
                                      color: theme.accentColor
                                          .withValues(alpha: 0.35),
                                      blurRadius: 10,
                                      spreadRadius: 1,
                                    ),
                                  ]
                                : null,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Stack(
                              children: [
                                // Theme Background Preview
                                Container(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: theme.gradientColors,
                                    ),
                                  ),
                                ),

                                // Glow Orb
                                Positioned(
                                  top: -10,
                                  right: -10,
                                  child: Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: theme.primaryGlow
                                          .withValues(alpha: 0.4),
                                    ),
                                  ),
                                ),

                                // Sample Bubble
                                Positioned(
                                  top: 16,
                                  left: 8,
                                  right: 16,
                                  child: Container(
                                    height: 12,
                                    decoration: BoxDecoration(
                                      color: theme.bubbleColorOther,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 34,
                                  left: 16,
                                  right: 8,
                                  child: Container(
                                    height: 12,
                                    decoration: BoxDecoration(
                                      color: theme.bubbleColorMe,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                ),

                                // Theme Name & Icon at Bottom
                                Positioned(
                                  bottom: 0,
                                  left: 0,
                                  right: 0,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 4, vertical: 5),
                                    color: Colors.black.withValues(alpha: 0.6),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(theme.icon,
                                            size: 11, color: theme.accentColor),
                                        const SizedBox(width: 3),
                                        Expanded(
                                          child: Text(
                                            theme.name,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: isSelected
                                                  ? Colors.white
                                                  : Colors.white70,
                                              fontSize: 9.5,
                                              fontWeight: isSelected
                                                  ? FontWeight.bold
                                                  : FontWeight.w500,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),

                                // Selected Checkmark Badge
                                if (isSelected)
                                  Positioned(
                                    top: 5,
                                    right: 5,
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: BoxDecoration(
                                        color: theme.accentColor,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.check,
                                          color: Colors.white, size: 9),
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
                const SizedBox(height: 14),

                // 🔮 4. Doodle Pattern Overlay Toggle
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: Colors.white.withValues(alpha: 0.08)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFF6366F1).withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.texture_rounded,
                            color: Color(0xFF818CF8), size: 18),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Geometric Pattern Doodle",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              "Show subtle background doodles",
                              style: TextStyle(
                                  color: Colors.white54, fontSize: 10.5),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: themeService.isDoodleEnabled,
                        activeThumbColor: const Color(0xFF6366F1),
                        activeTrackColor:
                            const Color(0xFF6366F1).withValues(alpha: 0.5),
                        onChanged: (val) {
                          HapticFeedback.selectionClick();
                          themeService.toggleDoodle(val);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Apply / Close Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF6366F1),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text(
                      "Apply Theme",
                      style:
                          TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

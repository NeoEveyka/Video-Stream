import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../services/chat_r2_storage_service.dart';
import '../../../services/chat_theme_service.dart';

class ChatThemePickerSheet extends StatefulWidget {
  final String? chatId;
  final String? chatName;

  const ChatThemePickerSheet({
    super.key,
    this.chatId,
    this.chatName,
  });

  static void show(BuildContext context, {String? chatId, String? chatName}) {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => ChatThemePickerSheet(
        chatId: chatId,
        chatName: chatName,
      ),
    );
  }

  @override
  State<ChatThemePickerSheet> createState() => _ChatThemePickerSheetState();
}

class _ChatThemePickerSheetState extends State<ChatThemePickerSheet> {
  bool get _isPerChat => widget.chatId != null && widget.chatId!.isNotEmpty;

  // Outgoing Bubble Tint Presets
  static const List<Map<String, dynamic>> _bubbleColorOptions = [
    {'name': 'Default', 'color': null},
    {'name': 'Emerald', 'color': Color(0xFF005C4B)},
    {'name': 'Royal Blue', 'color': Color(0xFF2563EB)},
    {'name': 'Violet', 'color': Color(0xFF7C3AED)},
    {'name': 'Rose Pink', 'color': Color(0xFFE11D48)},
    {'name': 'Amber', 'color': Color(0xFFD97706)},
    {'name': 'Ocean Teal', 'color': Color(0xFF0D9488)},
  ];

  Future<void> _pickCustomImage(BuildContext context) async {
    try {
      final picker = ImagePicker();
      final XFile? file = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 92,
        maxWidth: 1920,
        maxHeight: 2560,
      );

      if (file != null) {
        HapticFeedback.heavyImpact();
        final themeService = ChatThemeService.instance;

        if (_isPerChat) {
          await themeService.setChatCustomImage(widget.chatId!, file.path);
        } else {
          await themeService.setGlobalCustomImage(file.path);
        }

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(_isPerChat
                  ? "✨ Custom wallpaper set for ${widget.chatName ?? 'this chat'}!"
                  : "✨ Global chat wallpaper applied!"),
              backgroundColor: const Color(0xFF10B981),
              duration: const Duration(seconds: 2),
            ),
          );
        }

        // Upload in background to Cloudflare R2 storage and update URL
        _uploadImageInBackground(file.path, widget.chatId);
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

  Future<void> _uploadImageInBackground(String filePath, String? chatId) async {
    try {
      final f = File(filePath);
      if (!await f.exists()) return;
      final bytes = await f.readAsBytes();
      final tag = chatId != null ? 'chat_${chatId.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_')}' : 'global';
      final fileName = 'wallpaper_${tag}_${DateTime.now().millisecondsSinceEpoch}.jpg';

      final res = await ChatR2StorageService.uploadChatMedia(
        bytes: bytes,
        fileName: fileName,
        expiryDays: 365,
      );

      if (res.success && res.url != null) {
        final themeService = ChatThemeService.instance;
        if (chatId != null && chatId.isNotEmpty) {
          await themeService.setChatCustomImage(chatId, filePath, remoteUrl: res.url);
        } else {
          await themeService.setGlobalCustomImage(filePath, remoteUrl: res.url);
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final themeService = ChatThemeService.instance;

    return AnimatedBuilder(
      animation: themeService,
      builder: (context, _) {
        final effectiveConfig = themeService.getEffectiveConfig(widget.chatId);
        final isChatCustom = _isPerChat && themeService.isChatCustom(widget.chatId!);
        final currentThemeId = effectiveConfig.themeId;
        final wallpaperType = effectiveConfig.wallpaperType;
        final hasCustomImage = wallpaperType == 'image' &&
            effectiveConfig.wallpaperPath != null &&
            File(effectiveConfig.wallpaperPath!).existsSync();
        final isSolidColor = wallpaperType == 'color' && effectiveConfig.solidColor != null;
        final wallpaperDim = effectiveConfig.wallpaperDim;
        final isDoodleEnabled = effectiveConfig.isDoodleEnabled;
        final bubbleColorMe = effectiveConfig.bubbleColorMe;

        return SafeArea(
          child: Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.88,
            ),
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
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
                  const SizedBox(height: 14),

                  // Header Title & Subtitle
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
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _isPerChat
                                  ? "Theme & Wallpaper: ${widget.chatName ?? 'Chat'}"
                                  : "Global Chat Themes & Wallpaper",
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              _isPerChat
                                  ? (isChatCustom ? "Custom theme active for this chat" : "Using universal global theme")
                                  : "Universal settings applied across all standard chats",
                              style: const TextStyle(color: Colors.white54, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // ── 1. LEVEL SELECTOR: [Use Global Theme] | [Custom for this chat] ──
                  if (_isPerChat) ...[
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                      ),
                      child: Row(
                        children: [
                          // Option 1: Use Global Theme
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(11),
                              onTap: () async {
                                if (isChatCustom) {
                                  HapticFeedback.mediumImpact();
                                  await themeService.resetChatThemeToGlobal(widget.chatId!);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text("✨ Reverted to Global Theme!"),
                                        backgroundColor: Color(0xFF6366F1),
                                        duration: Duration(seconds: 2),
                                      ),
                                    );
                                  }
                                }
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.symmetric(vertical: 9),
                                decoration: BoxDecoration(
                                  color: !isChatCustom
                                      ? const Color(0xFF6366F1)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(11),
                                  boxShadow: !isChatCustom
                                      ? [
                                          BoxShadow(
                                            color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                                            blurRadius: 8,
                                            offset: const Offset(0, 2),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.public_rounded,
                                      size: 15,
                                      color: !isChatCustom ? Colors.white : Colors.white60,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      "Global Theme",
                                      style: TextStyle(
                                        color: !isChatCustom ? Colors.white : Colors.white60,
                                        fontSize: 12.5,
                                        fontWeight: !isChatCustom ? FontWeight.bold : FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          // Option 2: Custom for this chat
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(11),
                              onTap: () async {
                                if (!isChatCustom) {
                                  HapticFeedback.mediumImpact();
                                  // Initialize custom theme from current effective theme
                                  await themeService.setChatTheme(widget.chatId!, currentThemeId);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text("🎨 Custom theme enabled for ${widget.chatName ?? 'this chat'}!"),
                                        backgroundColor: const Color(0xFF10B981),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  }
                                }
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.symmetric(vertical: 9),
                                decoration: BoxDecoration(
                                  color: isChatCustom
                                      ? const Color(0xFF10B981)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(11),
                                  boxShadow: isChatCustom
                                      ? [
                                          BoxShadow(
                                            color: const Color(0xFF10B981).withValues(alpha: 0.35),
                                            blurRadius: 8,
                                            offset: const Offset(0, 2),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.chat_bubble_outline_rounded,
                                      size: 15,
                                      color: isChatCustom ? Colors.white : Colors.white60,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      "Custom Theme",
                                      style: TextStyle(
                                        color: isChatCustom ? Colors.white : Colors.white60,
                                        fontSize: 12.5,
                                        fontWeight: isChatCustom ? FontWeight.bold : FontWeight.w500,
                                      ),
                                    ),
                                    if (isChatCustom) ...[
                                      const SizedBox(width: 4),
                                      Container(
                                        width: 6,
                                        height: 6,
                                        decoration: const BoxDecoration(
                                          color: Colors.white,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ] else ...[
                    // Global Mode Informational Banner
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xFF38BDF8).withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline_rounded,
                              color: Color(0xFF38BDF8), size: 16),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              "This will apply to all chats except chats with custom theme.",
                              style: TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 11.5,
                                height: 1.25,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // ── 2. CUSTOM PHOTO WALLPAPER ISLAND ─────────────────────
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
                        // 36x36 Thumbnail preview or placeholder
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
                                    File(effectiveConfig.wallpaperPath!),
                                    fit: BoxFit.cover,
                                  )
                                : const Center(
                                    child: Icon(Icons.add_photo_alternate_rounded,
                                        color: Color(0xFF818CF8), size: 20),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  hasCustomImage ? "Custom Photo" : "Photo Wallpaper",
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
                              if (_isPerChat) {
                                themeService.clearChatCustomImage(widget.chatId!);
                              } else {
                                themeService.clearGlobalCustomImage();
                              }
                            },
                          ),
                          const SizedBox(width: 4),
                        ],
                        ElevatedButton.icon(
                          icon: Icon(
                            hasCustomImage ? Icons.sync_rounded : Icons.image_rounded,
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
                  const SizedBox(height: 14),

                  // ── 3. PRESET COLOR THEMES CAROUSEL ──────────────────────
                  const Text(
                    "Preset Themes (Gradient & Bubbles):",
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),

                  SizedBox(
                    height: 124,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      itemCount: ChatThemeService.themes.length,
                      itemBuilder: (context, index) {
                        final theme = ChatThemeService.themes[index];
                        final isSelected = theme.id == currentThemeId && !hasCustomImage && !isSolidColor;

                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            if (_isPerChat) {
                              themeService.setChatTheme(widget.chatId!, theme.id);
                            } else {
                              themeService.setGlobalTheme(theme.id);
                            }
                          },
                          child: Container(
                            width: 94,
                            margin: const EdgeInsets.only(right: 10),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(
                                color: isSelected
                                    ? theme.accentColor
                                    : Colors.white.withValues(alpha: 0.1),
                                width: isSelected ? 2.0 : 1.0,
                              ),
                              boxShadow: isSelected
                                  ? [
                                      BoxShadow(
                                        color: theme.accentColor.withValues(alpha: 0.35),
                                        blurRadius: 10,
                                        spreadRadius: 1,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(13),
                              child: Stack(
                                children: [
                                  // Gradient Foundation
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
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: theme.primaryGlow.withValues(alpha: 0.4),
                                      ),
                                    ),
                                  ),

                                  // Mini Preview Bubbles
                                  Positioned(
                                    top: 14,
                                    left: 8,
                                    right: 16,
                                    child: Container(
                                      height: 11,
                                      decoration: BoxDecoration(
                                        color: theme.bubbleColorOther,
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    top: 30,
                                    left: 16,
                                    right: 8,
                                    child: Container(
                                      height: 11,
                                      decoration: BoxDecoration(
                                        color: theme.bubbleColorMe,
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                    ),
                                  ),

                                  // Theme Name & Icon at Bottom
                                  Positioned(
                                    bottom: 0,
                                    left: 0,
                                    right: 0,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                                      color: Colors.black.withValues(alpha: 0.65),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(theme.icon, size: 10.5, color: theme.accentColor),
                                          const SizedBox(width: 3),
                                          Expanded(
                                            child: Text(
                                              theme.name,
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                color: isSelected ? Colors.white : Colors.white70,
                                                fontSize: 9,
                                                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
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
                                        padding: const EdgeInsets.all(2.5),
                                        decoration: BoxDecoration(
                                          color: theme.accentColor,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(Icons.check, color: Colors.white, size: 8.5),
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

                  // ── 4. SOLID COLOR WALLPAPERS ────────────────────────────
                  const Text(
                    "Solid Color Wallpapers:",
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),

                  SizedBox(
                    height: 52,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      itemCount: ChatThemeService.solidColors.length,
                      itemBuilder: (context, index) {
                        final solid = ChatThemeService.solidColors[index];
                        final isSelected = isSolidColor && effectiveConfig.solidColorValue == solid.color.toARGB32();

                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            if (_isPerChat) {
                              themeService.setChatSolidColor(widget.chatId!, solid.color);
                            } else {
                              themeService.setGlobalSolidColor(solid.color);
                            }
                          },
                          child: Container(
                            width: 52,
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              color: solid.color,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isSelected
                                    ? const Color(0xFF6366F1)
                                    : (solid.isDark ? Colors.white24 : Colors.black26),
                                width: isSelected ? 2.5 : 1.2,
                              ),
                              boxShadow: isSelected
                                  ? [
                                      BoxShadow(
                                        color: const Color(0xFF6366F1).withValues(alpha: 0.5),
                                        blurRadius: 8,
                                        spreadRadius: 1,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: isSelected
                                ? Icon(
                                    Icons.check,
                                    size: 16,
                                    color: solid.isDark ? Colors.white : Colors.black87,
                                  )
                                : null,
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),

                  // ── 5. OUTGOING BUBBLE COLOR TINT ────────────────────────
                  const Text(
                    "Outgoing Bubble Color:",
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),

                  SizedBox(
                    height: 38,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      itemCount: _bubbleColorOptions.length,
                      itemBuilder: (context, index) {
                        final item = _bubbleColorOptions[index];
                        final Color? color = item['color'] as Color?;
                        final name = item['name'] as String;
                        final isSelected = (color == null && bubbleColorMe == null) ||
                            (color != null && bubbleColorMe?.toARGB32() == color.toARGB32());

                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            if (_isPerChat) {
                              themeService.setChatBubbleColors(
                                widget.chatId!,
                                bubbleColorMe: color,
                              );
                            } else {
                              themeService.setGlobalBubbleColors(
                                bubbleColorMe: color,
                              );
                            }
                          },
                          child: Container(
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: color ?? const Color(0xFF1E293B),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isSelected
                                    ? Colors.white
                                    : Colors.white.withValues(alpha: 0.15),
                                width: isSelected ? 2.0 : 1.0,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isSelected) ...[
                                  const Icon(Icons.check, size: 12, color: Colors.white),
                                  const SizedBox(width: 4),
                                ],
                                Text(
                                  name,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),

                  // ── 6. WALLPAPER BRIGHTNESS SLIDER ───────────────────────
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
                              "${((1.0 - wallpaperDim) * 100).round()}%",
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
                            value: (1.0 - wallpaperDim).clamp(0.15, 1.0),
                            min: 0.15,
                            max: 1.0,
                            onChanged: (val) {
                              final newDim = 1.0 - val;
                              if (_isPerChat) {
                                themeService.setChatWallpaperDim(widget.chatId!, newDim);
                              } else {
                                themeService.setGlobalWallpaperDim(newDim);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // ── 7. DOODLE PATTERN OVERLAY TOGGLE ─────────────────────
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF6366F1).withValues(alpha: 0.2),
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
                                "Geometric Doodle Pattern",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                "Show subtle background doodle elements",
                                style: TextStyle(color: Colors.white54, fontSize: 10.5),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: isDoodleEnabled,
                          activeThumbColor: const Color(0xFF6366F1),
                          activeTrackColor: const Color(0xFF6366F1).withValues(alpha: 0.5),
                          onChanged: (val) {
                            HapticFeedback.selectionClick();
                            if (_isPerChat) {
                              themeService.toggleChatDoodle(widget.chatId!, val);
                            } else {
                              themeService.toggleGlobalDoodle(val);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // ── 8. RESET TO GLOBAL BUTTON (Only for Per-Chat with Custom active) ──
                  if (_isPerChat && isChatCustom) ...[
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.restore_rounded, size: 16, color: Color(0xFFF43F5E)),
                        label: const Text(
                          "Reset to Global Theme",
                          style: TextStyle(
                            color: Color(0xFFF43F5E),
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFF43F5E), width: 1.2),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () async {
                          HapticFeedback.mediumImpact();
                          await themeService.resetChatThemeToGlobal(widget.chatId!);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text("✨ Reset to Global Theme!"),
                                backgroundColor: Color(0xFF6366F1),
                                duration: Duration(seconds: 2),
                              ),
                            );
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],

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
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/direct_connection_model.dart';
import 'cloudflare_db_service.dart';

class ChatThemeModel {
  final String id;
  final String name;
  final List<Color> gradientColors;
  final Color primaryGlow;
  final Color secondaryGlow;
  final Color accentColor;
  final Color bubbleColorMe;
  final Color bubbleColorOther;
  final Color bubbleTextMe;
  final Color bubbleTextOther;
  final Color textPrimary;
  final Color textSecondary;
  final Color podBackground;
  final Color podBorder;
  final IconData icon;
  final bool isLight;

  const ChatThemeModel({
    required this.id,
    required this.name,
    required this.gradientColors,
    required this.primaryGlow,
    required this.secondaryGlow,
    required this.accentColor,
    required this.bubbleColorMe,
    required this.bubbleColorOther,
    this.bubbleTextMe = Colors.white,
    this.bubbleTextOther = Colors.white,
    this.textPrimary = Colors.white,
    this.textSecondary = const Color(0xFF94A3B8),
    this.podBackground = const Color(0xFF17212B),
    this.podBorder = const Color(0xFF2B374A),
    required this.icon,
    this.isLight = false,
  });

  ChatThemeModel copyWith({
    String? id,
    String? name,
    List<Color>? gradientColors,
    Color? primaryGlow,
    Color? secondaryGlow,
    Color? accentColor,
    Color? bubbleColorMe,
    Color? bubbleColorOther,
    Color? bubbleTextMe,
    Color? bubbleTextOther,
    Color? textPrimary,
    Color? textSecondary,
    Color? podBackground,
    Color? podBorder,
    IconData? icon,
    bool? isLight,
  }) {
    return ChatThemeModel(
      id: id ?? this.id,
      name: name ?? this.name,
      gradientColors: gradientColors ?? this.gradientColors,
      primaryGlow: primaryGlow ?? this.primaryGlow,
      secondaryGlow: secondaryGlow ?? this.secondaryGlow,
      accentColor: accentColor ?? this.accentColor,
      bubbleColorMe: bubbleColorMe ?? this.bubbleColorMe,
      bubbleColorOther: bubbleColorOther ?? this.bubbleColorOther,
      bubbleTextMe: bubbleTextMe ?? this.bubbleTextMe,
      bubbleTextOther: bubbleTextOther ?? this.bubbleTextOther,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      podBackground: podBackground ?? this.podBackground,
      podBorder: podBorder ?? this.podBorder,
      icon: icon ?? this.icon,
      isLight: isLight ?? this.isLight,
    );
  }
}

/// Solid color preset definition for flat wallpapers
class WallpaperSolidColor {
  final String name;
  final Color color;
  final bool isDark;

  const WallpaperSolidColor({
    required this.name,
    required this.color,
    this.isDark = true,
  });
}

/// 2-Level Chat Theme Configuration Model (Global Universal or Per-Chat Custom)
class ChatThemeConfig {
  final String? chatId;
  final bool isCustom;
  final String themeId;
  final String? wallpaperUrl;
  final String? wallpaperPath;
  final String wallpaperType; // 'preset', 'color', 'image'
  final int? solidColorValue;
  final int? bubbleColorMeValue;
  final int? bubbleColorOtherValue;
  final double wallpaperDim;
  final bool isDoodleEnabled;
  final double doodleOpacity;
  final DateTime updatedAt;

  const ChatThemeConfig({
    this.chatId,
    this.isCustom = false,
    this.themeId = 'cnevoz_light',
    this.wallpaperUrl,
    this.wallpaperPath,
    this.wallpaperType = 'preset',
    this.solidColorValue,
    this.bubbleColorMeValue,
    this.bubbleColorOtherValue,
    this.wallpaperDim = 0.18,
    this.isDoodleEnabled = true,
    this.doodleOpacity = 0.08,
    required this.updatedAt,
  });

  Color? get solidColor => solidColorValue != null ? Color(solidColorValue!) : null;
  Color? get bubbleColorMe => bubbleColorMeValue != null ? Color(bubbleColorMeValue!) : null;
  Color? get bubbleColorOther => bubbleColorOtherValue != null ? Color(bubbleColorOtherValue!) : null;

  ChatThemeConfig copyWith({
    String? chatId,
    bool? isCustom,
    String? themeId,
    String? wallpaperUrl,
    String? wallpaperPath,
    String? wallpaperType,
    int? solidColorValue,
    int? bubbleColorMeValue,
    int? bubbleColorOtherValue,
    double? wallpaperDim,
    bool? isDoodleEnabled,
    double? doodleOpacity,
    DateTime? updatedAt,
  }) {
    return ChatThemeConfig(
      chatId: chatId ?? this.chatId,
      isCustom: isCustom ?? this.isCustom,
      themeId: themeId ?? this.themeId,
      wallpaperUrl: wallpaperUrl ?? this.wallpaperUrl,
      wallpaperPath: wallpaperPath ?? this.wallpaperPath,
      wallpaperType: wallpaperType ?? this.wallpaperType,
      solidColorValue: solidColorValue ?? this.solidColorValue,
      bubbleColorMeValue: bubbleColorMeValue ?? this.bubbleColorMeValue,
      bubbleColorOtherValue: bubbleColorOtherValue ?? this.bubbleColorOtherValue,
      wallpaperDim: wallpaperDim ?? this.wallpaperDim,
      isDoodleEnabled: isDoodleEnabled ?? this.isDoodleEnabled,
      doodleOpacity: doodleOpacity ?? this.doodleOpacity,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'chatId': chatId,
    'isCustom': isCustom,
    'themeId': themeId,
    'wallpaperUrl': wallpaperUrl,
    'wallpaperPath': wallpaperPath,
    'wallpaperType': wallpaperType,
    'solidColorValue': solidColorValue,
    'bubbleColorMeValue': bubbleColorMeValue,
    'bubbleColorOtherValue': bubbleColorOtherValue,
    'wallpaperDim': wallpaperDim,
    'isDoodleEnabled': isDoodleEnabled,
    'doodleOpacity': doodleOpacity,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory ChatThemeConfig.fromJson(Map<String, dynamic> json) {
    return ChatThemeConfig(
      chatId: json['chatId'] as String?,
      isCustom: json['isCustom'] as bool? ?? false,
      themeId: json['themeId'] as String? ?? 'cnevoz_light',
      wallpaperUrl: json['wallpaperUrl'] as String?,
      wallpaperPath: json['wallpaperPath'] as String?,
      wallpaperType: json['wallpaperType'] as String? ?? 'preset',
      solidColorValue: json['solidColorValue'] as int?,
      bubbleColorMeValue: json['bubbleColorMeValue'] as int?,
      bubbleColorOtherValue: json['bubbleColorOtherValue'] as int?,
      wallpaperDim: (json['wallpaperDim'] as num?)?.toDouble() ?? 0.18,
      isDoodleEnabled: json['isDoodleEnabled'] as bool? ?? true,
      doodleOpacity: (json['doodleOpacity'] as num?)?.toDouble() ?? 0.08,
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

class ChatThemeService extends ChangeNotifier {
  static final ChatThemeService instance = ChatThemeService._internal();
  ChatThemeService._internal();

  static const String _prefThemeKey = 'chat_theme_selected_id';
  static const String _prefDoodleKey = 'chat_theme_doodle_enabled';
  static const String _prefDoodleOpacityKey = 'chat_theme_doodle_opacity';
  static const String _prefCustomImageKey = 'chat_theme_custom_image_path';
  static const String _prefWallpaperDimKey = 'chat_theme_wallpaper_dim';

  String? _currentUserId;
  bool _hasCustomUserSelection = false;

  final Map<String, bool> _pathExistsCache = {};

  Color? _appAccentColor;
  Color? _appAccentLightColor;

  Color? get appAccentColor => _appAccentColor;
  Color? get appAccentLightColor => _appAccentLightColor;

  // 1. Universal Global Theme Configuration
  ChatThemeConfig _globalConfig = ChatThemeConfig(
    updatedAt: DateTime.now(),
    themeId: 'cnevoz_light',
  );

  // 2. Per-Chat Theme Configurations (Keyed by chatId / canonicalId)
  final Map<String, ChatThemeConfig> _customChatConfigs = {};

  ChatThemeConfig get globalConfig => _globalConfig;

  static const List<WallpaperSolidColor> solidColors = [
    WallpaperSolidColor(name: 'AMOLED Black', color: Color(0xFF000000)),
    WallpaperSolidColor(name: 'Deep Charcoal', color: Color(0xFF18181B)),
    WallpaperSolidColor(name: 'Midnight Navy', color: Color(0xFF0A192F)),
    WallpaperSolidColor(name: 'Slate Blue', color: Color(0xFF1E293B)),
    WallpaperSolidColor(name: 'Emerald Matrix', color: Color(0xFF062C1F)),
    WallpaperSolidColor(name: 'Plum Wine', color: Color(0xFF2D1225)),
    WallpaperSolidColor(name: 'Warm Espresso', color: Color(0xFF1F1610)),
    WallpaperSolidColor(name: 'Royal Cobalt', color: Color(0xFF0F172A)),
    WallpaperSolidColor(name: 'Clean Cloud', color: Color(0xFFF8FAFC), isDark: false),
    WallpaperSolidColor(name: 'Warm Ivory', color: Color(0xFFFAF7F2), isDark: false),
    WallpaperSolidColor(name: 'Soft Lavender', color: Color(0xFFF3E8FF), isDark: false),
    WallpaperSolidColor(name: 'Mint Whisper', color: Color(0xFFECFDF5), isDark: false),
  ];

  static final List<ChatThemeModel> themes = [
    const ChatThemeModel(
      id: 'cnevoz_dark',
      name: 'CNEVOZ Dark (Deep Navy)',
      gradientColors: [
        Color(0xFF0B111A),
        Color(0xFF0E1622),
        Color(0xFF132030),
        Color(0xFF0B111A),
      ],
      primaryGlow: Color(0xFF38BDF8),
      secondaryGlow: Color(0xFF6366F1),
      accentColor: Color(0xFF38BDF8),
      bubbleColorMe: Color(0xFF1D4ED8),
      bubbleColorOther: Color(0xFF162232),
      bubbleTextMe: Color(0xFFF8FAFC),
      bubbleTextOther: Color(0xFFF1F5F9),
      textPrimary: Color(0xFFF8FAFC),
      textSecondary: Color(0xFF94A3B8),
      podBackground: Color(0xFF131E2E),
      podBorder: Color(0xFF243447),
      icon: Icons.dark_mode_rounded,
      isLight: false,
    ),
    const ChatThemeModel(
      id: 'cnevoz_light',
      name: 'CNEVOZ Light (Warm Ivory)',
      gradientColors: [
        Color(0xFFF7F8FC),
        Color(0xFFF5F7FB),
        Color(0xFFEEF2F8),
        Color(0xFFF7F8FC),
      ],
      primaryGlow: Color(0xFF007AFF),
      secondaryGlow: Color(0xFF38BDF8),
      accentColor: Color(0xFF007AFF),
      bubbleColorMe: Color(0xFFDDF0FF),
      bubbleColorOther: Color(0xFFFFFFFF),
      bubbleTextMe: Color(0xFF0F172A),
      bubbleTextOther: Color(0xFF1E293B),
      textPrimary: Color(0xFF0F172A),
      textSecondary: Color(0xFF64748B),
      podBackground: Color(0xFFFFFFFF),
      podBorder: Color(0xFFE2E8F0),
      icon: Icons.light_mode_rounded,
      isLight: true,
    ),
    const ChatThemeModel(
      id: 'obsidian_mauve',
      name: 'Obsidian Mauve (Helios Dark)',
      gradientColors: [
        Color(0xFF0F1014),
        Color(0xFF17181F),
        Color(0xFF1E1524),
        Color(0xFF0F1014),
      ],
      primaryGlow: Color(0xFFC86D9C),
      secondaryGlow: Color(0xFFE49EC6),
      accentColor: Color(0xFFC86D9C),
      bubbleColorMe: Color(0xFFB35787),
      bubbleColorOther: Color(0xFF1F2029),
      bubbleTextMe: Colors.white,
      bubbleTextOther: Color(0xFFF9FAFB),
      textPrimary: Color(0xFFF9FAFB),
      textSecondary: Color(0xFF9CA3AF),
      podBackground: Color(0xFF17181F),
      podBorder: Color(0xFF2B2D38),
      icon: Icons.auto_awesome_rounded,
      isLight: false,
    ),
    const ChatThemeModel(
      id: 'light_cream',
      name: 'Royal Cream & Blue (Light)',
      gradientColors: [
        Color(0xFFFAF3E0),
        Color(0xFFF6F4F0),
        Color(0xFFEDE7DC),
        Color(0xFFF6F4F0),
      ],
      primaryGlow: Color(0xFF0047AB),
      secondaryGlow: Color(0xFF2563EB),
      accentColor: Color(0xFF0047AB),
      bubbleColorMe: Color(0xFF0047AB),
      bubbleColorOther: Color(0xFFFFFFFF),
      bubbleTextMe: Colors.white,
      bubbleTextOther: Color(0xFF0A1128),
      textPrimary: Color(0xFF0A1128),
      textSecondary: Color(0xFF64748B),
      podBackground: Color(0xFFFFFFFF),
      podBorder: Color(0xFFE5DFD3),
      icon: Icons.light_mode_rounded,
      isLight: true,
    ),
    const ChatThemeModel(
      id: 'midnight',
      name: 'Telegram Classic',
      gradientColors: [
        Color(0xFF0E1621),
        Color(0xFF101924),
        Color(0xFF131D28),
        Color(0xFF0B121B),
      ],
      primaryGlow: Color(0xFF2B87D1),
      secondaryGlow: Color(0xFF5288C1),
      accentColor: Color(0xFF2AABEE),
      bubbleColorMe: Color(0xFF2AABEE),
      bubbleColorOther: Color(0xFF232E3C),
      bubbleTextMe: Colors.white,
      bubbleTextOther: Colors.white,
      textPrimary: Colors.white,
      textSecondary: Color(0xFF7E90A2),
      podBackground: Color(0xFF17212B),
      podBorder: Color(0xFF2B374A),
      icon: Icons.nightlight_round,
      isLight: false,
    ),
    const ChatThemeModel(
      id: 'emerald',
      name: 'Emerald Matrix',
      gradientColors: [
        Color(0xFF041811),
        Color(0xFF062C1F),
        Color(0xFF083325),
        Color(0xFF02120D),
      ],
      primaryGlow: Color(0xFF10B981),
      secondaryGlow: Color(0xFF14B8A6),
      accentColor: Color(0xFF10B981),
      bubbleColorMe: Color(0xFF059669),
      bubbleColorOther: Color(0xFF163E32),
      bubbleTextMe: Colors.white,
      bubbleTextOther: Colors.white,
      textPrimary: Colors.white,
      textSecondary: Color(0xFF6EE7B7),
      podBackground: Color(0xFF0B231A),
      podBorder: Color(0xFF1B4D3B),
      icon: Icons.eco_rounded,
      isLight: false,
    ),
    const ChatThemeModel(
      id: 'cyberpunk',
      name: 'Cyberpunk Neon',
      gradientColors: [
        Color(0xFF110726),
        Color(0xFF1F0C42),
        Color(0xFF2A0845),
        Color(0xFF0D031D),
      ],
      primaryGlow: Color(0xFFA855F7),
      secondaryGlow: Color(0xFFEC4899),
      accentColor: Color(0xFFA855F7),
      bubbleColorMe: Color(0xFF9333EA),
      bubbleColorOther: Color(0xFF381F59),
      bubbleTextMe: Colors.white,
      bubbleTextOther: Colors.white,
      textPrimary: Colors.white,
      textSecondary: Color(0xFFC084FC),
      podBackground: Color(0xFF200F3A),
      podBorder: Color(0xFF4C1D95),
      icon: Icons.bolt_rounded,
      isLight: false,
    ),
    const ChatThemeModel(
      id: 'sunset',
      name: 'Crimson Sunset',
      gradientColors: [
        Color(0xFF1C0913),
        Color(0xFF2E0E1F),
        Color(0xFF381024),
        Color(0xFF14050D),
      ],
      primaryGlow: Color(0xFFF43F5E),
      secondaryGlow: Color(0xFFFB923C),
      accentColor: Color(0xFFF43F5E),
      bubbleColorMe: Color(0xFFE11D48),
      bubbleColorOther: Color(0xFF4A1C34),
      bubbleTextMe: Colors.white,
      bubbleTextOther: Colors.white,
      textPrimary: Colors.white,
      textSecondary: Color(0xFFFDA4AF),
      podBackground: Color(0xFF2A0E1C),
      podBorder: Color(0xFF5A1E3C),
      icon: Icons.wb_sunny_rounded,
      isLight: false,
    ),
    const ChatThemeModel(
      id: 'amoled',
      name: 'Obsidian AMOLED',
      gradientColors: [
        Color(0xFF000000),
        Color(0xFF050505),
        Color(0xFF080808),
        Color(0xFF000000),
      ],
      primaryGlow: Color(0xFF6366F1),
      secondaryGlow: Color(0xFF3B82F6),
      accentColor: Color(0xFF818CF8),
      bubbleColorMe: Color(0xFF4338CA),
      bubbleColorOther: Color(0xFF27272A),
      bubbleTextMe: Colors.white,
      bubbleTextOther: Colors.white,
      textPrimary: Colors.white,
      textSecondary: Color(0xFFA1A1AA),
      podBackground: Color(0xFF121214),
      podBorder: Color(0xFF27272A),
      icon: Icons.dark_mode_rounded,
      isLight: false,
    ),
    const ChatThemeModel(
      id: 'royal',
      name: 'Royal Navy',
      gradientColors: [
        Color(0xFF050E24),
        Color(0xFF0A1B44),
        Color(0xFF0E2254),
        Color(0xFF030817),
      ],
      primaryGlow: Color(0xFF38BDF8),
      secondaryGlow: Color(0xFF60A5FA),
      accentColor: Color(0xFF38BDF8),
      bubbleColorMe: Color(0xFF0284C7),
      bubbleColorOther: Color(0xFF1E3A6B),
      bubbleTextMe: Colors.white,
      bubbleTextOther: Colors.white,
      textPrimary: Colors.white,
      textSecondary: Color(0xFF93C5FD),
      podBackground: Color(0xFF0D224E),
      podBorder: Color(0xFF1D4ED8),
      icon: Icons.water_drop_rounded,
      isLight: false,
    ),
    const ChatThemeModel(
      id: 'coffee',
      name: 'Warm Espresso',
      gradientColors: [
        Color(0xFF170F0B),
        Color(0xFF271A13),
        Color(0xFF332219),
        Color(0xFF100906),
      ],
      primaryGlow: Color(0xFFF59E0B),
      secondaryGlow: Color(0xFFD97706),
      accentColor: Color(0xFFF59E0B),
      bubbleColorMe: Color(0xFFB45309),
      bubbleColorOther: Color(0xFF4A3428),
      bubbleTextMe: Colors.white,
      bubbleTextOther: Colors.white,
      textPrimary: Colors.white,
      textSecondary: Color(0xFFFDE68A),
      podBackground: Color(0xFF251811),
      podBorder: Color(0xFF573B2B),
      icon: Icons.coffee_rounded,
      isLight: false,
    ),
  ];

  // ── Backward-Compatibility Accessors ──────────────────────────────────────
  ChatThemeModel get currentTheme => resolveTheme(_globalConfig);
  String get currentThemeId => _globalConfig.themeId;
  bool get isDoodleEnabled => _globalConfig.isDoodleEnabled;
  double get doodleOpacity => _globalConfig.doodleOpacity;
  String? get customImagePath => getEffectiveWallpaperPath(null);
  double get wallpaperDim => _globalConfig.wallpaperDim;

  void setCurrentUserId(String? uid) {
    if (uid != null && uid.isNotEmpty && uid != _currentUserId) {
      _currentUserId = uid;
      unawaited(_syncFromCloud(uid));
    }
  }

  // ── Resolution Logic: Per-Chat Custom (1st) -> Global Universal (2nd) ──────
  ChatThemeConfig getEffectiveConfig(String? chatId) {
    if (chatId != null && chatId.isNotEmpty) {
      final custom = _customChatConfigs[chatId];
      if (custom != null && custom.isCustom) {
        return custom;
      }
      final canonical = DirectConnectionModel.canonicalize(chatId);
      final customCanon = _customChatConfigs[canonical];
      if (customCanon != null && customCanon.isCustom) {
        return customCanon;
      }
    }
    return _globalConfig;
  }

  ChatThemeModel getEffectiveTheme(String? chatId) {
    return resolveTheme(getEffectiveConfig(chatId));
  }

  bool isChatCustom(String chatId) {
    if (_customChatConfigs[chatId]?.isCustom == true) return true;
    final canonical = DirectConnectionModel.canonicalize(chatId);
    return _customChatConfigs[canonical]?.isCustom == true;
  }

  String? getEffectiveWallpaperPath(String? chatId) {
    final config = getEffectiveConfig(chatId);
    if (config.wallpaperType == 'image') {
      final p = config.wallpaperPath;
      if (p != null && p.isNotEmpty) {
        if (_pathExistsCache[p] ?? (_pathExistsCache[p] = File(p).existsSync())) {
          return p;
        }
      }
    }
    return null;
  }

  /// High-performance memory-cached image provider with display-bounded decoding.
  /// Prevents decoding massive 12MP/48MP camera images at full size which causes 1s UI stall.
  ImageProvider? getOptimizedImageProvider(String? path, {int targetWidth = 1080}) {
    if (path == null || path.isEmpty) return null;
    final exists = _pathExistsCache[path] ?? (_pathExistsCache[path] = File(path).existsSync());
    if (!exists) return null;
    return ResizeImage(
      FileImage(File(path)),
      width: targetWidth,
      policy: ResizeImagePolicy.fit,
    );
  }

  /// Pre-warms wallpaper images into Flutter's in-memory decoded image cache.
  /// When a user opens any chat, the wallpaper is already in RAM and paints instantly (0ms).
  Future<void> prewarmWallpapers({BuildContext? context, int targetWidth = 1080}) async {
    try {
      final pathsToPrewarm = <String>{};
      final globalPath = getEffectiveWallpaperPath(null);
      if (globalPath != null) pathsToPrewarm.add(globalPath);

      for (final config in _customChatConfigs.values) {
        if (config.isCustom && config.wallpaperType == 'image' && config.wallpaperPath != null) {
          final p = config.wallpaperPath!;
          if (_pathExistsCache[p] ?? (_pathExistsCache[p] = File(p).existsSync())) {
            pathsToPrewarm.add(p);
          }
        }
      }

      for (final p in pathsToPrewarm) {
        final provider = getOptimizedImageProvider(p, targetWidth: targetWidth);
        if (provider != null) {
          if (context != null && context.mounted) {
            unawaited(precacheImage(provider, context));
          } else {
            final configuration = ImageConfiguration.empty;
            final stream = provider.resolve(configuration);
            stream.addListener(ImageStreamListener((image, syncCall) {}, onError: (error, stack) {}));
          }
        }
      }
    } catch (e) {
      debugPrint("Wallpaper prewarm note: $e");
    }
  }

  String? getEffectiveWallpaperUrl(String? chatId) {
    final config = getEffectiveConfig(chatId);
    if (config.wallpaperType == 'image') {
      return config.wallpaperUrl;
    }
    return null;
  }

  double getEffectiveWallpaperDim(String? chatId) {
    return getEffectiveConfig(chatId).wallpaperDim;
  }

  bool getEffectiveDoodleEnabled(String? chatId) {
    return getEffectiveConfig(chatId).isDoodleEnabled;
  }

  double getEffectiveDoodleOpacity(String? chatId) {
    return getEffectiveConfig(chatId).doodleOpacity;
  }

  ChatThemeModel resolveTheme(ChatThemeConfig config) {
    final base = themes.firstWhere(
      (t) => t.id == config.themeId,
      orElse: () => themes.first,
    );

    List<Color> gradientColors = base.gradientColors;
    if (config.wallpaperType == 'color' && config.solidColor != null) {
      gradientColors = [
        config.solidColor!,
        config.solidColor!,
        config.solidColor!,
        config.solidColor!,
      ];
    }

    Color bubbleMe = config.bubbleColorMe ?? base.bubbleColorMe;
    Color bubbleOther = config.bubbleColorOther ?? base.bubbleColorOther;

    if (_appAccentColor != null) {
      if (!_hasCustomUserSelection &&
          !config.isCustom &&
          (config.themeId == 'cnevoz_dark' || config.themeId == 'cnevoz_light')) {
        final accent = _appAccentColor!;
        final accentLight = _appAccentLightColor ?? accent;
        if (config.bubbleColorMeValue == null) {
          bubbleMe = base.isLight
              ? Color.lerp(accent, Colors.white, 0.78) ?? base.bubbleColorMe
              : Color.lerp(accent, base.podBackground, 0.55) ?? base.bubbleColorMe;
        }

        return base.copyWith(
          gradientColors: gradientColors,
          accentColor: base.isLight ? accent : accentLight,
          primaryGlow: accentLight,
          secondaryGlow: accent,
          bubbleColorMe: bubbleMe,
          bubbleColorOther: bubbleOther,
          bubbleTextMe: base.isLight ? const Color(0xFF0F172A) : Colors.white,
        );
      }
    }

    return base.copyWith(
      gradientColors: gradientColors,
      bubbleColorMe: bubbleMe,
      bubbleColorOther: bubbleOther,
    );
  }

  void syncWithAppTheme(bool isDarkMode, {Color? accentColor, Color? accentLightColor}) {
    bool hasChanged = false;

    if (_appAccentColor != accentColor || _appAccentLightColor != accentLightColor) {
      _appAccentColor = accentColor;
      _appAccentLightColor = accentLightColor;
      hasChanged = true;
    }

    if (!_hasCustomUserSelection) {
      final targetThemeId = isDarkMode ? 'cnevoz_dark' : 'cnevoz_light';
      if (_globalConfig.themeId != targetThemeId) {
        _globalConfig = _globalConfig.copyWith(
          themeId: targetThemeId,
          updatedAt: DateTime.now(),
        );
        hasChanged = true;
      }
    }

    if (hasChanged) {
      notifyListeners();
    }
  }

  // ── Initialization & Persistence ──────────────────────────────────────────
  Future<void> init({bool? isDarkMode, String? myUid}) async {
    if (myUid != null && myUid.isNotEmpty) {
      _currentUserId = myUid;
    }

    try {
      final sp = await SharedPreferences.getInstance();

      // 1. Load Universal Global Config
      final savedGlobalStr = sp.getString('global_chat_theme_config');
      if (savedGlobalStr != null && savedGlobalStr.isNotEmpty) {
        try {
          _globalConfig = ChatThemeConfig.fromJson(jsonDecode(savedGlobalStr));
          _hasCustomUserSelection = true;
        } catch (_) {}
      } else {
        // Migration from legacy single-theme prefs
        final legacyTheme = sp.getString(_prefThemeKey);
        final legacyCustomPath = sp.getString(_prefCustomImageKey);
        final legacyDim = sp.getDouble(_prefWallpaperDimKey) ?? 0.18;
        final legacyDoodle = sp.getBool(_prefDoodleKey) ?? true;
        final legacyDoodleOp = sp.getDouble(_prefDoodleOpacityKey) ?? 0.08;

        final themeId = legacyTheme ?? (isDarkMode == true ? 'cnevoz_dark' : 'cnevoz_light');
        final isImg = legacyCustomPath != null &&
            legacyCustomPath.isNotEmpty &&
            File(legacyCustomPath).existsSync();

        _globalConfig = ChatThemeConfig(
          themeId: themeId,
          wallpaperType: isImg ? 'image' : 'preset',
          wallpaperPath: isImg ? legacyCustomPath : null,
          wallpaperDim: legacyDim,
          isDoodleEnabled: legacyDoodle,
          doodleOpacity: legacyDoodleOp,
          updatedAt: DateTime.now(),
        );
        if (legacyTheme != null) _hasCustomUserSelection = true;
      }

      // 2. Load Per-Chat Configurations
      final customChatIds = sp.getStringList('custom_chat_theme_ids') ?? [];
      for (final cid in customChatIds) {
        final raw = sp.getString('chat_theme_config_$cid');
        if (raw != null && raw.isNotEmpty) {
          try {
            final conf = ChatThemeConfig.fromJson(jsonDecode(raw));
            if (conf.isCustom) {
              _customChatConfigs[cid] = conf;
              _customChatConfigs[DirectConnectionModel.canonicalize(cid)] = conf;
            }
          } catch (_) {}
        }
      }

      notifyListeners();
      unawaited(prewarmWallpapers());

      // 3. Background Cloud Sync
      if (_currentUserId != null && _currentUserId!.isNotEmpty) {
        unawaited(_syncFromCloud(_currentUserId!));
      }
    } catch (e) {
      debugPrint("ChatThemeService init note: $e");
    }
  }

  Future<void> _syncFromCloud(String uid) async {
    try {
      final settings = await CloudflareDbService.instance.getAppSettings();
      final globalRemote = settings['user_${uid}_global_chat_theme'];
      bool changed = false;
      if (globalRemote != null && globalRemote.isNotEmpty) {
        try {
          final conf = ChatThemeConfig.fromJson(jsonDecode(globalRemote));
          if (conf.updatedAt.isAfter(_globalConfig.updatedAt)) {
            _globalConfig = conf;
            changed = true;
            final sp = await SharedPreferences.getInstance();
            await sp.setString('global_chat_theme_config', jsonEncode(conf.toJson()));
          }
        } catch (_) {}
      }

      for (final entry in settings.entries) {
        if (entry.key.startsWith('user_${uid}_chat_theme_')) {
          final cid = entry.key.substring('user_${uid}_chat_theme_'.length);
          if (cid.isEmpty) continue;
          if (entry.value.isEmpty || entry.value == 'null') {
            if (_customChatConfigs.containsKey(cid)) {
              _customChatConfigs.remove(cid);
              changed = true;
            }
          } else {
            try {
              final conf = ChatThemeConfig.fromJson(jsonDecode(entry.value));
              if (conf.isCustom) {
                final current = _customChatConfigs[cid];
                if (current == null || conf.updatedAt.isAfter(current.updatedAt)) {
                  _customChatConfigs[cid] = conf;
                  _customChatConfigs[DirectConnectionModel.canonicalize(cid)] = conf;
                  changed = true;
                  final sp = await SharedPreferences.getInstance();
                  await sp.setString('chat_theme_config_$cid', jsonEncode(conf.toJson()));
                  final list = sp.getStringList('custom_chat_theme_ids') ?? [];
                  if (!list.contains(cid)) {
                    list.add(cid);
                    await sp.setStringList('custom_chat_theme_ids', list);
                  }
                }
              }
            } catch (_) {}
          }
        }
      }
      if (changed) {
        notifyListeners();
        unawaited(prewarmWallpapers());
      }
    } catch (_) {}
  }

  // ── Global Setting Modifiers ──────────────────────────────────────────────
  Future<void> setGlobalTheme(String themeId) async {
    _globalConfig = _globalConfig.copyWith(
      themeId: themeId,
      wallpaperType: 'preset',
      wallpaperPath: null,
      wallpaperUrl: null,
      solidColorValue: null,
      updatedAt: DateTime.now(),
    );
    _hasCustomUserSelection = true;
    notifyListeners();
    await _saveGlobalConfig();
  }

  Future<void> setGlobalCustomImage(String localPath, {String? remoteUrl}) async {
    final permanentPath = await _copyToPermanentWallpaperDir(localPath, 'global_wallpaper');
    _pathExistsCache[permanentPath] = true;
    _globalConfig = _globalConfig.copyWith(
      wallpaperType: 'image',
      wallpaperPath: permanentPath,
      wallpaperUrl: remoteUrl,
      updatedAt: DateTime.now(),
    );
    notifyListeners();
    await _saveGlobalConfig();
    unawaited(prewarmWallpapers());
  }

  Future<void> clearGlobalCustomImage() async {
    _globalConfig = _globalConfig.copyWith(
      wallpaperType: 'preset',
      wallpaperPath: null,
      wallpaperUrl: null,
      updatedAt: DateTime.now(),
    );
    notifyListeners();
    await _saveGlobalConfig();
  }

  Future<void> setGlobalSolidColor(Color color) async {
    _globalConfig = _globalConfig.copyWith(
      wallpaperType: 'color',
      solidColorValue: color.toARGB32(),
      wallpaperPath: null,
      wallpaperUrl: null,
      updatedAt: DateTime.now(),
    );
    notifyListeners();
    await _saveGlobalConfig();
  }

  Future<void> setGlobalWallpaperDim(double dim) async {
    _globalConfig = _globalConfig.copyWith(
      wallpaperDim: dim.clamp(0.0, 0.85),
      updatedAt: DateTime.now(),
    );
    notifyListeners();
    await _saveGlobalConfig();
  }

  Future<void> toggleGlobalDoodle(bool enabled) async {
    _globalConfig = _globalConfig.copyWith(
      isDoodleEnabled: enabled,
      updatedAt: DateTime.now(),
    );
    notifyListeners();
    await _saveGlobalConfig();
  }

  Future<void> setGlobalDoodleOpacity(double opacity) async {
    _globalConfig = _globalConfig.copyWith(
      doodleOpacity: opacity,
      updatedAt: DateTime.now(),
    );
    notifyListeners();
    await _saveGlobalConfig();
  }

  Future<void> setGlobalBubbleColors({Color? bubbleColorMe, Color? bubbleColorOther}) async {
    _globalConfig = _globalConfig.copyWith(
      bubbleColorMeValue: bubbleColorMe?.toARGB32(),
      bubbleColorOtherValue: bubbleColorOther?.toARGB32(),
      updatedAt: DateTime.now(),
    );
    notifyListeners();
    await _saveGlobalConfig();
  }

  // ── Per-Chat Setting Modifiers ────────────────────────────────────────────
  Future<void> setChatTheme(String chatId, String themeId) async {
    final current = getEffectiveConfig(chatId);
    final updated = current.copyWith(
      chatId: chatId,
      isCustom: true,
      themeId: themeId,
      wallpaperType: 'preset',
      wallpaperPath: null,
      wallpaperUrl: null,
      solidColorValue: null,
      updatedAt: DateTime.now(),
    );
    _applyChatConfig(chatId, updated);
    await _saveChatConfig(chatId, updated);
  }

  Future<void> setChatCustomImage(String chatId, String localPath, {String? remoteUrl}) async {
    final cleanId = chatId.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_');
    final permanentPath = await _copyToPermanentWallpaperDir(localPath, 'chat_${cleanId}_wallpaper');
    _pathExistsCache[permanentPath] = true;
    final current = getEffectiveConfig(chatId);
    final updated = current.copyWith(
      chatId: chatId,
      isCustom: true,
      wallpaperType: 'image',
      wallpaperPath: permanentPath,
      wallpaperUrl: remoteUrl,
      updatedAt: DateTime.now(),
    );
    _applyChatConfig(chatId, updated);
    await _saveChatConfig(chatId, updated);
    unawaited(prewarmWallpapers());
  }

  Future<void> clearChatCustomImage(String chatId) async {
    final current = getEffectiveConfig(chatId);
    final updated = current.copyWith(
      chatId: chatId,
      isCustom: true,
      wallpaperType: 'preset',
      wallpaperPath: null,
      wallpaperUrl: null,
      updatedAt: DateTime.now(),
    );
    _applyChatConfig(chatId, updated);
    await _saveChatConfig(chatId, updated);
  }

  Future<void> setChatSolidColor(String chatId, Color color) async {
    final current = getEffectiveConfig(chatId);
    final updated = current.copyWith(
      chatId: chatId,
      isCustom: true,
      wallpaperType: 'color',
      solidColorValue: color.toARGB32(),
      wallpaperPath: null,
      wallpaperUrl: null,
      updatedAt: DateTime.now(),
    );
    _applyChatConfig(chatId, updated);
    await _saveChatConfig(chatId, updated);
  }

  Future<void> setChatWallpaperDim(String chatId, double dim) async {
    final current = getEffectiveConfig(chatId);
    final updated = current.copyWith(
      chatId: chatId,
      isCustom: true,
      wallpaperDim: dim.clamp(0.0, 0.85),
      updatedAt: DateTime.now(),
    );
    _applyChatConfig(chatId, updated);
    await _saveChatConfig(chatId, updated);
  }

  Future<void> toggleChatDoodle(String chatId, bool enabled) async {
    final current = getEffectiveConfig(chatId);
    final updated = current.copyWith(
      chatId: chatId,
      isCustom: true,
      isDoodleEnabled: enabled,
      updatedAt: DateTime.now(),
    );
    _applyChatConfig(chatId, updated);
    await _saveChatConfig(chatId, updated);
  }

  Future<void> setChatBubbleColors(String chatId, {Color? bubbleColorMe, Color? bubbleColorOther}) async {
    final current = getEffectiveConfig(chatId);
    final updated = current.copyWith(
      chatId: chatId,
      isCustom: true,
      bubbleColorMeValue: bubbleColorMe?.toARGB32(),
      bubbleColorOtherValue: bubbleColorOther?.toARGB32(),
      updatedAt: DateTime.now(),
    );
    _applyChatConfig(chatId, updated);
    await _saveChatConfig(chatId, updated);
  }

  void _applyChatConfig(String chatId, ChatThemeConfig config) {
    final canonical = DirectConnectionModel.canonicalize(chatId);
    _customChatConfigs[chatId] = config;
    _customChatConfigs[canonical] = config;
    notifyListeners();
  }

  Future<void> resetChatThemeToGlobal(String chatId) async {
    final canonical = DirectConnectionModel.canonicalize(chatId);
    _customChatConfigs.remove(chatId);
    _customChatConfigs.remove(canonical);
    notifyListeners();
    await _deleteChatConfig(chatId);
    if (canonical != chatId) {
      await _deleteChatConfig(canonical);
    }
  }

  Future<void> deleteChatTheme(String chatId) async {
    await resetChatThemeToGlobal(chatId);
  }

  // ── Backward-Compatibility Method Wrappers ────────────────────────────────
  Future<void> setTheme(String themeId) => setGlobalTheme(themeId);
  Future<void> setCustomImage(String imagePath) => setGlobalCustomImage(imagePath);
  Future<void> clearCustomImage() => clearGlobalCustomImage();
  Future<void> setWallpaperDim(double dim) => setGlobalWallpaperDim(dim);
  Future<void> toggleDoodle(bool enabled) => toggleGlobalDoodle(enabled);
  Future<void> setDoodleOpacity(double opacity) => setGlobalDoodleOpacity(opacity);

  // ── Persistence Helpers ───────────────────────────────────────────────────
  Future<String> _copyToPermanentWallpaperDir(String sourcePath, String baseFileName) async {
    try {
      final sourceFile = File(sourcePath);
      if (await sourceFile.exists()) {
        final appDocDir = await getApplicationDocumentsDirectory();
        final wallpaperDir = Directory(p.join(appDocDir.path, 'LinkStream_Wallpapers'));
        if (!wallpaperDir.existsSync()) {
          wallpaperDir.createSync(recursive: true);
        }
        final ext = p.extension(sourcePath).isNotEmpty ? p.extension(sourcePath) : '.jpg';
        final permanentFile = File(p.join(wallpaperDir.path, '$baseFileName$ext'));
        await sourceFile.copy(permanentFile.path);
        return permanentFile.path;
      }
    } catch (e) {
      debugPrint("Wallpaper copy note: $e");
    }
    return sourcePath;
  }

  Future<void> _saveGlobalConfig() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString('global_chat_theme_config', jsonEncode(_globalConfig.toJson()));
      await sp.setString(_prefThemeKey, _globalConfig.themeId);
      await sp.setBool(_prefDoodleKey, _globalConfig.isDoodleEnabled);
      await sp.setDouble(_prefDoodleOpacityKey, _globalConfig.doodleOpacity);
      await sp.setDouble(_prefWallpaperDimKey, _globalConfig.wallpaperDim);
      if (_globalConfig.wallpaperPath != null) {
        await sp.setString(_prefCustomImageKey, _globalConfig.wallpaperPath!);
      } else {
        await sp.remove(_prefCustomImageKey);
      }
      if (_currentUserId != null && _currentUserId!.isNotEmpty) {
        unawaited(CloudflareDbService.instance.saveAppSetting(
          'user_${_currentUserId}_global_chat_theme',
          jsonEncode(_globalConfig.toJson()),
        ));
      }
    } catch (_) {}
  }

  Future<void> _saveChatConfig(String chatId, ChatThemeConfig config) async {
    try {
      final sp = await SharedPreferences.getInstance();
      final canonical = DirectConnectionModel.canonicalize(chatId);
      final jsonStr = jsonEncode(config.toJson());
      await sp.setString('chat_theme_config_$chatId', jsonStr);
      if (canonical != chatId) {
        await sp.setString('chat_theme_config_$canonical', jsonStr);
      }
      final list = sp.getStringList('custom_chat_theme_ids') ?? [];
      bool modified = false;
      if (!list.contains(chatId)) {
        list.add(chatId);
        modified = true;
      }
      if (canonical != chatId && !list.contains(canonical)) {
        list.add(canonical);
        modified = true;
      }
      if (modified) {
        await sp.setStringList('custom_chat_theme_ids', list);
      }
      if (_currentUserId != null && _currentUserId!.isNotEmpty) {
        unawaited(CloudflareDbService.instance.saveAppSetting(
          'user_${_currentUserId}_chat_theme_$chatId',
          jsonStr,
        ));
      }
    } catch (_) {}
  }

  Future<void> _deleteChatConfig(String chatId) async {
    try {
      final sp = await SharedPreferences.getInstance();
      final canonical = DirectConnectionModel.canonicalize(chatId);
      await sp.remove('chat_theme_config_$chatId');
      if (canonical != chatId) {
        await sp.remove('chat_theme_config_$canonical');
      }
      final list = sp.getStringList('custom_chat_theme_ids') ?? [];
      list.remove(chatId);
      list.remove(canonical);
      await sp.setStringList('custom_chat_theme_ids', list);

      if (_currentUserId != null && _currentUserId!.isNotEmpty) {
        unawaited(CloudflareDbService.instance.saveAppSetting(
          'user_${_currentUserId}_chat_theme_$chatId',
          '',
        ));
      }
    } catch (_) {}
  }
}

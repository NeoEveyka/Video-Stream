import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

class ChatThemeService extends ChangeNotifier {
  static final ChatThemeService instance = ChatThemeService._internal();
  ChatThemeService._internal();

  static const String _prefThemeKey = 'chat_theme_selected_id';
  static const String _prefDoodleKey = 'chat_theme_doodle_enabled';
  static const String _prefDoodleOpacityKey = 'chat_theme_doodle_opacity';
  static const String _prefCustomImageKey = 'chat_theme_custom_image_path';
  static const String _prefWallpaperDimKey = 'chat_theme_wallpaper_dim';

  String _currentThemeId = 'cnevoz_light';
  bool _hasCustomUserSelection = false;
  bool _isDoodleEnabled = true;
  double _doodleOpacity = 0.08;
  String? _customImagePath;
  double _wallpaperDim = 0.18; // Default 18% dimming for crisp, visible details

  String get currentThemeId => _currentThemeId;
  bool get isDoodleEnabled => _isDoodleEnabled;
  double get doodleOpacity => _doodleOpacity;
  String? get customImagePath => _customImagePath;
  double get wallpaperDim => _wallpaperDim;

  static final List<ChatThemeModel> themes = [
    const ChatThemeModel(
      id: 'cnevoz_dark',
      name: 'CNEVOZ Dark (Deep Navy)',
      gradientColors: [
        Color(0xFF101820),
        Color(0xFF101820),
        Color(0xFF182632),
        Color(0xFF101820),
      ],
      primaryGlow: Color(0xFF93D5FF),
      secondaryGlow: Color(0xFF3A8EDB),
      accentColor: Color(0xFF93D5FF),
      bubbleColorMe: Color(0xFF253746),
      bubbleColorOther: Color(0xFF182632),
      bubbleTextMe: Color(0xFFF5F7FA),
      bubbleTextOther: Color(0xFFF5F7FA),
      textPrimary: Color(0xFFF5F7FA),
      textSecondary: Color(0xFFA3AFBC),
      podBackground: Color(0xFF182632),
      podBorder: Color(0xFF34414D),
      icon: Icons.dark_mode_rounded,
      isLight: false,
    ),
    const ChatThemeModel(
      id: 'cnevoz_light',
      name: 'CNEVOZ Light (Warm Ivory)',
      gradientColors: [
        Color(0xFFFAF7F2),
        Color(0xFFFAF7F2),
        Color(0xFFFAF7F2),
        Color(0xFFFAF7F2),
      ],
      primaryGlow: Color(0xFF0084FF),
      secondaryGlow: Color(0xFF38BDF8),
      accentColor: Color(0xFF0084FF),
      bubbleColorMe: Color(0xFFD4E9FD),
      bubbleColorOther: Color(0xFFFFFFFF),
      bubbleTextMe: Color(0xFF0F172A),
      bubbleTextOther: Color(0xFF1F2937),
      textPrimary: Color(0xFF111827),
      textSecondary: Color(0xFF9CA3AF),
      podBackground: Color(0xFFFFFFFF),
      podBorder: Color(0xFFEDE8DE),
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

  Color? _appAccentColor;
  Color? _appAccentLightColor;

  Color? get appAccentColor => _appAccentColor;
  Color? get appAccentLightColor => _appAccentLightColor;

  ChatThemeModel get currentTheme {
    final base = themes.firstWhere(
      (t) => t.id == _currentThemeId,
      orElse: () => themes.first,
    );

    // If an app-wide accent color is active and we are in default CNEVOZ themes (or haven't forced a static preset),
    // inject the chosen accent highlight color into bubbles, ticks, glows & highlights!
    if (_appAccentColor != null) {
      if (!_hasCustomUserSelection || _currentThemeId == 'cnevoz_dark' || _currentThemeId == 'cnevoz_light') {
        final accent = _appAccentColor!;
        final accentLight = _appAccentLightColor ?? accent;
        
        final dynamicBubbleMe = base.isLight
            ? Color.lerp(accent, Colors.white, 0.78) ?? base.bubbleColorMe
            : Color.lerp(accent, base.podBackground, 0.55) ?? base.bubbleColorMe;

        return base.copyWith(
          accentColor: base.isLight ? accent : accentLight,
          primaryGlow: accentLight,
          secondaryGlow: accent,
          bubbleColorMe: dynamicBubbleMe,
          bubbleTextMe: base.isLight ? const Color(0xFF0F172A) : Colors.white,
        );
      }
    }

    return base;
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
      if (_currentThemeId != targetThemeId) {
        _currentThemeId = targetThemeId;
        hasChanged = true;
      }
    }

    if (hasChanged) {
      notifyListeners();
    }
  }

  Future<void> init({bool? isDarkMode}) async {
    try {
      final sp = await SharedPreferences.getInstance();
      final savedTheme = sp.getString(_prefThemeKey);
      if (savedTheme != null && savedTheme.isNotEmpty) {
        _currentThemeId = savedTheme;
        _hasCustomUserSelection = true;
      } else if (isDarkMode != null) {
        _currentThemeId = isDarkMode ? 'cnevoz_dark' : 'cnevoz_light';
      }
      _isDoodleEnabled = sp.getBool(_prefDoodleKey) ?? true;
      final savedDoodleOp = sp.getDouble(_prefDoodleOpacityKey);
      _doodleOpacity = (savedDoodleOp == null || savedDoodleOp < 0.04) ? 0.08 : savedDoodleOp;
      final savedDim = sp.getDouble(_prefWallpaperDimKey);
      _wallpaperDim = (savedDim == null || savedDim == 0.35) ? 0.18 : savedDim;
      final savedPath = sp.getString(_prefCustomImageKey);
      if (savedPath != null && savedPath.isNotEmpty && File(savedPath).existsSync()) {
        _customImagePath = savedPath;
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setTheme(String themeId) async {
    _currentThemeId = themeId;
    _hasCustomUserSelection = true;
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_prefThemeKey, themeId);
    } catch (_) {}
  }

  Future<void> setCustomImage(String imagePath) async {
    String finalPath = imagePath;
    try {
      final sourceFile = File(imagePath);
      if (await sourceFile.exists()) {
        final appDocDir = await getApplicationDocumentsDirectory();
        final wallpaperDir = Directory(p.join(appDocDir.path, 'LinkStream_Wallpapers'));
        if (!wallpaperDir.existsSync()) {
          wallpaperDir.createSync(recursive: true);
        }
        final ext = p.extension(imagePath).isNotEmpty ? p.extension(imagePath) : '.jpg';
        final permanentFile = File(p.join(wallpaperDir.path, 'chat_wallpaper_permanent$ext'));
        await sourceFile.copy(permanentFile.path);
        finalPath = permanentFile.path;
      }
    } catch (e) {
      debugPrint("Wallpaper permanent copy note: $e");
    }

    _customImagePath = finalPath;
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_prefCustomImageKey, finalPath);
    } catch (_) {}
  }

  Future<void> clearCustomImage() async {
    final oldPath = _customImagePath;
    _customImagePath = null;
    notifyListeners();
    try {
      if (oldPath != null) {
        final f = File(oldPath);
        if (await f.exists()) {
          await f.delete();
        }
      }
      final sp = await SharedPreferences.getInstance();
      await sp.remove(_prefCustomImageKey);
    } catch (_) {}
  }

  Future<void> setWallpaperDim(double dim) async {
    _wallpaperDim = dim.clamp(0.0, 0.85);
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setDouble(_prefWallpaperDimKey, _wallpaperDim);
    } catch (_) {}
  }

  Future<void> toggleDoodle(bool enabled) async {
    _isDoodleEnabled = enabled;
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool(_prefDoodleKey, enabled);
    } catch (_) {}
  }

  Future<void> setDoodleOpacity(double opacity) async {
    _doodleOpacity = opacity;
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setDouble(_prefDoodleOpacityKey, opacity);
    } catch (_) {}
  }
}

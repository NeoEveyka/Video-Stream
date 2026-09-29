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
  final IconData icon;

  const ChatThemeModel({
    required this.id,
    required this.name,
    required this.gradientColors,
    required this.primaryGlow,
    required this.secondaryGlow,
    required this.accentColor,
    required this.bubbleColorMe,
    required this.bubbleColorOther,
    required this.icon,
  });

  /// Dynamic glass island container background derived from active theme
  Color get podBackground {
    final base = gradientColors.isNotEmpty ? gradientColors[1] : const Color(0xFF101822);
    return Color.alphaBlend(base.withValues(alpha: 0.65), const Color(0xFF0F1722)).withValues(alpha: 0.84);
  }

  /// Dynamic glass island border derived from active theme
  Color get podBorder {
    return Color.alphaBlend(accentColor.withValues(alpha: 0.22), Colors.white.withValues(alpha: 0.10));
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

  String _currentThemeId = 'midnight';
  bool _isDoodleEnabled = true;
  double _doodleOpacity = 0.025;
  String? _customImagePath;
  double _wallpaperDim = 0.35; // Default 35% dimming (higher = darker, lower = brighter)

  String get currentThemeId => _currentThemeId;
  bool get isDoodleEnabled => _isDoodleEnabled;
  double get doodleOpacity => _doodleOpacity;
  String? get customImagePath => _customImagePath;
  double get wallpaperDim => _wallpaperDim;

  static final List<ChatThemeModel> themes = [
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
      bubbleColorOther: Color(0xFF182533),
      icon: Icons.nightlight_round,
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
      bubbleColorOther: Color(0xFF0F382A),
      icon: Icons.eco_rounded,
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
      bubbleColorOther: Color(0xFF2B1647),
      icon: Icons.bolt_rounded,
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
      bubbleColorOther: Color(0xFF3B1527),
      icon: Icons.wb_sunny_rounded,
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
      bubbleColorOther: Color(0xFF18181B),
      icon: Icons.dark_mode_rounded,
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
      bubbleColorOther: Color(0xFF13274D),
      icon: Icons.water_drop_rounded,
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
      bubbleColorOther: Color(0xFF38261C),
      icon: Icons.coffee_rounded,
    ),
  ];

  ChatThemeModel get currentTheme {
    return themes.firstWhere(
      (t) => t.id == _currentThemeId,
      orElse: () => themes.first,
    );
  }

  Future<void> init() async {
    try {
      final sp = await SharedPreferences.getInstance();
      _currentThemeId = sp.getString(_prefThemeKey) ?? 'midnight';
      _isDoodleEnabled = sp.getBool(_prefDoodleKey) ?? true;
      _doodleOpacity = sp.getDouble(_prefDoodleOpacityKey) ?? 0.025;
      _wallpaperDim = sp.getDouble(_prefWallpaperDimKey) ?? 0.35;
      final savedPath = sp.getString(_prefCustomImageKey);
      if (savedPath != null && savedPath.isNotEmpty && File(savedPath).existsSync()) {
        _customImagePath = savedPath;
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setTheme(String themeId) async {
    _currentThemeId = themeId;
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

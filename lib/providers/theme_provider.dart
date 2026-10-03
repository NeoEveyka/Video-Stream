import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/constants.dart';

class ThemePreset {
  final String name;
  final Color background;
  final Color surface;
  final Color cardBg;
  final Color glassBorder;
  final String desc;

  const ThemePreset({
    required this.name,
    required this.background,
    required this.surface,
    required this.cardBg,
    required this.glassBorder,
    required this.desc,
  });
}

class ColorPreset {
  final String name;
  final Color primary;
  final Color primaryLight;

  const ColorPreset({
    required this.name,
    required this.primary,
    required this.primaryLight,
  });
}

class ThemeProvider extends ChangeNotifier with WidgetsBindingObserver {
  static const String _prefThemeKey = 'pref_theme_preset_index';
  static const String _prefColorKey = 'pref_color_preset_index';
  static const String _prefAnimKey = 'pref_enable_animations';
  static const String _prefThemeModeKey = 'pref_theme_mode';
  static const String _prefCornerRadiusKey = 'pref_corner_radius';

  int _selectedThemeIndex = 0;
  int _selectedColorIndex = 0;
  bool _enableAnimations = true;
  ThemeMode _themeMode = ThemeMode.system;
  double _cornerRadius = 14.0;

  int get selectedThemeIndex => _selectedThemeIndex;
  int get selectedColorIndex => _selectedColorIndex;
  bool get enableAnimations => _enableAnimations;
  ThemeMode get themeMode => _themeMode;
  double get cornerRadius => _cornerRadius;

  static const List<ThemePreset> themes = [
    ThemePreset(
      name: "Dark Charcoal (Default)",
      background: Color(0xFF131519),
      surface: Color(0xFF1C2028),
      cardBg: Color(0xFF1C2028),
      glassBorder: Color(0xFF2B3240),
      desc: "Sleek modern dark charcoal with crisp slate cards",
    ),
    ThemePreset(
      name: "OLED Pitch Black",
      background: Color(0xFF000000),
      surface: Color(0xFF101012),
      cardBg: Color(0xFF141417),
      glassBorder: Color(0xFF222226),
      desc: "Pure black for OLED battery saving & deep contrast",
    ),
    ThemePreset(
      name: "Midnight Blue",
      background: Color(0xFF0A0F1D),
      surface: Color(0xFF121B2F),
      cardBg: Color(0xFF15213A),
      glassBorder: Color(0xFF213254),
      desc: "Deep space blue palette with subtle ambient glow",
    ),
    ThemePreset(
      name: "Cyberpunk Purple",
      background: Color(0xFF0E071A),
      surface: Color(0xFF1A0E2E),
      cardBg: Color(0xFF21133A),
      glassBorder: Color(0xFF3B1E5E),
      desc: "Futuristic deep violet glow with neon vibrancy",
    ),
    ThemePreset(
      name: "Light Minimalist",
      background: Color(0xFFF8FAFC),
      surface: Color(0xFFFFFFFF),
      cardBg: Color(0xFFFFFFFF),
      glassBorder: Color(0xFFE2E8F0),
      desc: "Clean, ultra-bright, high readability light mode",
    ),
  ];

  static const List<ColorPreset> colorPresets = [
    ColorPreset(
      name: "Royal Blue (Default)",
      primary: Color(0xFF3B82F6),
      primaryLight: Color(0xFF60A5FA),
    ),
    ColorPreset(
      name: "Electric Cyan",
      primary: Color(0xFF0284C7),
      primaryLight: Color(0xFF38BDF8),
    ),
    ColorPreset(
      name: "Emerald Green",
      primary: Color(0xFF059669),
      primaryLight: Color(0xFF10B981),
    ),
    ColorPreset(
      name: "Sunset Violet",
      primary: Color(0xFF7C3AED),
      primaryLight: Color(0xFFA78BFA),
    ),
    ColorPreset(
      name: "Coral Rose",
      primary: Color(0xFFE11D48),
      primaryLight: Color(0xFFFB7185),
    ),
    ColorPreset(
      name: "Amber Gold",
      primary: Color(0xFFD97706),
      primaryLight: Color(0xFFF59E0B),
    ),
  ];

  // Static Active Properties for instant AppColors & AppConstants binding
  static bool isCurrentLight = false;
  static Color currentBackground = const Color(0xFF131519);
  static Color currentSurface = const Color(0xFF1C2028);
  static Color currentSurfaceLight = const Color(0xFF2B3240);
  static Color currentCardBg = const Color(0xFF1C2028);
  static Color currentGlassBorder = const Color(0xFF2B3240);
  static Color currentGlassSurface = const Color(0x1AFFFFFF);
  static Color currentShadowColor = const Color(0x59000000);
  static Color currentNavBarBg = const Color(0xD91C2028);

  static Color currentPrimary = const Color(0xFF3B82F6);
  static Color currentPrimaryLight = const Color(0xFF60A5FA);
  static Color currentPrimaryAccent = const Color(0xFF93C5FD);
  static Color currentSecondary = const Color(0xFF60A5FA);

  static Color currentTextPrimary = const Color(0xFFF8FAFC);
  static Color currentTextSecondary = const Color(0xFF94A3B8);
  static Color currentTextMuted = const Color(0xFF64748B);

  static double currentCornerRadius = 14.0;
  static bool currentEnableAnimations = true;

  void _syncStaticValues() {
    final theme = currentThemePreset;
    final accent = currentColorPreset;
    final isLight = isLightTheme;
    isCurrentLight = isLight;

    currentBackground = theme.background;
    currentSurface = theme.surface;
    currentSurfaceLight = isLight
        ? const Color(0xFFF1F5F9)
        : (Color.lerp(theme.surface, Colors.white, 0.08) ?? const Color(0xFF282E3A));
    currentCardBg = theme.cardBg;
    currentGlassBorder = theme.glassBorder;
    currentGlassSurface = isLight
        ? Colors.black.withValues(alpha: 0.035)
        : Colors.white.withValues(alpha: 0.08);
    currentShadowColor = isLight
        ? Colors.black.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.35);
    currentNavBarBg = isLight
        ? const Color(0xF2FFFFFF)
        : theme.surface.withValues(alpha: 0.90);

    currentPrimary = accent.primary;
    // In Light Mode, primaryLight adapts to high contrast accent so it is crystal clear on light surfaces
    // In Dark Mode, primaryLight remains luminous and glowing on dark surfaces
    currentPrimaryLight = isLight ? accent.primary : accent.primaryLight;
    currentPrimaryAccent = isLight
        ? accent.primary
        : (Color.lerp(accent.primaryLight, Colors.white, 0.15) ?? accent.primaryLight);
    currentSecondary = isLight ? accent.primary : accent.primaryLight;

    currentTextPrimary = isLight ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    currentTextSecondary = isLight ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    currentTextMuted = isLight ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    currentCornerRadius = _cornerRadius;
    currentEnableAnimations = _enableAnimations;

    try {
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isLight ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: theme.background,
        systemNavigationBarIconBrightness: isLight ? Brightness.dark : Brightness.light,
      ));
    } catch (_) {}
  }

  ThemeProvider() {
    try {
      WidgetsBinding.instance.addObserver(this);
    } catch (_) {}
    _syncStaticValues();
    _loadFromPrefs();
  }

  @override
  void didChangePlatformBrightness() {
    if (_themeMode == ThemeMode.system) {
      _syncStaticValues();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    try {
      WidgetsBinding.instance.removeObserver(this);
    } catch (_) {}
    super.dispose();
  }

  ThemePreset get currentThemePreset {
    if (_themeMode == ThemeMode.system) {
      final brightness = WidgetsBinding.instance.platformDispatcher.platformBrightness;
      if (brightness == Brightness.light) {
        return themes[4]; // Light Minimalist
      } else {
        final darkIdx = (_selectedThemeIndex == 4) ? 0 : _selectedThemeIndex;
        return themes[darkIdx.clamp(0, themes.length - 1)];
      }
    } else if (_themeMode == ThemeMode.light) {
      return themes[4];
    } else {
      final darkIdx = (_selectedThemeIndex == 4) ? 0 : _selectedThemeIndex;
      return themes[darkIdx.clamp(0, themes.length - 1)];
    }
  }

  ColorPreset get currentColorPreset =>
      colorPresets[_selectedColorIndex.clamp(0, colorPresets.length - 1)];

  Color get backgroundColor => currentThemePreset.background;
  Color get surfaceColor => currentThemePreset.surface;
  Color get cardBgColor => currentThemePreset.cardBg;
  Color get glassBorderColor => currentThemePreset.glassBorder;
  Color get primaryColor => currentColorPreset.primary;
  Color get primaryLightColor => isLightTheme ? currentColorPreset.primary : currentColorPreset.primaryLight;

  bool get isLightTheme {
    if (_themeMode == ThemeMode.light) return true;
    if (_themeMode == ThemeMode.dark) return false;
    final brightness = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    return brightness == Brightness.light;
  }

  Color get textPrimaryColor => isLightTheme ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
  Color get textSecondaryColor => isLightTheme ? const Color(0xFF475569) : const Color(0xFF94A3B8);
  Color get textMutedColor => isLightTheme ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _selectedThemeIndex = prefs.getInt(_prefThemeKey) ?? 0;
      _selectedColorIndex = prefs.getInt(_prefColorKey) ?? 0;
      _enableAnimations = prefs.getBool(_prefAnimKey) ?? true;
      _cornerRadius = prefs.getDouble(_prefCornerRadiusKey) ?? 14.0;
      final modeStr = prefs.getString(_prefThemeModeKey) ?? 'system';
      if (modeStr == 'light') {
        _themeMode = ThemeMode.light;
      } else if (modeStr == 'dark') {
        _themeMode = ThemeMode.dark;
      } else {
        _themeMode = ThemeMode.system;
      }
      _syncStaticValues();
      notifyListeners();
    } catch (e) {
      debugPrint("Error loading theme prefs: $e");
    }
  }

  Future<void> setThemeIndex(int index) async {
    if (index < 0 || index >= themes.length) return;
    _selectedThemeIndex = index;
    if (index == 4) {
      _themeMode = ThemeMode.light;
    } else {
      _themeMode = ThemeMode.dark;
    }
    _syncStaticValues();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefThemeKey, index);
    await prefs.setString(_prefThemeModeKey, _themeMode.name);
  }

  Future<void> setColorIndex(int index) async {
    if (index < 0 || index >= colorPresets.length) return;
    _selectedColorIndex = index;
    _syncStaticValues();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefColorKey, index);
  }

  Future<void> setEnableAnimations(bool enable) async {
    _enableAnimations = enable;
    _syncStaticValues();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefAnimKey, enable);
  }

  Future<void> setCornerRadius(double radius) async {
    _cornerRadius = radius;
    _syncStaticValues();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_prefCornerRadiusKey, radius);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    if (mode == ThemeMode.light) {
      _selectedThemeIndex = 4;
    } else if (mode == ThemeMode.dark && _selectedThemeIndex == 4) {
      _selectedThemeIndex = 0;
    }
    _syncStaticValues();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefThemeModeKey, mode.name);
    await prefs.setInt(_prefThemeKey, _selectedThemeIndex);
  }

  ThemeData get themeData {
    final theme = currentThemePreset;
    final accent = currentColorPreset;
    final isLight = isLightTheme;
    final brightness = isLight ? Brightness.light : Brightness.dark;

    final primaryTxt = textPrimaryColor;
    final secondaryTxt = textSecondaryColor;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: theme.background,
      primaryColor: accent.primary,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: accent.primary,
        onPrimary: Colors.white,
        secondary: accent.primaryLight,
        onSecondary: Colors.white,
        surface: theme.surface,
        onSurface: primaryTxt,
        error: AppColors.danger,
        onError: Colors.white,
      ),
      textTheme: (isLight ? GoogleFonts.interTextTheme() : GoogleFonts.interTextTheme(ThemeData.dark().textTheme)).copyWith(
        displayLarge: GoogleFonts.outfit(
          color: primaryTxt,
          fontWeight: FontWeight.bold,
          fontSize: 26,
        ),
        titleLarge: GoogleFonts.outfit(
          color: primaryTxt,
          fontWeight: FontWeight.w600,
          fontSize: 18,
        ),
        titleMedium: GoogleFonts.inter(
          color: primaryTxt,
          fontWeight: FontWeight.w500,
          fontSize: 15,
        ),
        bodyLarge: GoogleFonts.inter(
          color: primaryTxt,
          fontSize: 14,
        ),
        bodyMedium: GoogleFonts.inter(
          color: secondaryTxt,
          fontSize: 12,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: theme.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 50,
        titleTextStyle: GoogleFonts.outfit(
          color: primaryTxt,
          fontSize: 17,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.2,
        ),
        iconTheme: IconThemeData(
          color: primaryTxt,
          size: 18,
        ),
        actionsIconTheme: IconThemeData(
          color: primaryTxt,
          size: 18,
        ),
      ),
      cardTheme: CardThemeData(
        color: theme.cardBg,
        elevation: isLight ? 1 : 2,
        shadowColor: isLight ? Colors.black12 : Colors.black26,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_cornerRadius),
          side: BorderSide(color: theme.glassBorder, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: theme.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: TextStyle(color: textMutedColor, fontSize: 13),
        labelStyle: TextStyle(color: secondaryTxt, fontSize: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_cornerRadius > 12 ? 10 : _cornerRadius),
          borderSide: BorderSide(color: theme.glassBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_cornerRadius > 12 ? 10 : _cornerRadius),
          borderSide: BorderSide(color: theme.glassBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_cornerRadius > 12 ? 10 : _cornerRadius),
          borderSide: BorderSide(color: accent.primaryLight, width: 1.5),
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: theme.surface,
        selectedItemColor: accent.primaryLight,
        unselectedItemColor: textMutedColor,
        type: BottomNavigationBarType.fixed,
        elevation: 8,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: theme.surface,
        titleTextStyle: GoogleFonts.outfit(
          color: primaryTxt,
          fontWeight: FontWeight.bold,
          fontSize: 18,
        ),
        contentTextStyle: GoogleFonts.inter(
          color: secondaryTxt,
          fontSize: 13.5,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_cornerRadius + 4),
          side: BorderSide(color: theme.glassBorder),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: theme.surface,
        elevation: isLight ? 4 : 8,
        shadowColor: isLight ? Colors.black12 : Colors.black54,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: theme.glassBorder, width: 1),
        ),
        textStyle: GoogleFonts.inter(
          color: primaryTxt,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: theme.surface,
        modalBackgroundColor: theme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: theme.glassBorder,
        thickness: 1,
        space: 1,
      ),
    );
  }
}

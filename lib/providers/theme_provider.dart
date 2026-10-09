import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/chat_theme_service.dart';
import '../utils/constants.dart';
import '../utils/app_theme.dart';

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
      name: "Liquid Obsidian Glass (Default)",
      background: Color(0xFF0C0D12),
      surface: Color(0xFF14151E),
      cardBg: Color(0xFF161822),
      glassBorder: Color(0x2EFFFFFF),
      desc: "Luxury frosted obsidian glass with luminous edge highlights & crystal sheen",
    ),
    ThemePreset(
      name: "OLED Frosted Glass",
      background: Color(0xFF000000),
      surface: Color(0xFF0E0E12),
      cardBg: Color(0xFF121217),
      glassBorder: Color(0x28FFFFFF),
      desc: "Pure OLED black with translucent floating glass accents & deep contrast",
    ),
    ThemePreset(
      name: "Midnight Cobalt Glass",
      background: Color(0xFF080C18),
      surface: Color(0xFF0F172C),
      cardBg: Color(0xFF121D36),
      glassBorder: Color(0x3838BDF8),
      desc: "Deep celestial blue frosted glass with neon ambient aura",
    ),
    ThemePreset(
      name: "Cyberpunk Aurora Glass",
      background: Color(0xFF0B0616),
      surface: Color(0xFF160B2A),
      cardBg: Color(0xFF1D0E38),
      glassBorder: Color(0x3EA855F7),
      desc: "Futuristic violet glow glass with vibrant neon edges",
    ),
    ThemePreset(
      name: "Luminescent Pearl Glass (Light)",
      background: Color(0xFFF4F6FB),
      surface: Color(0xFFFFFFFF),
      cardBg: Color(0xFFFFFFFF),
      glassBorder: Color(0x240A1128),
      desc: "Ultra-clean frosted pearl glass with royal blue reflections",
    ),
  ];

  static const List<ColorPreset> colorPresets = [
    ColorPreset(
      name: "Rose Mauve (Default)",
      primary: Color(0xFFC86D9C),
      primaryLight: Color(0xFFE49EC6),
    ),
    ColorPreset(
      name: "Royal Blue",
      primary: Color(0xFF0047AB),
      primaryLight: Color(0xFF2563EB),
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
      name: "Amber Gold",
      primary: Color(0xFFD97706),
      primaryLight: Color(0xFFF59E0B),
    ),
  ];

  // Static Active Properties for instant AppColors & AppConstants binding
  static bool isCurrentLight = false;
  static Color currentBackground = const Color(0xFF0F1014);
  static Color currentSurface = const Color(0xFF17181F);
  static Color currentSurfaceLight = const Color(0xFF22242D);
  static Color currentCardBg = const Color(0xFF17181F);
  static Color currentGlassBorder = const Color(0xFF2B2D38);
  static Color currentGlassBorderHighlight = const Color(0x40FFFFFF);
  static Color currentGlassSurface = const Color(0x1AFFFFFF);
  static Color currentGlassSurfaceSubtle = const Color(0x0DFFFFFF);
  static Color currentShadowColor = const Color(0x66000000);
  static Color currentNavBarBg = const Color(0xEE17181F);

  static Color currentPrimary = const Color(0xFFC86D9C);
  static Color currentPrimaryLight = const Color(0xFFE49EC6);
  static Color currentPrimaryAccent = const Color(0xFFF3B8DB);
  static Color currentSecondary = const Color(0xFFE49EC6);

  static Color currentTextPrimary = const Color(0xFFF9FAFB);
  static Color currentTextSecondary = const Color(0xFF9CA3AF);
  static Color currentTextMuted = const Color(0xFF6B7280);

  static double currentCornerRadius = 14.0;
  static bool currentEnableAnimations = true;

  void _syncStaticValues() {
    final themePreset = currentThemePreset;
    final accent = currentColorPreset;
    final isLight = isLightTheme;
    isCurrentLight = isLight;

    currentBackground = themePreset.background;
    currentSurface = themePreset.surface;
    currentSurfaceLight = isLight
        ? const Color(0xFFF0EAE0)  // Warm cream surface for chips/inputs
        : (Color.lerp(themePreset.surface, Colors.white, 0.08) ?? const Color(0xFF22242D));
    currentCardBg = themePreset.cardBg;
    currentGlassBorder = themePreset.glassBorder;
    currentGlassBorderHighlight = isLight
        ? Colors.white.withValues(alpha: 0.90)
        : Colors.white.withValues(alpha: 0.25);
    // Translucent frosted glass surfaces with subtle luminous alpha
    currentGlassSurface = isLight
        ? Colors.white.withValues(alpha: 0.72)
        : Colors.white.withValues(alpha: 0.08);
    currentGlassSurfaceSubtle = isLight
        ? Colors.white.withValues(alpha: 0.45)
        : Colors.white.withValues(alpha: 0.04);
    currentShadowColor = isLight
        ? const Color(0x140A1128)
        : const Color(0x66000000);
    currentNavBarBg = isLight
        ? const Color(0xF2FAF5EE)  // Frosted Light Cream nav bar
        : themePreset.surface.withValues(alpha: 0.88);

    currentPrimary = accent.primary;
    // Light mode: use rich primary
    // Dark mode: use primaryLight (bright luminous accent on dark background)
    currentPrimaryLight = isLight ? accent.primary : accent.primaryLight;
    currentPrimaryAccent = isLight
        ? const Color(0xFF003D99)
        : (Color.lerp(accent.primaryLight, Colors.white, 0.15) ?? accent.primaryLight);
    currentSecondary = isLight ? accent.primary : accent.primaryLight;

    // Proper high-contrast text for each mode
    currentTextPrimary   = isLight ? const Color(0xFF0A1128) : const Color(0xFFF9FAFB);
    currentTextSecondary = isLight ? const Color(0xFF334155) : const Color(0xFF9CA3AF);
    currentTextMuted     = isLight ? const Color(0xFF64748B) : const Color(0xFF6B7280);

    currentCornerRadius = _cornerRadius;
    currentEnableAnimations = _enableAnimations;

    try {
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isLight ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: themePreset.background,
        systemNavigationBarIconBrightness: isLight ? Brightness.dark : Brightness.light,
      ));
    } catch (_) {}

    try {
      ChatThemeService.instance.syncWithAppTheme(!isLight);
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
        return themes[4]; // Royal Cream & Blue (Light)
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

  Color get textPrimaryColor => isLightTheme ? const Color(0xFF0A1128) : const Color(0xFFF8FAFC);
  Color get textSecondaryColor => isLightTheme ? const Color(0xFF334155) : const Color(0xFF94A3B8);
  Color get textMutedColor => isLightTheme ? const Color(0xFF64748B) : const Color(0xFF64748B);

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

  // ── Public theme getters used by MaterialApp ────────────────────────────
  ThemeData get lightThemeData => _buildThemeData(isLight: true);
  ThemeData get darkThemeData  => _buildThemeData(isLight: false);

  /// Legacy alias — returns the theme matching the *current* mode.
  /// Kept so any existing code that calls themeProvider.themeData still compiles.
  ThemeData get themeData => _buildThemeData(isLight: isLightTheme);

  ThemeData _buildThemeData({required bool isLight}) {
    // For light, always use the "Royal Cream & Blue" preset.
    // For dark, use the user-selected dark preset.
    final ThemePreset themePreset = isLight
        ? themes[4]
        : themes[(_selectedThemeIndex == 4 ? 0 : _selectedThemeIndex).clamp(0, themes.length - 1)];
    final accent = currentColorPreset;
    final brightness = isLight ? Brightness.light : Brightness.dark;

    // Text colors
    final Color primaryTxt   = isLight ? const Color(0xFF0A1128) : const Color(0xFFF9FAFB);
    final Color secondaryTxt = isLight ? const Color(0xFF334155) : const Color(0xFF9CA3AF);
    final Color mutedTxt     = isLight ? const Color(0xFF64748B) : const Color(0xFF6B7280);

    // Accent: in light mode keep primary (dark royal blue on cream), in dark use primaryLight (glows on dark)
    final Color accentMain  = accent.primary;
    final Color accentLight = isLight ? accent.primary : accent.primaryLight;

    // Surface colours
    final Color scaffoldBg     = themePreset.background;
    final Color surfaceColor   = themePreset.surface;
    final Color cardColor      = themePreset.cardBg;
    final Color borderColor    = themePreset.glassBorder;
    // surfaceContainerLow / High — used by Material3 widgets (Drawer, Dialog, etc.)
    final Color surfaceLow  = isLight ? const Color(0xFFFAF8F4) : const Color(0xFF13141A);
    final Color surfaceHigh = isLight ? const Color(0xFFEDE7DC) : const Color(0xFF22242D);

    // Input fill: slightly lighter than surface in dark, warm cream tint in light
    final Color inputFill = isLight
        ? const Color(0xFFF2ECE1)
        : const Color(0xFF1E2028);

    final double r = _cornerRadius;
    final double inputR = r > 12 ? 10 : r;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: scaffoldBg,
      primaryColor: accentMain,
      // ── Full Material3 ColorScheme ─────────────────────────────────────
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: accentMain,
        onPrimary: Colors.white,
        primaryContainer: isLight
            ? const Color(0xFFDCE8FC)
            : Color.lerp(accentMain, Colors.black, 0.50)!,
        onPrimaryContainer: isLight ? const Color(0xFF002D72) : accentLight,
        secondary: accentLight,
        onSecondary: Colors.white,
        secondaryContainer: isLight
            ? const Color(0xFFE8EFFD)
            : Color.lerp(accentLight, Colors.black, 0.50)!,
        onSecondaryContainer: isLight ? const Color(0xFF002D72) : accentLight,
        surface: surfaceColor,
        onSurface: primaryTxt,
        surfaceContainerLowest: scaffoldBg,
        surfaceContainerLow: surfaceLow,
        surfaceContainer: isLight ? const Color(0xFFFAF6EE) : themePreset.surface,
        surfaceContainerHigh: surfaceHigh,
        surfaceContainerHighest: isLight ? const Color(0xFFE2DACD) : surfaceHigh,
        onSurfaceVariant: secondaryTxt,
        outline: borderColor,
        outlineVariant: isLight
            ? const Color(0xFFDCD4C6)
            : Color.lerp(borderColor, Colors.white, 0.08)!,
        error: AppColors.danger,
        onError: Colors.white,
        shadow: isLight ? const Color(0x140A1128) : Colors.black,
        scrim: Colors.black,
      ),
      // ── TextTheme ───────────────────────────────────────────────────────
      textTheme: (isLight
              ? GoogleFonts.interTextTheme()
              : GoogleFonts.interTextTheme(ThemeData.dark().textTheme))
          .copyWith(
        displayLarge: GoogleFonts.outfit(
            color: primaryTxt, fontWeight: FontWeight.bold, fontSize: 26),
        titleLarge: GoogleFonts.outfit(
            color: primaryTxt, fontWeight: FontWeight.w600, fontSize: 18),
        titleMedium: GoogleFonts.inter(
            color: primaryTxt, fontWeight: FontWeight.w500, fontSize: 15),
        bodyLarge:  GoogleFonts.inter(color: primaryTxt,   fontSize: 14),
        bodyMedium: GoogleFonts.inter(color: secondaryTxt, fontSize: 12),
        bodySmall:  GoogleFonts.inter(color: mutedTxt,     fontSize: 11),
        labelSmall: GoogleFonts.inter(color: mutedTxt,     fontSize: 10),
      ),
      // ── AppBar ──────────────────────────────────────────────────────────
      appBarTheme: AppBarTheme(
        backgroundColor: surfaceColor,
        foregroundColor: primaryTxt,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 50,
        titleTextStyle: GoogleFonts.outfit(
            color: primaryTxt, fontSize: 17,
            fontWeight: FontWeight.bold, letterSpacing: 0.2),
        iconTheme: IconThemeData(color: primaryTxt, size: 18),
        actionsIconTheme: IconThemeData(color: primaryTxt, size: 18),
      ),
      // ── Card ────────────────────────────────────────────────────────────
      cardTheme: CardThemeData(
        color: cardColor,
        elevation: isLight ? 1 : 2,
        shadowColor: isLight
            ? const Color(0x140A1128)
            : Colors.black.withValues(alpha: 0.30),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(r),
          side: BorderSide(color: borderColor, width: 1),
        ),
      ),
      // ── Input / TextField ───────────────────────────────────────────────
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: inputFill,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: TextStyle(color: mutedTxt, fontSize: 13),
        labelStyle: TextStyle(color: secondaryTxt, fontSize: 13),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(inputR),
            borderSide: BorderSide(color: borderColor)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(inputR),
            borderSide: BorderSide(color: borderColor)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(inputR),
            borderSide: BorderSide(color: accentLight, width: 1.5)),
        errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(inputR),
            borderSide: BorderSide(color: AppColors.danger, width: 1.2)),
        focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(inputR),
            borderSide: BorderSide(color: AppColors.danger, width: 1.5)),
      ),
      // ── Bottom Navigation Bar ────────────────────────────────────────────
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: isLight ? const Color(0xFFFAF5EE) : surfaceColor,
        selectedItemColor: accentMain,
        unselectedItemColor: mutedTxt,
        type: BottomNavigationBarType.fixed,
        elevation: 8,
      ),
      // ── NavigationBar (Material3) ─────────────────────────────────────────
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isLight ? const Color(0xFFFAF5EE) : surfaceColor,
        indicatorColor: accentMain.withValues(alpha: isLight ? 0.15 : 0.25),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: accentMain, size: 22);
          }
          return IconThemeData(color: mutedTxt, size: 22);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return GoogleFonts.inter(
                color: accentMain, fontSize: 11, fontWeight: FontWeight.w600);
          }
          return GoogleFonts.inter(color: mutedTxt, fontSize: 11);
        }),
      ),
      // ── Dialog ──────────────────────────────────────────────────────────
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceColor,
        titleTextStyle: GoogleFonts.outfit(
            color: primaryTxt, fontWeight: FontWeight.bold, fontSize: 18),
        contentTextStyle:
            GoogleFonts.inter(color: secondaryTxt, fontSize: 13.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(r + 4),
          side: BorderSide(color: borderColor),
        ),
      ),
      // ── Popup Menu ──────────────────────────────────────────────────────
      popupMenuTheme: PopupMenuThemeData(
        color: surfaceColor,
        elevation: isLight ? 4 : 8,
        shadowColor: isLight
            ? const Color(0x180A1128)
            : Colors.black.withValues(alpha: 0.55),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: borderColor, width: 1),
        ),
        textStyle: GoogleFonts.inter(
            color: primaryTxt, fontSize: 13, fontWeight: FontWeight.w500),
      ),
      // ── Bottom Sheet ─────────────────────────────────────────────────────
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surfaceColor,
        modalBackgroundColor: surfaceColor,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),
      // ── Divider ──────────────────────────────────────────────────────────
      dividerTheme: DividerThemeData(
          color: borderColor, thickness: 1, space: 1),
      // ── Switch / Checkbox / Radio ─────────────────────────────────────────
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return isLight ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return accentMain;
          return isLight ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
        }),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return accentMain;
          return Colors.transparent;
        }),
        checkColor: WidgetStateProperty.all(Colors.white),
        side: BorderSide(
            color: isLight ? const Color(0xFF94A3B8) : const Color(0xFF475569),
            width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return accentMain;
          return isLight ? const Color(0xFF94A3B8) : const Color(0xFF475569);
        }),
      ),
      // ── ListTile ─────────────────────────────────────────────────────────
      listTileTheme: ListTileThemeData(
        tileColor: Colors.transparent,
        iconColor: secondaryTxt,
        textColor: primaryTxt,
        subtitleTextStyle: GoogleFonts.inter(color: mutedTxt, fontSize: 12),
      ),
      // ── Chip ────────────────────────────────────────────────────────────
      chipTheme: ChipThemeData(
        backgroundColor:
            isLight ? const Color(0xFFF0EAE0) : surfaceHigh,
        labelStyle: GoogleFonts.inter(color: primaryTxt, fontSize: 12),
        side: BorderSide(color: borderColor),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        selectedColor: accentMain.withValues(alpha: 0.20),
        checkmarkColor: accentMain,
      ),
      // ── Snack Bar ────────────────────────────────────────────────────────
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isLight ? const Color(0xFF0A1128) : const Color(0xFFF8FAFC),
        contentTextStyle: GoogleFonts.inter(
            color: isLight ? Colors.white : const Color(0xFF0F172A),
            fontSize: 13),
        actionTextColor: isLight ? const Color(0xFF60A5FA) : accentLight,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      // ── Progress Indicator ────────────────────────────────────────────────
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accentMain,
        linearTrackColor: isLight
            ? const Color(0xFFE5DFD3)
            : const Color(0xFF334155),
      ),
      // ── Icon ─────────────────────────────────────────────────────────────
      iconTheme: IconThemeData(color: secondaryTxt, size: 20),
      // ── Smooth Page Transitions ──────────────────────────────────────────
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: AppPageTransitionsBuilder(),
          TargetPlatform.iOS: AppPageTransitionsBuilder(),
          TargetPlatform.macOS: AppPageTransitionsBuilder(),
          TargetPlatform.windows: AppPageTransitionsBuilder(),
          TargetPlatform.linux: AppPageTransitionsBuilder(),
        },
      ),
    );
  }
}

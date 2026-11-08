import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/chat_theme_service.dart';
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

  // Memoized ThemeData — rebuilt only when theme settings actually change
  ThemeData? _cachedLightTheme;
  ThemeData? _cachedDarkTheme;

  int get selectedThemeIndex => _selectedThemeIndex;
  int get selectedColorIndex => _selectedColorIndex;
  bool get enableAnimations => _enableAnimations;
  ThemeMode get themeMode => _themeMode;
  double get cornerRadius => _cornerRadius;
  bool get isDarkMode => !isCurrentLight;
  bool get isLightMode => isCurrentLight;

  static const List<ThemePreset> themes = [
    ThemePreset(
      name: "CNEVOZ Deep Navy (Dark Default)",
      background: Color(0xFF101820),
      surface: Color(0xFF182632),
      cardBg: Color(0xFF182632),
      glassBorder: Color(0xFF34414D),
      desc:
          "Premium CNEVOZ deep navy surfaces with bronze branding & sky-blue accents",
    ),
    ThemePreset(
      name: "CNEVOZ OLED Black",
      background: Color(0xFF000000),
      surface: Color(0xFF101820),
      cardBg: Color(0xFF182632),
      glassBorder: Color(0xFF34414D),
      desc:
          "Pure OLED black with translucent navy floating cards & deep contrast",
    ),
    ThemePreset(
      name: "CNEVOZ Midnight Slate",
      background: Color(0xFF0D131A),
      surface: Color(0xFF141D26),
      cardBg: Color(0xFF1C2834),
      glassBorder: Color(0xFF2F3E4D),
      desc: "Deep celestial slate frosted glass with refined border contrast",
    ),
    ThemePreset(
      name: "CNEVOZ Cyberpunk Navy",
      background: Color(0xFF0A1017),
      surface: Color(0xFF121B24),
      cardBg: Color(0xFF1A2633),
      glassBorder: Color(0x3893D5FF),
      desc: "Deep navy glass with luminous cyan highlights & modern glow",
    ),
    ThemePreset(
      name: "CNEVOZ Modern Light (Light Default)",
      background: Color(0xFFF8FAFC),
      surface: Color(0xFFFFFFFF),
      cardBg: Color(0xFFFFFFFF),
      glassBorder: Color(0xFFE2E8F0),
      desc: "Clean light backgrounds, white cards, and vibrant blue accents",
    ),
  ];

  static const List<ColorPreset> colorPresets = [
    ColorPreset(
      name: "CNEVOZ Blue (Default)",
      primary: Color(0xFF1689D5),
      primaryLight: Color(0xFF93D5FF),
    ),
    ColorPreset(
      name: "CNEVOZ Brand Bronze & Brown",
      primary: Color(0xFF6B4636),
      primaryLight: Color(0xFFC18A65),
    ),
    ColorPreset(
      name: "Electric Sky",
      primary: Color(0xFF0284C7),
      primaryLight: Color(0xFF38BDF8),
    ),
    ColorPreset(
      name: "Emerald Green",
      primary: Color(0xFF059669),
      primaryLight: Color(0xFF22C55E),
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
  static Color currentBrand = const Color(0xFF1689D5);
  static Color currentBackground = const Color(0xFF101820);
  static Color currentSurface = const Color(0xFF182632);
  static Color currentSurfaceLight = const Color(0xFF253746);
  static Color currentSecondaryBg = const Color(0xFF253746);
  static Color currentBlueHighlight = const Color(0xFF3A8EDB);
  static Color currentDivider = const Color(0xFF34414D);
  static Color currentCardBg = const Color(0xFF182632);
  static Color currentGlassBorder = const Color(0xFF34414D);
  static Color currentGlassBorderHighlight = const Color(0xFF34414D);
  static Color currentGlassSurface = const Color(0xFF182632);
  static Color currentGlassSurfaceSubtle = const Color(0xFF253746);
  static Color currentShadowColor = const Color(0x66000000);
  static Color currentNavBarBg = const Color(0xFA182632);

  static Color currentPrimary = const Color(0xFF93D5FF);
  static Color currentPrimaryLight = const Color(0xFF3A8EDB);
  static Color currentPrimaryAccent = const Color(0xFF93D5FF);
  static Color currentSecondary = const Color(0xFF3A8EDB);

  static Color currentTextPrimary = const Color(0xFFF5F7FA);
  static Color currentTextSecondary = const Color(0xFFA3AFBC);
  static Color currentTextMuted = const Color(0xFFA3AFBC);

  static double currentCornerRadius = 14.0;
  static bool currentEnableAnimations = true;

  void _syncStaticValues() {
    final themePreset = currentThemePreset;
    final accent = currentColorPreset;
    final isLight = isLightTheme;
    isCurrentLight = isLight;

    // Dynamic Accent Integration: Automatically adapts to the chosen accent highlight color
    currentBrand = isLight ? accent.primary : accent.primaryLight;
    currentSecondaryBg = isLight
        ? const Color(0xFFF1F5F9)
        : const Color(0xFF253746);
    currentBlueHighlight = accent.primaryLight;
    currentDivider = isLight
        ? const Color(0xFFE2E8F0)
        : const Color(0xFF34414D);

    currentBackground = themePreset.background;
    currentSurface = themePreset.surface;
    currentSurfaceLight = isLight
        ? const Color(0xFFF1F5F9)
        : (Color.lerp(themePreset.surface, Colors.white, 0.08) ??
              const Color(0xFF253746));
    currentCardBg = themePreset.cardBg;
    currentGlassBorder = themePreset.glassBorder;
    currentGlassBorderHighlight = isLight
        ? const Color(0xFFE2E8F0)
        : const Color(0xFF34414D);
    currentGlassSurface = isLight
        ? Colors.white.withValues(alpha: 0.95)
        : const Color(0xFF182632).withValues(alpha: 0.95);
    currentGlassSurfaceSubtle = isLight
        ? const Color(0xFFF1F5F9).withValues(alpha: 0.75)
        : const Color(0xFF253746).withValues(alpha: 0.75);
    currentShadowColor = isLight
        ? const Color(0x0C0F172A)
        : const Color(0x66000000);
    currentNavBarBg = isLight
        ? const Color(0xFFFFFFFF)
        : const Color(0xFA182632);

    // Accent: Adapts fully to the selected ColorPreset
    currentPrimary = isLight ? accent.primary : accent.primaryLight;
    currentPrimaryLight = accent.primaryLight;
    currentPrimaryAccent = isLight
        ? accent.primary
        : (Color.lerp(accent.primaryLight, Colors.white, 0.15) ??
              accent.primaryLight);
    currentSecondary = accent.primary;

    // High-contrast typography
    currentTextPrimary = isLight
        ? const Color(0xFF0F172A)
        : const Color(0xFFF5F7FA);
    currentTextSecondary = isLight
        ? const Color(0xFF64748B)
        : const Color(0xFFA3AFBC);
    currentTextMuted = isLight
        ? const Color(0xFF64748B)
        : const Color(0xFFA3AFBC);

    currentCornerRadius = _cornerRadius;
    currentEnableAnimations = _enableAnimations;

    try {
      SystemChrome.setSystemUIOverlayStyle(
        SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isLight ? Brightness.dark : Brightness.light,
          statusBarBrightness: isLight ? Brightness.light : Brightness.dark,
          systemNavigationBarColor: themePreset.background,
          systemNavigationBarIconBrightness: isLight
              ? Brightness.dark
              : Brightness.light,
        ),
      );
    } catch (_) {}

    try {
      ChatThemeService.instance.syncWithAppTheme(
        !isLight,
        accentColor: accent.primary,
        accentLightColor: accent.primaryLight,
      );
    } catch (_) {}
  }

  ThemeProvider() {
    try {
      WidgetsBinding.instance.addObserver(this);
    } catch (_) {}
    _syncStaticValues();
    _loadFromPrefs();
  }

  /// Explicitly pre-load theme preferences from storage before runApp
  Future<void> loadPrefs() async {
    await _loadFromPrefs();
  }

  @override
  void didChangePlatformBrightness() {
    if (_themeMode == ThemeMode.system) {
      _invalidateThemeCache();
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
      final brightness =
          WidgetsBinding.instance.platformDispatcher.platformBrightness;
      if (brightness == Brightness.light) {
        return themes[4]; // Warm Ivory (Light)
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

  Color get brandColor => currentBrand;
  Color get backgroundColor => currentThemePreset.background;
  Color get surfaceColor => currentThemePreset.surface;
  Color get cardBgColor => currentThemePreset.cardBg;
  Color get secondaryBackgroundColor => currentSecondaryBg;
  Color get glassBorderColor => currentThemePreset.glassBorder;
  Color get primaryColor => isLightTheme
      ? currentColorPreset.primary
      : currentColorPreset.primaryLight;
  Color get primaryLightColor =>
      isLightTheme ? currentBlueHighlight : currentColorPreset.primaryLight;

  bool get isLightTheme {
    if (_themeMode == ThemeMode.light) return true;
    if (_themeMode == ThemeMode.dark) return false;
    final brightness =
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
    return brightness == Brightness.light;
  }

  Color get textPrimaryColor =>
      isLightTheme ? const Color(0xFF241A16) : const Color(0xFFF5F7FA);
  Color get textSecondaryColor =>
      isLightTheme ? const Color(0xFF7B8490) : const Color(0xFFA3AFBC);
  Color get textMutedColor =>
      isLightTheme ? const Color(0xFF7B8490) : const Color(0xFFA3AFBC);

  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _selectedThemeIndex = prefs.getInt(_prefThemeKey) ?? 0;
      _selectedColorIndex = prefs.getInt(_prefColorKey) ?? 0;
      updateLauncherIcon(_selectedColorIndex);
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
      _invalidateThemeCache();
      notifyListeners();
    } catch (e) {
      debugPrint("Error loading theme prefs: $e");
    }
  }

  static const MethodChannel _iconChannel =
      MethodChannel('video.play.in.link_saver/app_icon');

  static const List<String> _iconAliasKeys = [
    'default',
    'bronze',
    'sky',
    'green',
    'violet',
    'gold',
  ];

  String get activeAppIconAsset {
    if (_selectedColorIndex >= 0 && _selectedColorIndex < _iconAliasKeys.length) {
      final key = _iconAliasKeys[_selectedColorIndex];
      if (key != 'default') {
        return 'assets/icons/app_icon_$key.png';
      }
    }
    return 'assets/icons/app_icon.png';
  }

  static Future<void> updateLauncherIcon(int colorIndex) async {
    try {
      if (colorIndex >= 0 && colorIndex < _iconAliasKeys.length) {
        final iconKey = _iconAliasKeys[colorIndex];
        await _iconChannel.invokeMethod('setAppIcon', {'iconName': iconKey});
      }
    } catch (e) {
      debugPrint("Failed to update launcher app icon: $e");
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
    _invalidateThemeCache();
    _syncStaticValues();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefThemeKey, index);
    await prefs.setString(_prefThemeModeKey, _themeMode.name);
  }

  Future<void> setColorIndex(int index) async {
    if (index < 0 || index >= colorPresets.length) return;
    _selectedColorIndex = index;
    _invalidateThemeCache();
    _syncStaticValues();
    notifyListeners();
    updateLauncherIcon(index);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefColorKey, index);
  }

  Future<void> setEnableAnimations(bool enable) async {
    _enableAnimations = enable;
    _invalidateThemeCache();
    _syncStaticValues();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefAnimKey, enable);
  }

  Future<void> setCornerRadius(double radius) async {
    _cornerRadius = radius;
    _invalidateThemeCache();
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
    _invalidateThemeCache();
    _syncStaticValues();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefThemeModeKey, mode.name);
    await prefs.setInt(_prefThemeKey, _selectedThemeIndex);
  }

  void _invalidateThemeCache() {
    _cachedLightTheme = null;
    _cachedDarkTheme = null;
  }

  // ── Public theme getters used by MaterialApp ────────────────────────────
  ThemeData get lightThemeData => _cachedLightTheme ??= _buildThemeData(isLight: true);
  ThemeData get darkThemeData => _cachedDarkTheme ??= _buildThemeData(isLight: false);

  ThemeData get themeData {
    final isLight = isLightTheme;
    return isLight ? lightThemeData : darkThemeData;
  }

  ThemeData _buildThemeData({required bool isLight}) {
    if (_selectedColorIndex == 0) {
      return isLight ? AppTheme.lightTheme : AppTheme.darkTheme;
    }

    final ThemePreset themePreset = isLight
        ? themes[4]
        : themes[(_selectedThemeIndex == 4 ? 0 : _selectedThemeIndex).clamp(
            0,
            themes.length - 1,
          )];
    final accent = currentColorPreset;
    final brightness = isLight ? Brightness.light : Brightness.dark;

    final Color primaryTxt = isLight
        ? const Color(0xFF241A16)
        : const Color(0xFFF5F7FA);
    final Color secondaryTxt = isLight
        ? const Color(0xFF7B8490)
        : const Color(0xFFA3AFBC);
    final Color mutedTxt = isLight
        ? const Color(0xFF7B8490)
        : const Color(0xFFA3AFBC);

    final Color accentMain = isLight ? accent.primary : accent.primaryLight;
    final Color accentLight = isLight
        ? const Color(0xFF4FC3FF)
        : const Color(0xFF3A8EDB);

    final Color scaffoldBg = themePreset.background;
    final Color surfaceColor = themePreset.surface;
    final Color cardColor = themePreset.cardBg;
    final Color borderColor = themePreset.glassBorder;
    final Color secondaryBg = isLight
        ? const Color(0xFFEAF5FF)
        : const Color(0xFF253746);
    final Color surfaceLow = isLight
        ? const Color(0xFFFFFDF9)
        : const Color(0xFF141F2B);
    final Color surfaceHigh = secondaryBg;

    final Color inputFill = secondaryBg;
    final double r = _cornerRadius;
    final double inputR = r > 12 ? 12 : r;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: scaffoldBg,
      primaryColor: accentMain,
      extensions: [
        isLight ? CnevozThemeExtension.light : CnevozThemeExtension.dark,
      ],
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: accentMain,
        onPrimary: isLight ? Colors.white : const Color(0xFF101820),
        primaryContainer: secondaryBg,
        onPrimaryContainer: accentMain,
        secondary: accentLight,
        onSecondary: Colors.white,
        secondaryContainer: secondaryBg,
        onSecondaryContainer: isLight
            ? const Color(0xFF6B4636)
            : const Color(0xFFC18A65),
        surface: surfaceColor,
        onSurface: primaryTxt,
        surfaceContainerLowest: scaffoldBg,
        surfaceContainerLow: surfaceLow,
        surfaceContainer: surfaceColor,
        surfaceContainerHigh: surfaceHigh,
        surfaceContainerHighest: isLight
            ? const Color(0xFFE8DED2)
            : const Color(0xFF34414D),
        onSurfaceVariant: secondaryTxt,
        outline: borderColor,
        outlineVariant: borderColor,
        error: const Color(0xFFF04452),
        onError: Colors.white,
        shadow: isLight ? const Color(0x0C241A16) : Colors.black,
        scrim: Colors.black,
      ),
      textTheme:
          (isLight
                  ? GoogleFonts.interTextTheme()
                  : GoogleFonts.interTextTheme(ThemeData.dark().textTheme))
              .copyWith(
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
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
                bodyLarge: GoogleFonts.inter(color: primaryTxt, fontSize: 14),
                bodyMedium: GoogleFonts.inter(
                  color: secondaryTxt,
                  fontSize: 12.5,
                ),
                bodySmall: GoogleFonts.inter(color: mutedTxt, fontSize: 11),
                labelSmall: GoogleFonts.inter(color: mutedTxt, fontSize: 10),
              ),
      appBarTheme: AppBarTheme(
        backgroundColor: surfaceColor,
        foregroundColor: primaryTxt,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 52,
        titleTextStyle: GoogleFonts.outfit(
          color: primaryTxt,
          fontSize: 18,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.2,
        ),
        iconTheme: IconThemeData(color: primaryTxt, size: 20),
        actionsIconTheme: IconThemeData(color: primaryTxt, size: 20),
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        elevation: isLight ? 1 : 0,
        shadowColor: isLight
            ? const Color(0x0C241A16)
            : Colors.black.withValues(alpha: 0.30),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(r),
          side: BorderSide(color: borderColor, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: inputFill,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        hintStyle: TextStyle(color: mutedTxt, fontSize: 13),
        labelStyle: TextStyle(color: secondaryTxt, fontSize: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(inputR),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(inputR),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(inputR),
          borderSide: BorderSide(color: accentMain, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(inputR),
          borderSide: const BorderSide(color: Color(0xFFF04452), width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(inputR),
          borderSide: const BorderSide(color: Color(0xFFF04452), width: 1.5),
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: isLight ? const Color(0xFFFFFFFF) : surfaceColor,
        selectedItemColor: accentMain,
        unselectedItemColor: mutedTxt,
        type: BottomNavigationBarType.fixed,
        elevation: 8,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isLight ? const Color(0xFFFFFFFF) : surfaceColor,
        indicatorColor: secondaryBg,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: accentMain, size: 22);
          }
          return IconThemeData(color: mutedTxt, size: 22);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return GoogleFonts.inter(
              color: accentMain,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            );
          }
          return GoogleFonts.inter(color: mutedTxt, fontSize: 11);
        }),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceColor,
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
          borderRadius: BorderRadius.circular(r + 4),
          side: BorderSide(color: borderColor),
        ),
      ),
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
          color: primaryTxt,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surfaceColor,
        modalBackgroundColor: surfaceColor,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: borderColor,
        thickness: 1,
        space: 1,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return isLight ? const Color(0xFF7B8490) : const Color(0xFFA3AFBC);
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return accentMain;
          return isLight ? const Color(0xFFE8DED2) : const Color(0xFF34414D);
        }),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return accentMain;
          return Colors.transparent;
        }),
        checkColor: WidgetStateProperty.all(Colors.white),
        side: BorderSide(
          color: isLight ? const Color(0xFF7B8490) : const Color(0xFFA3AFBC),
          width: 1.5,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return accentMain;
          return isLight ? const Color(0xFF7B8490) : const Color(0xFFA3AFBC);
        }),
      ),
      listTileTheme: ListTileThemeData(
        tileColor: Colors.transparent,
        iconColor: secondaryTxt,
        textColor: primaryTxt,
        subtitleTextStyle: GoogleFonts.inter(color: mutedTxt, fontSize: 12),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: secondaryBg,
        labelStyle: GoogleFonts.inter(color: primaryTxt, fontSize: 12),
        side: BorderSide(color: borderColor),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        selectedColor: accentMain.withValues(alpha: 0.15),
        checkmarkColor: accentMain,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isLight ? primaryTxt : secondaryBg,
        contentTextStyle: GoogleFonts.inter(
          color: isLight ? Colors.white : primaryTxt,
          fontSize: 13,
        ),
        actionTextColor: accentMain,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accentMain,
        linearTrackColor: isLight
            ? const Color(0xFFE8DED2)
            : const Color(0xFF34414D),
      ),
      iconTheme: IconThemeData(color: secondaryTxt, size: 20),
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

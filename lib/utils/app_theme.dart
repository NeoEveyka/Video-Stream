import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'constants.dart';

/// Systematic CNEVOZ Theme Tokens Extension for Flutter Theme integration
@immutable
class CnevozThemeExtension extends ThemeExtension<CnevozThemeExtension> {
  final Color primaryBackground;
  final Color cardBackground;
  final Color secondaryBackground;
  final Color primaryInteractive;
  final Color blueHighlight;
  final Color brandColor;
  final Color primaryText;
  final Color secondaryText;
  final Color dividerBorder;
  final Color errorEndCall;
  final Color onlineSuccess;

  const CnevozThemeExtension({
    required this.primaryBackground,
    required this.cardBackground,
    required this.secondaryBackground,
    required this.primaryInteractive,
    required this.blueHighlight,
    required this.brandColor,
    required this.primaryText,
    required this.secondaryText,
    required this.dividerBorder,
    required this.errorEndCall,
    required this.onlineSuccess,
  });

  static const light = CnevozThemeExtension(
    primaryBackground: Color(0xFFF8FAFC),
    cardBackground: Color(0xFFFFFFFF),
    secondaryBackground: Color(0xFFF1F5F9),
    primaryInteractive: Color(0xFF1689D5),
    blueHighlight: Color(0xFF38BDF8),
    brandColor: Color(0xFF1689D5),
    primaryText: Color(0xFF0F172A),
    secondaryText: Color(0xFF64748B),
    dividerBorder: Color(0xFFE2E8F0),
    errorEndCall: Color(0xFFF04452),
    onlineSuccess: Color(0xFF22C55E),
  );

  static const dark = CnevozThemeExtension(
    primaryBackground: Color(0xFF101820),
    cardBackground: Color(0xFF182632),
    secondaryBackground: Color(0xFF253746),
    primaryInteractive: Color(0xFF93D5FF),
    blueHighlight: Color(0xFF3A8EDB),
    brandColor: Color(0xFFC18A65),
    primaryText: Color(0xFFF5F7FA),
    secondaryText: Color(0xFFA3AFBC),
    dividerBorder: Color(0xFF34414D),
    errorEndCall: Color(0xFFF04452),
    onlineSuccess: Color(0xFF22C55E),
  );

  @override
  CnevozThemeExtension copyWith({
    Color? primaryBackground,
    Color? cardBackground,
    Color? secondaryBackground,
    Color? primaryInteractive,
    Color? blueHighlight,
    Color? brandColor,
    Color? primaryText,
    Color? secondaryText,
    Color? dividerBorder,
    Color? errorEndCall,
    Color? onlineSuccess,
  }) {
    return CnevozThemeExtension(
      primaryBackground: primaryBackground ?? this.primaryBackground,
      cardBackground: cardBackground ?? this.cardBackground,
      secondaryBackground: secondaryBackground ?? this.secondaryBackground,
      primaryInteractive: primaryInteractive ?? this.primaryInteractive,
      blueHighlight: blueHighlight ?? this.blueHighlight,
      brandColor: brandColor ?? this.brandColor,
      primaryText: primaryText ?? this.primaryText,
      secondaryText: secondaryText ?? this.secondaryText,
      dividerBorder: dividerBorder ?? this.dividerBorder,
      errorEndCall: errorEndCall ?? this.errorEndCall,
      onlineSuccess: onlineSuccess ?? this.onlineSuccess,
    );
  }

  @override
  CnevozThemeExtension lerp(
    ThemeExtension<CnevozThemeExtension>? other,
    double t,
  ) {
    if (other is! CnevozThemeExtension) return this;
    return CnevozThemeExtension(
      primaryBackground: Color.lerp(
        primaryBackground,
        other.primaryBackground,
        t,
      )!,
      cardBackground: Color.lerp(cardBackground, other.cardBackground, t)!,
      secondaryBackground: Color.lerp(
        secondaryBackground,
        other.secondaryBackground,
        t,
      )!,
      primaryInteractive: Color.lerp(
        primaryInteractive,
        other.primaryInteractive,
        t,
      )!,
      blueHighlight: Color.lerp(blueHighlight, other.blueHighlight, t)!,
      brandColor: Color.lerp(brandColor, other.brandColor, t)!,
      primaryText: Color.lerp(primaryText, other.primaryText, t)!,
      secondaryText: Color.lerp(secondaryText, other.secondaryText, t)!,
      dividerBorder: Color.lerp(dividerBorder, other.dividerBorder, t)!,
      errorEndCall: Color.lerp(errorEndCall, other.errorEndCall, t)!,
      onlineSuccess: Color.lerp(onlineSuccess, other.onlineSuccess, t)!,
    );
  }
}

class AppTheme {
  // ── Exact CNEVOZ Brand Color Palette ───────────────────────────────────────
  // Light Palette
  static const Color lightPrimaryBackground = Color(0xFFF8FAFC);
  static const Color lightCardBackground = Color(0xFFFFFFFF);
  static const Color lightSecondaryBackground = Color(0xFFF1F5F9);
  static const Color lightInteractiveBlue = Color(0xFF1689D5);
  static const Color lightBlueHighlight = Color(0xFF38BDF8);
  static const Color lightBrandBrown = Color(0xFF1689D5);
  static const Color lightPrimaryText = Color(0xFF0F172A);
  static const Color lightSecondaryText = Color(0xFF64748B);
  static const Color lightDividerBorder = Color(0xFFE2E8F0);

  // Dark Palette
  static const Color darkPrimaryBackground = Color(0xFF101820);
  static const Color darkCardBackground = Color(0xFF182632);
  static const Color darkElevatedSecondary = Color(0xFF253746);
  static const Color darkInteractiveAccent = Color(0xFF93D5FF);
  static const Color darkBlueHover = Color(0xFF3A8EDB);
  static const Color darkBrandBronze = Color(0xFFC18A65);
  static const Color darkPrimaryText = Color(0xFFF5F7FA);
  static const Color darkSecondaryText = Color(0xFFA3AFBC);
  static const Color darkDividerBorder = Color(0xFF34414D);

  // Shared Status Colors
  static const Color errorAndEndCall = Color(0xFFF04452);
  static const Color onlineAndSuccess = Color(0xFF22C55E);

  static ThemeData get lightTheme {
    final double r = AppConstants.borderRadius;
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: lightPrimaryBackground,
      primaryColor: lightInteractiveBlue,
      extensions: const [CnevozThemeExtension.light],
      colorScheme: const ColorScheme.light(
        primary: lightInteractiveBlue,
        onPrimary: Colors.white,
        primaryContainer: lightSecondaryBackground,
        onPrimaryContainer: lightInteractiveBlue,
        secondary: lightBlueHighlight,
        onSecondary: Colors.white,
        secondaryContainer: lightSecondaryBackground,
        onSecondaryContainer: lightBrandBrown,
        surface: lightCardBackground,
        onSurface: lightPrimaryText,
        surfaceContainerLowest: lightPrimaryBackground,
        surfaceContainerLow: Color(0xFFF8FAFC),
        surfaceContainer: lightCardBackground,
        surfaceContainerHigh: lightSecondaryBackground,
        surfaceContainerHighest: lightDividerBorder,
        outline: lightDividerBorder,
        outlineVariant: lightDividerBorder,
        error: errorAndEndCall,
        onError: Colors.white,
        shadow: Color(0x0C0F172A),
      ),
      textTheme: GoogleFonts.interTextTheme(ThemeData.light().textTheme)
          .copyWith(
            displayLarge: GoogleFonts.outfit(
              color: lightPrimaryText,
              fontWeight: FontWeight.bold,
              fontSize: 26,
            ),
            titleLarge: GoogleFonts.outfit(
              color: lightPrimaryText,
              fontWeight: FontWeight.w600,
              fontSize: 18,
            ),
            titleMedium: GoogleFonts.inter(
              color: lightPrimaryText,
              fontWeight: FontWeight.w600,
              fontSize: 15,
            ),
            bodyLarge: GoogleFonts.inter(color: lightPrimaryText, fontSize: 14),
            bodyMedium: GoogleFonts.inter(
              color: lightSecondaryText,
              fontSize: 12.5,
            ),
            bodySmall: GoogleFonts.inter(
              color: lightSecondaryText,
              fontSize: 11,
            ),
          ),
      appBarTheme: AppBarTheme(
        backgroundColor: lightCardBackground,
        foregroundColor: lightPrimaryText,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 52,
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
        ),
        titleTextStyle: GoogleFonts.outfit(
          color: lightPrimaryText,
          fontSize: 18,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.2,
        ),
        iconTheme: const IconThemeData(color: lightPrimaryText, size: 20),
        actionsIconTheme: const IconThemeData(
          color: lightPrimaryText,
          size: 20,
        ),
      ),
      cardTheme: CardThemeData(
        color: lightCardBackground,
        elevation: 1,
        shadowColor: const Color(0x0C241A16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(r),
          side: const BorderSide(color: lightDividerBorder, width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: lightCardBackground,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: lightDividerBorder, width: 1),
        ),
        titleTextStyle: GoogleFonts.outfit(
          color: lightPrimaryText,
          fontWeight: FontWeight.bold,
          fontSize: 18,
        ),
        contentTextStyle: GoogleFonts.inter(
          color: lightSecondaryText,
          fontSize: 13.5,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: lightCardBackground,
        modalBackgroundColor: lightCardBackground,
        elevation: 12,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: lightSecondaryBackground,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        hintStyle: const TextStyle(color: lightSecondaryText, fontSize: 13),
        labelStyle: const TextStyle(color: lightSecondaryText, fontSize: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: lightDividerBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: lightDividerBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: lightInteractiveBlue, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: errorAndEndCall, width: 1.2),
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: lightCardBackground,
        selectedItemColor: lightInteractiveBlue,
        unselectedItemColor: lightSecondaryText,
        type: BottomNavigationBarType.fixed,
        elevation: 8,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: lightCardBackground,
        indicatorColor: lightSecondaryBackground,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: lightInteractiveBlue, size: 22);
          }
          return const IconThemeData(color: lightSecondaryText, size: 22);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return GoogleFonts.inter(
              color: lightInteractiveBlue,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            );
          }
          return GoogleFonts.inter(color: lightSecondaryText, fontSize: 11);
        }),
      ),
      dividerTheme: const DividerThemeData(
        color: lightDividerBorder,
        thickness: 1,
        space: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: lightSecondaryBackground,
        labelStyle: GoogleFonts.inter(color: lightPrimaryText, fontSize: 12),
        side: const BorderSide(color: lightDividerBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        selectedColor: lightInteractiveBlue.withValues(alpha: 0.15),
        checkmarkColor: lightInteractiveBlue,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: lightPrimaryText,
        contentTextStyle: GoogleFonts.inter(color: Colors.white, fontSize: 13),
        actionTextColor: lightInteractiveBlue,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.all(
          lightInteractiveBlue.withValues(alpha: 0.35),
        ),
        radius: const Radius.circular(8),
        thickness: WidgetStateProperty.all(3),
      ),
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

  static ThemeData get darkTheme {
    final double r = AppConstants.borderRadius;
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: darkPrimaryBackground,
      primaryColor: darkInteractiveAccent,
      extensions: const [CnevozThemeExtension.dark],
      colorScheme: const ColorScheme.dark(
        primary: darkInteractiveAccent,
        onPrimary: darkPrimaryBackground,
        primaryContainer: darkElevatedSecondary,
        onPrimaryContainer: darkInteractiveAccent,
        secondary: darkBlueHover,
        onSecondary: Colors.white,
        secondaryContainer: darkElevatedSecondary,
        onSecondaryContainer: darkBrandBronze,
        surface: darkCardBackground,
        onSurface: darkPrimaryText,
        surfaceContainerLowest: darkPrimaryBackground,
        surfaceContainerLow: Color(0xFF141F2B),
        surfaceContainer: darkCardBackground,
        surfaceContainerHigh: darkElevatedSecondary,
        surfaceContainerHighest: darkDividerBorder,
        outline: darkDividerBorder,
        outlineVariant: darkDividerBorder,
        error: errorAndEndCall,
        onError: Colors.white,
        shadow: Color(0x66000000),
      ),
      textTheme: GoogleFonts.interTextTheme(ThemeData.dark().textTheme)
          .copyWith(
            displayLarge: GoogleFonts.outfit(
              color: darkPrimaryText,
              fontWeight: FontWeight.bold,
              fontSize: 26,
            ),
            titleLarge: GoogleFonts.outfit(
              color: darkPrimaryText,
              fontWeight: FontWeight.w600,
              fontSize: 18,
            ),
            titleMedium: GoogleFonts.inter(
              color: darkPrimaryText,
              fontWeight: FontWeight.w600,
              fontSize: 15,
            ),
            bodyLarge: GoogleFonts.inter(color: darkPrimaryText, fontSize: 14),
            bodyMedium: GoogleFonts.inter(
              color: darkSecondaryText,
              fontSize: 12.5,
            ),
            bodySmall: GoogleFonts.inter(
              color: darkSecondaryText,
              fontSize: 11,
            ),
          ),
      appBarTheme: AppBarTheme(
        backgroundColor: darkCardBackground,
        foregroundColor: darkPrimaryText,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 52,
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        ),
        titleTextStyle: GoogleFonts.outfit(
          color: darkPrimaryText,
          fontSize: 18,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.2,
        ),
        iconTheme: const IconThemeData(color: darkPrimaryText, size: 20),
        actionsIconTheme: const IconThemeData(color: darkPrimaryText, size: 20),
      ),
      cardTheme: CardThemeData(
        color: darkCardBackground,
        elevation: 0,
        shadowColor: const Color(0x40000000),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(r),
          side: const BorderSide(color: darkDividerBorder, width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: darkCardBackground,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: darkDividerBorder, width: 1),
        ),
        titleTextStyle: GoogleFonts.outfit(
          color: darkPrimaryText,
          fontWeight: FontWeight.bold,
          fontSize: 18,
        ),
        contentTextStyle: GoogleFonts.inter(
          color: darkSecondaryText,
          fontSize: 13.5,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: darkCardBackground,
        modalBackgroundColor: darkCardBackground,
        elevation: 12,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: darkElevatedSecondary,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        hintStyle: const TextStyle(color: darkSecondaryText, fontSize: 13),
        labelStyle: const TextStyle(color: darkSecondaryText, fontSize: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: darkDividerBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: darkDividerBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: darkInteractiveAccent,
            width: 1.5,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: errorAndEndCall, width: 1.2),
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: darkCardBackground,
        selectedItemColor: darkInteractiveAccent,
        unselectedItemColor: darkSecondaryText,
        type: BottomNavigationBarType.fixed,
        elevation: 8,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: darkCardBackground,
        indicatorColor: darkElevatedSecondary,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: darkInteractiveAccent, size: 22);
          }
          return const IconThemeData(color: darkSecondaryText, size: 22);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return GoogleFonts.inter(
              color: darkInteractiveAccent,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            );
          }
          return GoogleFonts.inter(color: darkSecondaryText, fontSize: 11);
        }),
      ),
      dividerTheme: const DividerThemeData(
        color: darkDividerBorder,
        thickness: 1,
        space: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: darkElevatedSecondary,
        labelStyle: GoogleFonts.inter(color: darkPrimaryText, fontSize: 12),
        side: const BorderSide(color: darkDividerBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        selectedColor: darkInteractiveAccent.withValues(alpha: 0.20),
        checkmarkColor: darkInteractiveAccent,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: darkElevatedSecondary,
        contentTextStyle: GoogleFonts.inter(
          color: darkPrimaryText,
          fontSize: 13,
        ),
        actionTextColor: darkInteractiveAccent,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.all(
          darkInteractiveAccent.withValues(alpha: 0.35),
        ),
        radius: const Radius.circular(8),
        thickness: WidgetStateProperty.all(3),
      ),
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

/// Spring-curve slide+fade page transition — native, snappy feel
class AppPageTransitionsBuilder extends PageTransitionsBuilder {
  const AppPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final slideIn =
        Tween<Offset>(begin: const Offset(0.06, 0.0), end: Offset.zero).animate(
          CurvedAnimation(
            parent: animation,
            curve: Curves.fastEaseInToSlowEaseOut,
            reverseCurve: Curves.fastOutSlowIn,
          ),
        );

    final fadeIn = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: animation,
        curve: const Interval(0.0, 0.72, curve: Curves.easeOut),
      ),
    );

    final scaleOut = Tween<double>(begin: 1.0, end: 0.96).animate(
      CurvedAnimation(
        parent: secondaryAnimation,
        curve: Curves.fastEaseInToSlowEaseOut,
      ),
    );

    final fadeOut = Tween<double>(begin: 1.0, end: 0.68).animate(
      CurvedAnimation(parent: secondaryAnimation, curve: Curves.easeOut),
    );

    return ScaleTransition(
      scale: scaleOut,
      child: FadeTransition(
        opacity: fadeOut,
        child: SlideTransition(
          position: slideIn,
          child: FadeTransition(opacity: fadeIn, child: child),
        ),
      ),
    );
  }
}

// Backward compat alias
typedef SmoothPageTransitionsBuilder = AppPageTransitionsBuilder;

import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class NexTheme {
  // Paleta mploya.ai (nov 2026): azul #1F5ED9, celeste #65CDF3, turquesa #52D0B3.
  // Los nombres viejos se conservan: brandOrange hoy es el turquesa de acento.
  static const Color brandAccent = Color(0xFF1F5ED9);
  static const Color brandAccentDark = Color(0xFF3D84EA);
  static const Color accentLight = Color(0xFFE5F5FD);
  static const Color accentDark = Color(0xFF0A46B9);
  static const Color brandAccentSoft = Color(0xFFDDEBFB);
  static const Color brandOrange = Color(0xFF52D0B3);
  static const Color brandOrangeSoft = Color(0xFFE3F7F2);
  static const Color brandMint = Color(0xFF52D0B3);
  static const Color brandSky = Color(0xFF65CDF3);
  static const Color shellDark = Color(0xFF0D1A32);
  static const Color shellDarkSoft = Color(0xFF152235);
  static const Color shellStrokeDark = Color(0xFF232E3F);
  static const Color shellBg = Color(0xFFF5F6FA);
  static const Color shellBgSoft = Color(0xFFF5F7FA);
  static const Color shellCard = Color(0xFFFFFFFF);
  static const Color shellStroke = Color(0xFFE4E8EE);

  static const Color premiumStart = Color(0xFF1F5ED9);
  static const Color premiumEnd = Color(0xFF65CDF3);
  static const Color premiumGold = Color(0xFFF4A437);
  static const Color premiumGoldSoft = Color(0xFFFEF3C7);
  static const Color premiumGoldBright = Color(0xFF1F5ED9);

  static const Color openToWork = Color(0xFF1F5ED9);
  static const Color hiring = Color(0xFF009D82);
  static const Color danger = Color(0xFFDF202E);
  static const Color success = Color(0xFF29AC68);
  static const Color info = Color(0xFF3D84EA);

  static const Color aiAccent = Color(0xFF1F5ED9);
  static const Color aiAccentLight = Color(0xFF65CDF3);

  static const Color lightBg = shellBg;
  static const Color lightCard = shellCard;
  static const Color lightText = Color(0xFF0E1A3D);
  static const Color lightSecondary = Color(0xFF4A5468);
  static const Color lightTertiary = Color(0xFF8792A2);
  static const Color lightDivider = shellStroke;
  static const Color lightNavBar = Color(0xF2F5F6FA); // fondo cálido mploya.ai
  static const Color lightSurface = Color(0xFFFFFFFF);

  static const Color darkBg = Color(0xFF040D1C);
  static const Color darkCard = Color(0xFF0A1628);
  static const Color darkText = Color(0xFFF5F7FF);
  static const Color darkSecondary = Color(0xFFA0B0C1);
  static const Color darkTertiary = Color(0xFF657383);
  static const Color darkDivider = Color(0xFF232E3F);
  static const Color darkNavBar = Color(0xF50A1628);
  static const Color darkSurface = Color(0xFF0A1628);

  static const double spaceXXS = 2;
  static const double spaceXS = 4;
  static const double spaceSM = 8;
  static const double spaceMD = 12;
  static const double spaceLG = 16;
  static const double spaceXL = 24;
  static const double spaceXXL = 32;
  static const double spaceHuge = 48;

  static const double radiusSM = 10;
  static const double radiusMD = 14;
  static const double radiusLG = 18;
  static const double radiusXL = 24;
  static const double radiusXXL = 32;
  static const double radiusPill = 999;

  static List<BoxShadow> get cardShadowLight => [
        BoxShadow(
          color: const Color(0xFF0F172A).withValues(alpha: 0.04),
          blurRadius: 3,
          offset: const Offset(0, 1),
        ),
      ];

  static List<BoxShadow> get cardShadowDark => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.34),
          blurRadius: 28,
          offset: const Offset(0, 14),
        ),
      ];

  static List<BoxShadow> get accentGlow => [
        BoxShadow(
          color: brandAccent.withValues(alpha: 0.25),
          blurRadius: 20,
          offset: const Offset(0, 4),
        ),
      ];

  static List<BoxShadow> get goldGlow => [
        BoxShadow(
          color: premiumGold.withValues(alpha: 0.30),
          blurRadius: 24,
          offset: const Offset(0, 6),
        ),
        BoxShadow(
          color: premiumGold.withValues(alpha: 0.10),
          blurRadius: 60,
          spreadRadius: 5,
        ),
      ];

  static LinearGradient get brandGradient => const LinearGradient(
        colors: [Color(0xFF1F5ED9), Color(0xFF1F5ED9)], // plano (25/11/2026)
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  static LinearGradient get accentGradient => const LinearGradient(
        colors: [Color(0xFF52D0B3), Color(0xFF009D82)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  static LinearGradient get shellGradient => const LinearGradient(
        colors: [Color(0xFFF5F7FA), Color(0xFFF5F7FA)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      );

  static BoxDecoration gradientButtonDecoration({
    double borderRadius = radiusPill,
    List<BoxShadow>? shadows,
  }) {
    return BoxDecoration(
      gradient: brandGradient,
      borderRadius: BorderRadius.circular(borderRadius),
      boxShadow: shadows ??
          [
            BoxShadow(
              color: brandAccent.withValues(alpha: 0.35),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
    );
  }

  static BoxDecoration glassDecoration({
    Color? color,
    double opacity = 0.7,
    double borderRadius = radiusLG,
    double borderOpacity = 0.05,
  }) {
    return BoxDecoration(
      color: (color ?? Colors.white).withValues(alpha: opacity),
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(
        color: Colors.white.withValues(alpha: borderOpacity),
        width: 0.5,
      ),
    );
  }

  static BoxDecoration darkGlassDecoration({
    double borderRadius = radiusLG,
    double opacity = 0.12,
  }) {
    return BoxDecoration(
      color: Colors.white.withValues(alpha: opacity),
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.08),
        width: 0.5,
      ),
    );
  }

  static Widget glassContainer({
    required Widget child,
    double sigmaX = 20,
    double sigmaY = 20,
    Color? color,
    double opacity = 0.7,
    double borderRadius = radiusLG,
    EdgeInsetsGeometry? padding,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: sigmaX, sigmaY: sigmaY),
        child: Container(
          padding: padding,
          decoration: glassDecoration(
            color: color,
            opacity: opacity,
            borderRadius: borderRadius,
          ),
          child: child,
        ),
      ),
    );
  }

  /// Tema Material para los widgets Material (Scaffold, TextField, etc.) que
  /// viven dentro del CupertinoApp: sin esto usan Roboto y el violeta por
  /// defecto de Material 3.
  static ThemeData materialTheme({required bool dark}) => ThemeData(
        useMaterial3: true,
        fontFamily: 'Plus Jakarta Sans',
        brightness: dark ? Brightness.dark : Brightness.light,
        colorScheme: ColorScheme.fromSeed(
          seedColor: brandAccent,
          brightness: dark ? Brightness.dark : Brightness.light,
          primary: dark ? brandAccentDark : brandAccent,
          secondary: brandMint,
          error: danger,
        ),
        scaffoldBackgroundColor: dark ? darkBg : lightBg,
      );

  static CupertinoThemeData get lightTheme => const CupertinoThemeData(
        brightness: Brightness.light,
        primaryColor: brandAccent,
        primaryContrastingColor: Colors.white,
        scaffoldBackgroundColor: lightBg,
        barBackgroundColor: lightNavBar,
        textTheme: CupertinoTextThemeData(
          primaryColor: brandAccent,
          textStyle: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 16,
            color: lightText,
            letterSpacing: -0.2,
          ),
          navTitleTextStyle: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: lightText,
            letterSpacing: -0.3,
          ),
          navLargeTitleTextStyle: TextStyle(
            fontFamily: 'Titulos',
            fontSize: 31,
            fontWeight: FontWeight.w400,
            color: lightText,
            letterSpacing: -0.8,
          ),
        ),
      );

  static CupertinoThemeData get darkTheme => const CupertinoThemeData(
        brightness: Brightness.dark,
        primaryColor: brandAccentDark,
        primaryContrastingColor: Colors.black,
        scaffoldBackgroundColor: darkBg,
        barBackgroundColor: darkNavBar,
        textTheme: CupertinoTextThemeData(
          primaryColor: brandAccentDark,
          textStyle: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 16,
            color: darkText,
            letterSpacing: -0.2,
          ),
          navTitleTextStyle: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: darkText,
            letterSpacing: -0.3,
          ),
          navLargeTitleTextStyle: TextStyle(
            fontFamily: 'Titulos',
            fontSize: 31,
            fontWeight: FontWeight.w400,
            color: darkText,
            letterSpacing: -0.8,
          ),
        ),
      );
}

typedef MployaTheme = NexTheme;

extension NexContext on BuildContext {
  bool get isDark => CupertinoTheme.brightnessOf(this) == Brightness.dark;

  Color get cardColor => isDark ? NexTheme.darkCard : NexTheme.lightCard;

  Color get bgColor => isDark ? NexTheme.darkBg : NexTheme.lightBg;

  Color get surfaceColor =>
      isDark ? NexTheme.darkSurface : NexTheme.lightSurface;

  Color get textPrimary => isDark ? NexTheme.darkText : NexTheme.lightText;

  Color get textSecondary =>
      isDark ? NexTheme.darkSecondary : NexTheme.lightSecondary;

  Color get textTertiary =>
      isDark ? NexTheme.darkTertiary : NexTheme.lightTertiary;

  Color get dividerColor =>
      isDark ? NexTheme.darkDivider : NexTheme.lightDivider;

  Color get brandAccent =>
      isDark ? NexTheme.brandAccentDark : NexTheme.brandAccent;

  Color get primaryAccent => brandAccent;

  Color get shellBorder =>
      isDark ? NexTheme.shellStrokeDark : NexTheme.shellStroke;

  Color get shellSidebar =>
      isDark ? NexTheme.shellDark : const Color(0xFFFFFFFF);

  Color get shellSidebarSecondary =>
      isDark ? NexTheme.shellDarkSoft : const Color(0xFFF9FAFD);

  Color get glassColor => isDark
      ? Colors.white.withValues(alpha: 0.08)
      : Colors.white.withValues(alpha: 0.78);

  Color get glassBorder => isDark
      ? Colors.white.withValues(alpha: 0.08)
      : const Color(0xFFFFFFFF).withValues(alpha: 0.75);

  LinearGradient get primaryGradient => NexTheme.brandGradient;

  LinearGradient get shellGradient => isDark
      ? const LinearGradient(
          colors: [Color(0xFF040D1C), Color(0xFF0A1628)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        )
      : NexTheme.shellGradient;

  List<BoxShadow> get cardShadow =>
      isDark ? NexTheme.cardShadowDark : NexTheme.cardShadowLight;
}

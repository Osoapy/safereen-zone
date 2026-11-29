import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Paleta de fantasia sombria: noite roxa, pergaminho e ouro.
abstract final class RpgColors {
  static const night = Color(0xFF0F0A18);
  static const abyss = Color(0xFF1A1128);
  static const plum = Color(0xFF2C1A45);
  static const royal = Color(0xFF4A2C73);
  static const amethyst = Color(0xFF8E6BC4);
  static const gold = Color(0xFFD9B45B);
  static const goldDeep = Color(0xFFA8832F);
  static const parchment = Color(0xFFEFE2C4);
  static const parchmentDim = Color(0xFFC9B892);
  static const ink = Color(0xFF2A1E12);
  static const blood = Color(0xFFB2433A);

  static const backgroundGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [abyss, night, Color(0xFF140C20)],
  );

  static const goldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFF2D58A), gold, goldDeep],
  );
}

abstract final class RpgText {
  static TextStyle display({double size = 30, Color color = RpgColors.gold}) =>
      GoogleFonts.cinzelDecorative(
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: color,
        letterSpacing: .6,
        height: 1.15,
      );

  static TextStyle title({
    double size = 20,
    Color color = RpgColors.parchment,
  }) => GoogleFonts.cinzel(
    fontSize: size,
    fontWeight: FontWeight.w700,
    color: color,
    letterSpacing: .4,
  );

  static TextStyle body({
    double size = 16,
    Color color = RpgColors.parchment,
    FontStyle? style,
  }) => GoogleFonts.ebGaramond(
    fontSize: size,
    color: color,
    height: 1.4,
    fontStyle: style,
  );
}

/// Tema do módulo (envolve as telas de RPG).
ThemeData rpgThemeData(BuildContext context) {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: RpgColors.royal,
      brightness: Brightness.dark,
      primary: RpgColors.gold,
      onPrimary: RpgColors.ink,
      secondary: RpgColors.amethyst,
      surface: RpgColors.abyss,
      onSurface: RpgColors.parchment,
      error: RpgColors.blood,
    ),
  );
  return base.copyWith(
    scaffoldBackgroundColor: RpgColors.night,
    textTheme: GoogleFonts.ebGaramondTextTheme(
      base.textTheme,
    ).apply(bodyColor: RpgColors.parchment, displayColor: RpgColors.parchment),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: RpgColors.gold,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: RpgText.title(size: 20, color: RpgColors.gold),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: RpgColors.plum.withValues(alpha: .55),
      labelStyle: RpgText.body(color: RpgColors.parchmentDim),
      hintStyle: RpgText.body(
        color: RpgColors.parchmentDim.withValues(alpha: .7),
      ),
      prefixIconColor: RpgColors.gold,
      suffixIconColor: RpgColors.parchmentDim,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: RpgColors.gold.withValues(alpha: .25)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: RpgColors.gold.withValues(alpha: .25)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: RpgColors.gold, width: 1.4),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: RpgColors.gold,
      foregroundColor: RpgColors.ink,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: RpgColors.gold,
        foregroundColor: RpgColors.ink,
        textStyle: RpgText.title(size: 15, color: RpgColors.ink),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: RpgColors.gold,
        side: BorderSide(color: RpgColors.gold.withValues(alpha: .6)),
        textStyle: RpgText.title(size: 14),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: RpgColors.parchmentDim),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: RpgColors.abyss,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: RpgColors.gold.withValues(alpha: .35)),
      ),
      titleTextStyle: RpgText.title(size: 20, color: RpgColors.gold),
      contentTextStyle: RpgText.body(),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: RpgColors.abyss,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: RpgColors.plum,
      contentTextStyle: RpgText.body(),
      behavior: SnackBarBehavior.floating,
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: RpgColors.gold,
      inactiveTrackColor: RpgColors.plum,
      thumbColor: RpgColors.gold,
      trackHeight: 4,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: RpgColors.abyss,
      textStyle: RpgText.body(),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: RpgColors.gold.withValues(alpha: .3)),
      ),
    ),
  );
}

/// Transição suave (fade + leve subida) entre as telas do módulo.
class RpgRoute<T> extends PageRouteBuilder<T> {
  RpgRoute(Widget page)
    : super(
        transitionDuration: const Duration(milliseconds: 420),
        reverseTransitionDuration: const Duration(milliseconds: 320),
        pageBuilder: (context, _, _) =>
            Theme(data: rpgThemeData(context), child: page),
        transitionsBuilder: (_, animation, _, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, .04),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      );
}

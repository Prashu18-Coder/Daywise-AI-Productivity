import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// White and red, with deep blue for navigation and headline cards.
class Pal {
  static const bg = Color(0xFFFFF8F8),
      bg2 = Color(0xFFFFFFFF),
      card = Color(0xFFFFFFFF),
      elev = Color(0xFFFFF0F1),
      accent = Color(0xFFD7263D), // red
      accent2 = Color(0xFFA8172B),
      blue = Color(0xFF0B2E83), // thick blue
      text = Color(0xFF17203A),
      text2 = Color(0xFF626B80),
      border = Color(0xFFF1D6DA),
      success = Color(0xFF15803D),
      warn = Color(0xFFB45309),
      danger = Color(0xFF9F1239),
      onAccent = Color(0xFFFFFFFF);
}

/// Sizes under 12 are nudged up so small labels stay readable on phones.
TextStyle appFont(double size, {FontWeight w = FontWeight.w600, Color? color}) =>
    GoogleFonts.poppins(fontSize: size < 12 ? size + 1.5 : size, fontWeight: w, color: color);

/// Poppins is the only font family; every component inherits this text theme.
ThemeData buildTheme([Brightness? _]) {
  const scheme = ColorScheme(
    brightness: Brightness.light,
    primary: Pal.accent,
    onPrimary: Pal.onAccent,
    secondary: Pal.blue,
    onSecondary: Pal.onAccent,
    error: Pal.danger,
    onError: Pal.onAccent,
    surface: Pal.card,
    onSurface: Pal.text,
    onSurfaceVariant: Pal.text2,
    outline: Pal.border,
    surfaceContainerHighest: Pal.elev,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, scaffoldBackgroundColor: Pal.bg);
  final tt = GoogleFonts.poppinsTextTheme(base.textTheme)
      .apply(bodyColor: Pal.text, displayColor: Pal.text);
  OutlineInputBorder ob(Color c) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c));
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  return base.copyWith(
    textTheme: tt,
    primaryTextTheme: tt,
    appBarTheme: AppBarTheme(
        backgroundColor: Pal.blue,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: appFont(18, color: Colors.white)),
    cardTheme: CardThemeData(
      color: Pal.card.withValues(alpha: .85),
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Pal.border)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Pal.blue,
      indicatorColor: Pal.accent,
      iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? Colors.white : Colors.white70)),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => appFont(9,
          w: FontWeight.w600, color: s.contains(WidgetState.selected) ? Colors.white : Colors.white70)),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Pal.blue,
      indicatorColor: Pal.accent,
      selectedIconTheme: const IconThemeData(color: Colors.white),
      unselectedIconTheme: const IconThemeData(color: Colors.white70),
      selectedLabelTextStyle: appFont(10, color: Colors.white),
      unselectedLabelTextStyle: appFont(10, color: Colors.white70),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Pal.elev,
      border: ob(Pal.border),
      enabledBorder: ob(Pal.border),
      focusedBorder: ob(Pal.accent),
      labelStyle: appFont(12, w: FontWeight.w500, color: Pal.text2),
      hintStyle: appFont(12, w: FontWeight.w400, color: Pal.text2),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
          backgroundColor: Pal.accent,
          foregroundColor: Pal.onAccent,
          textStyle: appFont(12, w: FontWeight.w700),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: shape),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
          foregroundColor: Pal.accent,
          side: const BorderSide(color: Pal.accent),
          textStyle: appFont(12, w: FontWeight.w700),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: shape),
    ),
    textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: Pal.accent, textStyle: appFont(11, w: FontWeight.w600))),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: Pal.accent,
        foregroundColor: Pal.onAccent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
    chipTheme: ChipThemeData(
      backgroundColor: Pal.elev,
      selectedColor: Pal.accent.withValues(alpha: .2),
      side: const BorderSide(color: Pal.border),
      labelStyle: appFont(11, w: FontWeight.w500),
      checkmarkColor: Pal.accent,
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Pal.accent : null),
      checkColor: const WidgetStatePropertyAll(Pal.onAccent),
      side: const BorderSide(color: Pal.text2, width: 1.5),
    ),
    dialogTheme: DialogThemeData(backgroundColor: Pal.card, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Pal.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20)))),
    snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating, backgroundColor: Pal.blue, contentTextStyle: appFont(12, w: FontWeight.w500, color: Colors.white)),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Pal.accent, linearTrackColor: Pal.border, circularTrackColor: Pal.border),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Pal.onAccent : Pal.text2),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Pal.accent : Pal.elev),
      trackOutlineColor: const WidgetStatePropertyAll(Pal.border),
    ),
    sliderTheme: const SliderThemeData(activeTrackColor: Pal.accent, thumbColor: Pal.accent, inactiveTrackColor: Pal.border),
    dividerTheme: const DividerThemeData(color: Pal.border),
  );
}

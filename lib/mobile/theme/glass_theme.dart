import 'package:flutter/material.dart';

/// 液态玻璃设计 token。
class GlassPalette {
  const GlassPalette._();

  static const Color bgTop = Color(0xFFF7F8FA);
  static const Color bgMid = Color(0xFFFFFFFF);
  static const Color bgBottom = Color(0xFFF0F2F5);

  static const Color accent = Color(0xFF2BB8FF);
  static const Color accentDeep = Color(0xFF1A9FE8);
  static const Color violet = Color(0xFF7B5CFF);
  static const Color pink = Color(0xFFFF7AB6);
  static const Color mint = Color(0xFF5BF0C2);
  static const Color amber = Color(0xFFFFC466);

  static const Color ink = Color(0xFF1A1D21);
  static const Color inkSoft = Color(0xB31A1D21);
  static const Color inkFaint = Color(0x731A1D21);

  static const Color glassFill = Color(0x0F000000);
  static const Color glassFillStrong = Color(0x1A000000);
  static const Color glassBorder = Color(0x14000000);
  static const Color glassBorderSoft = Color(0x0A000000);

  static const double radiusSm = 14;
  static const double radiusMd = 20;
  static const double radiusLg = 28;
  static const double radiusXl = 36;

  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, accentDeep, violet],
  );

  static const LinearGradient warmGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [amber, pink],
  );
}

class GlassTheme {
  const GlassTheme._();

  static ThemeData get dark {
    const scheme = ColorScheme.light(
      primary: GlassPalette.accentDeep,
      onPrimary: Colors.white,
      secondary: GlassPalette.violet,
      onSecondary: Colors.white,
      tertiary: GlassPalette.pink,
      surface: Colors.white,
      onSurface: GlassPalette.ink,
      error: Color(0xFFFF6B7A),
      onError: Colors.white,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.white,
      canvasColor: Colors.white,
      splashFactory: InkSparkle.splashFactory,
    );

    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: GlassPalette.ink,
        displayColor: GlassPalette.ink,
      ),
      iconTheme: const IconThemeData(color: GlassPalette.inkSoft),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        foregroundColor: GlassPalette.ink,
      ),
      dividerTheme: const DividerThemeData(
        color: GlassPalette.glassBorderSoft,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF333333),
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(GlassPalette.radiusSm),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: GlassPalette.accentDeep,
        inactiveTrackColor: Colors.black.withValues(alpha: 0.12),
        thumbColor: GlassPalette.accentDeep,
        overlayColor: GlassPalette.accentDeep.withValues(alpha: 0.12),
        trackHeight: 3,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: GlassPalette.accent,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.black.withValues(alpha: 0.04),
        hintStyle: const TextStyle(color: GlassPalette.inkFaint),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(GlassPalette.radiusMd),
          borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.12)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(GlassPalette.radiusMd),
          borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.12)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(GlassPalette.radiusMd),
          borderSide: const BorderSide(color: GlassPalette.accent, width: 1.4),
        ),
      ),
    );
  }

  static ThemeData get light {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.light(
        primary: GlassPalette.accentDeep,
        secondary: GlassPalette.violet,
        surface: Colors.white,
        onSurface: const Color(0xFF152033),
      ),
      scaffoldBackgroundColor: Colors.white,
      canvasColor: Colors.white,
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: GlassPalette.ink,
        displayColor: GlassPalette.ink,
      ),
      iconTheme: const IconThemeData(color: GlassPalette.inkSoft),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: GlassPalette.ink,
        elevation: 0,
      ),
    );
  }
}

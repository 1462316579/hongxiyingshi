import 'package:flutter/material.dart';

/// 液态玻璃设计 token。
class GlassPalette {
  const GlassPalette._();

  static const Color bgTop = Color(0xFF050812);
  static const Color bgMid = Color(0xFF0A1024);
  static const Color bgBottom = Color(0xFF130D22);

  static const Color accent = Color(0xFF5EE7FF);
  static const Color accentDeep = Color(0xFF2BB8FF);
  static const Color violet = Color(0xFF9B7BFF);
  static const Color pink = Color(0xFFFF7AB6);
  static const Color mint = Color(0xFF5BF0C2);
  static const Color amber = Color(0xFFFFC466);

  static const Color ink = Color(0xFFF5F8FF);
  static const Color inkSoft = Color(0xB8F5F8FF);
  static const Color inkFaint = Color(0x70F5F8FF);

  static const Color glassFill = Color(0x1AFFFFFF);
  static const Color glassFillStrong = Color(0x2BFFFFFF);
  static const Color glassBorder = Color(0x33FFFFFF);
  static const Color glassBorderSoft = Color(0x1FFFFFFF);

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
    const scheme = ColorScheme.dark(
      primary: GlassPalette.accent,
      onPrimary: Color(0xFF00131A),
      secondary: GlassPalette.violet,
      onSecondary: Color(0xFF0B0320),
      tertiary: GlassPalette.pink,
      surface: Color(0xFF0B1224),
      onSurface: GlassPalette.ink,
      error: Color(0xFFFF6B7A),
      onError: Color(0xFF2A0208),
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: Colors.transparent,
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
        backgroundColor: const Color(0xFF111A30),
        contentTextStyle: const TextStyle(color: GlassPalette.ink),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(GlassPalette.radiusSm),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: GlassPalette.accent,
        inactiveTrackColor: Colors.white.withValues(alpha: 0.18),
        thumbColor: Colors.white,
        overlayColor: GlassPalette.accent.withValues(alpha: 0.18),
        trackHeight: 3,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: GlassPalette.accent,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.08),
        hintStyle: const TextStyle(color: GlassPalette.inkFaint),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(GlassPalette.radiusMd),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(GlassPalette.radiusMd),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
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
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: Colors.transparent,
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: const Color(0xFF152033),
        displayColor: const Color(0xFF152033),
      ),
      iconTheme: const IconThemeData(color: Color(0xFF40516B)),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: Color(0xFF152033),
        elevation: 0,
      ),
    );
  }
}

import 'package:flutter/material.dart';

/// 移动端日间模式设计 token（清爽卡片风）。
class GlassPalette {
  const GlassPalette._();

  static const Color bgTop = Color(0xFFF6F7FB);
  static const Color bgMid = Color(0xFFF8F9FC);
  static const Color bgBottom = Color(0xFFF1F3F8);

  static const Color accent = Color(0xFF3B82F6);
  static const Color accentDeep = Color(0xFF2563EB);
  static const Color violet = Color(0xFF7C6CFF);
  static const Color pink = Color(0xFFFF7A9E);
  static const Color mint = Color(0xFF34D399);
  static const Color amber = Color(0xFFFFB84D);

  static const Color ink = Color(0xFF1F2430);
  static const Color inkSoft = Color(0xA61F2430);
  static const Color inkFaint = Color(0x661F2430);

  static const Color glassFill = Color(0xFFFFFFFF);
  static const Color glassFillStrong = Color(0xFFF9FAFC);
  static const Color glassBorder = Color(0x140F172A);
  static const Color glassBorderSoft = Color(0x0D0F172A);

  static const double radiusSm = 14;
  static const double radiusMd = 20;
  static const double radiusLg = 28;
  static const double radiusXl = 36;

  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF4F8BFF), accentDeep],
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
      cardColor: Colors.white,
      dividerTheme: const DividerThemeData(
        color: GlassPalette.glassBorderSoft,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF1F2430),
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(GlassPalette.radiusSm),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: GlassPalette.accentDeep,
        inactiveTrackColor: const Color(0xFFDCE3EE),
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
        fillColor: Colors.white,
        hintStyle: const TextStyle(color: GlassPalette.inkFaint),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(GlassPalette.radiusMd),
          borderSide: const BorderSide(color: GlassPalette.glassBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(GlassPalette.radiusMd),
          borderSide: const BorderSide(color: GlassPalette.glassBorder),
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

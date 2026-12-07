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
    const scheme = ColorScheme.dark(
      primary: GlassPalette.accent,
      onPrimary: Colors.white,
      secondary: GlassPalette.violet,
      onSecondary: Colors.white,
      tertiary: GlassPalette.pink,
      surface: Color(0xFF1A1D2E),
      onSurface: Color(0xFFF2F4F8),
      error: Color(0xFFFF6B7A),
      onError: Colors.white,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      // 透明以显示全局 AuroraBackground 渐变
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: const Color(0xFF14172A),
      splashFactory: InkSparkle.splashFactory,
    );

    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: const Color(0xFFF2F4F8),
        displayColor: const Color(0xFFF2F4F8),
      ),
      iconTheme: const IconThemeData(color: Color(0xCCF2F4F8)),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        foregroundColor: Color(0xFFF2F4F8),
      ),
      cardColor: const Color(0xFF1E2238),
      dividerTheme: const DividerThemeData(
        color: Color(0x1FFFFFFF),
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF2A2F45),
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(GlassPalette.radiusSm),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: GlassPalette.accent,
        inactiveTrackColor: const Color(0x40FFFFFF),
        thumbColor: GlassPalette.accent,
        overlayColor: GlassPalette.accent.withValues(alpha: 0.12),
        trackHeight: 3,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: GlassPalette.accent,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF1E2238),
        hintStyle: const TextStyle(color: Color(0x80F2F4F8)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(GlassPalette.radiusMd),
          borderSide: const BorderSide(color: Color(0x26FFFFFF)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(GlassPalette.radiusMd),
          borderSide: const BorderSide(color: Color(0x26FFFFFF)),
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
      colorScheme: const ColorScheme.light(
        primary: GlassPalette.accentDeep,
        secondary: GlassPalette.violet,
        surface: Colors.white,
        onSurface: Color(0xFF152033),
      ),
      // 透明以显示全局 AuroraBackground 渐变
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: Colors.white,
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: GlassPalette.ink,
        displayColor: GlassPalette.ink,
      ),
      iconTheme: const IconThemeData(color: GlassPalette.inkSoft),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: GlassPalette.ink,
        elevation: 0,
      ),
    );
  }
}

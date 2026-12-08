import 'package:flutter/material.dart';

/// PC 端视觉 token。
///
/// 参考桌面流媒体布局：近黑背景 + 深色侧栏 + 青蓝强调色，
/// 让海报和主视觉成为画面的主要色彩来源。
class PcColors {
  const PcColors._();

  static const Color bg = Color(0xFF08090D);
  static const Color bgElevated = Color(0xFF0D0F15);
  static const Color sidebar = Color(0xFF0B0C11);
  static const Color surface = Color(0xFF14161E);
  static const Color surfaceHover = Color(0xFF1B1E29);
  static const Color line = Color(0xFF242834);

  static const Color accent = Color(0xFF5EE7FF);
  static const Color accentDeep = Color(0xFF2BB8FF);
  static const Color violet = Color(0xFF9B7BFF);
  static const Color amber = Color(0xFFFFC466);
  static const Color danger = Color(0xFFFF6B7A);

  static const Color text = Color(0xFFF5F8FF);
  static const Color textSoft = Color(0xB8F5F8FF);
  static const Color textFaint = Color(0x70F5F8FF);

  static const LinearGradient accentGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, accentDeep, violet],
  );

  static const LinearGradient heroFade = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0x0008090D),
      Color(0x0008090D),
      Color(0x6608090D),
      Color(0xCC08090D),
      Color(0xFF08090D),
    ],
    stops: [0.0, 0.35, 0.62, 0.85, 1.0],
  );
}

class PcTheme {
  const PcTheme._();

  static ThemeData get dark {
    const scheme = ColorScheme.dark(
      primary: PcColors.accent,
      onPrimary: Color(0xFF00131A),
      secondary: PcColors.violet,
      onSecondary: Color(0xFF0B0320),
      surface: PcColors.surface,
      onSurface: PcColors.text,
      error: PcColors.danger,
      onError: Color(0xFF2A0208),
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: PcColors.bg,
      canvasColor: PcColors.bg,
      fontFamily: 'AlibabaPuHuiTi',
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
    );

    return base.copyWith(
      textTheme: base.textTheme
          .apply(bodyColor: PcColors.text, displayColor: PcColors.text)
          .copyWith(
            headlineLarge: const TextStyle(
              fontSize: 42,
              height: 1.12,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.8,
            ),
            headlineMedium: const TextStyle(
              fontSize: 26,
              height: 1.2,
              fontWeight: FontWeight.w700,
            ),
            titleLarge: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
            titleMedium: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
            bodyMedium: const TextStyle(fontSize: 14, height: 1.55),
            bodySmall: const TextStyle(fontSize: 12.5, height: 1.45),
          ),
      iconTheme: const IconThemeData(color: PcColors.textSoft),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: PcColors.text,
      ),
      dividerTheme: const DividerThemeData(
        color: PcColors.line,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: PcColors.surfaceHover,
        contentTextStyle: const TextStyle(color: PcColors.text),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: PcColors.accent,
        inactiveTrackColor: Colors.white.withValues(alpha: 0.18),
        thumbColor: Colors.white,
        overlayColor: PcColors.accent.withValues(alpha: 0.18),
        trackHeight: 3,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: PcColors.accent,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.055),
        hintStyle: const TextStyle(color: PcColors.textFaint, fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.10)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.10)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: PcColors.accent, width: 1.2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: PcColors.text,
          foregroundColor: const Color(0xFF0A0B0F),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            fontFamily: 'AlibabaPuHuiTi',
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: PcColors.text,
          side: BorderSide(color: Colors.white.withValues(alpha: 0.22)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            fontFamily: 'AlibabaPuHuiTi',
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: PcColors.textSoft,
          textStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            fontFamily: 'AlibabaPuHuiTi',
          ),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: PcColors.surfaceHover,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: PcColors.line),
        ),
        textStyle: const TextStyle(color: PcColors.text, fontSize: 12),
      ),
    );
  }
}

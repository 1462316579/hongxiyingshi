import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:idsfun/mobile/reference/page/models/color_models.dart';

/// 液态玻璃背景。放在 MaterialApp.builder 的最外层，所有页面共用。
class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Container(
            decoration: BoxDecoration(
              gradient: isDark ? kGlassDarkGradient : kGlassLightGradient,
            ),
          ),
          Positioned(
            top: -120,
            right: -100,
            child: _GlowCircle(
              size: 320,
              color: isDark
                  ? kPrimaryColor.withValues(alpha: 0.16)
                  : kPrimaryColor.withValues(alpha: 0.18),
            ),
          ),
          Positioned(
            bottom: -160,
            left: -110,
            child: _GlowCircle(
              size: 380,
              color: isDark
                  ? kAccentColor.withValues(alpha: 0.12)
                  : kSecondaryColor.withValues(alpha: 0.32),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlowCircle extends StatelessWidget {
  final double size;
  final Color color;

  const _GlowCircle({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return ImageFiltered(
      imageFilter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      ),
    );
  }
}

/// 通用玻璃容器。blur=false 时用半透明纯色模拟，适合列表卡片大量使用。
class GlassContainer extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final Color? color;
  final Color? borderColor;
  final double borderWidth;
  final bool blur;
  final double blurSigma;
  final List<BoxShadow>? boxShadow;
  final AlignmentGeometry? alignment;
  final bool includeFocusBorder;

  const GlassContainer({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius = 18,
    this.color,
    this.borderColor,
    this.borderWidth = 1,
    this.blur = false,
    this.blurSigma = 14,
    this.boxShadow,
    this.alignment,
    this.includeFocusBorder = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor =
        color ??
        (isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.white.withValues(alpha: 0.62));
    final outline =
        borderColor ??
        (isDark
            ? Colors.white.withValues(alpha: 0.18)
            : Colors.white.withValues(alpha: 0.78));
    final decoration = BoxDecoration(
      color: baseColor,
      borderRadius: BorderRadius.circular(borderRadius),
      border: includeFocusBorder
          ? Border.all(color: outline, width: borderWidth)
          : null,
      boxShadow:
          boxShadow ??
          [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.08),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
    );

    Widget surface = Container(
      padding: padding,
      alignment: alignment,
      decoration: decoration,
      child: child,
    );
    if (blur) {
      surface = BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: surface,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: surface,
    );
  }
}

/// 列表卡片专用玻璃容器，默认不开 BackdropFilter，避免长列表卡顿。
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color? color;
  final VoidCallback? onTap;
  final bool tvFocusable;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.borderRadius = 16,
    this.color,
    this.onTap,
    this.tvFocusable = false,
  });

  @override
  Widget build(BuildContext context) {
    final card = GlassContainer(
      borderRadius: borderRadius,
      color: color,
      padding: padding,
      includeFocusBorder: true,
      child: child,
    );
    if (onTap == null) return card;
    if (!tvFocusable) {
      return InkWell(
        borderRadius: BorderRadius.circular(borderRadius),
        onTap: onTap,
        child: card,
      );
    }
    return Focus(
      canRequestFocus: true,
      child: Builder(
        builder: (context) {
          final focused = Focus.of(context).hasFocus;
          return AnimatedScale(
            scale: focused ? 1.02 : 1,
            duration: const Duration(milliseconds: 120),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(borderRadius),
                border: Border.all(
                  color: focused
                      ? Theme.of(context).colorScheme.primary
                      : Colors.transparent,
                  width: 2,
                ),
              ),
              child: card,
            ),
          );
        },
      ),
    );
  }
}

InputDecoration glassInputDecoration(BuildContext context, String hintText) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return InputDecoration(
    hintText: hintText,
    hintStyle: TextStyle(
      color: isDark ? Colors.white54 : kSecondaryTextColor,
      fontSize: 14,
    ),
    filled: true,
    fillColor: isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.white.withValues(alpha: 0.58),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(
        color: isDark
            ? Colors.white.withValues(alpha: 0.18)
            : Colors.white.withValues(alpha: 0.78),
      ),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(
        color: isDark
            ? Colors.white.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.72),
      ),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(color: kPrimaryColor, width: 1.5),
    ),
  );
}

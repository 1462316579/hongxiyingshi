import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme/glass_theme.dart';

/// 动态极光背景。所有页面共用，营造液态玻璃赖以折射的底色。
class AuroraBackground extends StatefulWidget {
  const AuroraBackground({super.key, this.child});

  final Widget? child;

  @override
  State<AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<AuroraBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 26),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        return Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isDark
                      ? const [
                          Color(0xFF14122B),
                          Color(0xFF1B1F3F),
                          Color(0xFF0D2238),
                        ]
                      : const [
                          Color(0xFFEAF2FF),
                          Color(0xFFF6E9F3),
                          Color(0xFFE7F6F2),
                        ],
                ),
              ),
            ),
            Positioned(
              top: -80 + 20 * t,
              right: -40,
              child: _GlowBlob(
                size: 280,
                color: isDark
                    ? const Color(0x334F8BFF)
                    : const Color(0x2A6AA8FF),
              ),
            ),
            Positioned(
              top: 180 - 30 * t,
              left: -60,
              child: _GlowBlob(
                size: 240,
                color: isDark
                    ? const Color(0x2AFF8FB7)
                    : const Color(0x22FF9FC0),
              ),
            ),
            Positioned(
              bottom: 120 + 20 * t,
              right: 20,
              child: _GlowBlob(
                size: 220,
                color: isDark
                    ? const Color(0x267C6CFF)
                    : const Color(0x1E7ED9C8),
              ),
            ),
            ?child,
          ],
        );
      },
      child: widget.child,
    );
  }
}

class _GlowBlob extends StatelessWidget {
  const _GlowBlob({required this.size, required this.color});
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
        ),
      ),
    );
  }
}

/// 液态玻璃表面。
///
/// - `blur` 控制背景折射模糊半径；
/// - 顶部高光模拟玻璃边缘的镜面反射；
/// - 列表场景可把 `blur` 设为 0，仅保留半透明与描边，避免掉帧。
class LiquidGlass extends StatelessWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.radius = GlassPalette.radiusMd,
    this.blur = 18,
    this.tint = GlassPalette.glassFill,
    this.borderColor = GlassPalette.glassBorder,
    this.borderWidth = 1,
    this.specular = true,
    this.shadow = true,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double radius;
  final double blur;
  final Color tint;
  final Color borderColor;
  final double borderWidth;
  final bool specular;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final borderRadius = BorderRadius.circular(radius);
    final fill = isLight
        ? (tint == GlassPalette.glassFill ? Colors.white : tint)
        : (tint == GlassPalette.glassFill
              ? const Color(0xCC1E2238)
              : tint == GlassPalette.glassFillStrong
              ? const Color(0xE62A2F47)
              : tint);
    final border = isLight
        ? (borderColor == GlassPalette.glassBorder
              ? GlassPalette.glassBorder
              : borderColor)
        : (borderColor == GlassPalette.glassBorder
              ? const Color(0x26FFFFFF)
              : borderColor == GlassPalette.glassBorderSoft
              ? const Color(0x14FFFFFF)
              : borderColor);

    Widget surface = ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: (!isLight && blur > 0) ? blur : 0.001,
          sigmaY: (!isLight && blur > 0) ? blur : 0.001,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: fill,
            borderRadius: borderRadius,
            border: Border.all(color: border, width: borderWidth),
          ),
          child: Stack(
            children: [
              if (specular && !isLight)
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.white.withValues(alpha: 0.0),
                          Colors.white.withValues(alpha: 0.55),
                          Colors.white.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              Padding(padding: padding ?? EdgeInsets.zero, child: child),
            ],
          ),
        ),
      ),
    );

    if (shadow) {
      surface = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isLight ? 0.06 : 0.28),
              blurRadius: isLight ? 18 : 26,
              offset: Offset(0, isLight ? 6 : 12),
            ),
          ],
        ),
        child: surface,
      );
    }

    if (margin != null) {
      surface = Padding(padding: margin!, child: surface);
    }
    return surface;
  }
}

/// 可点击的玻璃卡片。
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.all(14),
    this.margin,
    this.radius = GlassPalette.radiusMd,
    this.blur = 0,
    this.color,
    this.borderColor,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double radius;
  final double blur;
  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    return LiquidGlass(
      margin: margin,
      radius: radius,
      blur: blur,
      tint: color ?? GlassPalette.glassFill,
      borderColor: borderColor ?? GlassPalette.glassBorderSoft,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: borderRadius,
          splashColor: GlassPalette.accent.withValues(alpha: 0.12),
          highlightColor: Colors.white.withValues(alpha: 0.04),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// 圆角玻璃胶囊标签。
class GlassPill extends StatelessWidget {
  const GlassPill({
    super.key,
    required this.label,
    this.icon,
    this.selected = false,
    this.onTap,
    this.selectedColor,
    this.compact = false,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;
  final Color? selectedColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final accent = selectedColor ?? GlassPalette.accent;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final unselectedColor = onSurface.withValues(alpha: isLight ? 0.72 : 0.78);
    final selectedTextColor = onSurface;
    final child = AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 14,
        vertical: compact ? 6 : 9,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: selected
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  accent.withValues(alpha: 0.32),
                  GlassPalette.violet.withValues(alpha: 0.22),
                ],
              )
            : null,
        color: selected
            ? null
            : (isLight
                  ? Colors.black.withValues(alpha: 0.045)
                  : Colors.transparent),
        border: Border.all(
          color: selected
              ? accent.withValues(alpha: 0.65)
              : (isLight
                    ? Colors.black.withValues(alpha: 0.14)
                    : Colors.white.withValues(alpha: 0.18)),
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: accent.withValues(alpha: 0.22),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: compact ? 14 : 16,
              color: selected ? accent : unselectedColor,
            ),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: compact ? 12 : 13,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? selectedTextColor : unselectedColor,
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return child;
    return GestureDetector(onTap: onTap, child: child);
  }
}

/// 圆形玻璃图标按钮。
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.size = 44,
    this.iconSize = 21,
    this.tooltip,
    this.color,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;
  final String? tooltip;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final button = LiquidGlass(
      radius: size / 2,
      blur: 18,
      tint: isLight
          ? Colors.white.withValues(alpha: 0.55)
          : Colors.black.withValues(alpha: 0.18),
      borderColor: isLight
          ? Colors.black.withValues(alpha: 0.14)
          : Colors.white.withValues(alpha: 0.22),
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              icon,
              size: iconSize,
              color: color ?? Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

/// 渐变主按钮。
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.loading = false,
    this.height = 50,
    this.expand = true,
    this.gradient,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool loading;
  final double height;
  final bool expand;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    final content = AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: onTap == null ? 0.5 : 1,
      child: Container(
        height: height,
        width: expand ? double.infinity : null,
        padding: EdgeInsets.symmetric(horizontal: expand ? 20 : 26),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: gradient ?? GlassPalette.primaryGradient,
          boxShadow: [
            BoxShadow(
              color: GlassPalette.accent.withValues(alpha: 0.28),
              blurRadius: 26,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Center(
          child: loading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: Color(0xFF00131A),
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 19, color: const Color(0xFF00131A)),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF00131A),
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );

    return GestureDetector(onTap: loading ? null : onTap, child: content);
  }
}

/// 玻璃输入框。
class GlassTextField extends StatelessWidget {
  const GlassTextField({
    super.key,
    this.controller,
    this.hintText,
    this.icon,
    this.obscureText = false,
    this.keyboardType,
    this.textInputAction,
    this.onSubmitted,
    this.suffix,
    this.maxLines = 1,
    this.autofocus = false,
  });

  final TextEditingController? controller;
  final String? hintText;
  final IconData? icon;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final Widget? suffix;
  final int maxLines;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return LiquidGlass(
      radius: GlassPalette.radiusMd,
      blur: 12,
      tint: isLight
          ? Colors.white.withValues(alpha: 0.62)
          : const Color(0xCC1A1F34),
      borderColor: isLight
          ? Colors.black.withValues(alpha: 0.14)
          : Colors.white.withValues(alpha: 0.14),
      shadow: false,
      child: TextField(
        controller: controller,
        obscureText: obscureText,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        onSubmitted: onSubmitted,
        maxLines: maxLines,
        autofocus: autofocus,
        style: TextStyle(color: onSurface, fontSize: 15),
        cursorColor: GlassPalette.accent,
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: TextStyle(
            color: onSurface.withValues(alpha: isLight ? 0.55 : 0.45),
          ),
          prefixIcon: icon == null
              ? null
              : Icon(icon, size: 20, color: onSurface.withValues(alpha: 0.70)),
          suffixIcon: suffix,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 15,
          ),
        ),
      ),
    );
  }
}

/// 区块标题。
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTapTrailing,
  });

  final String title;
  final String? subtitle;
  final String? trailing;
  final VoidCallback? onTapTrailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 4, 2, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Container(
            width: 4,
            height: 18,
            margin: const EdgeInsets.only(right: 10, bottom: 2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              gradient: GlassPalette.primaryGradient,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Theme.of(context).colorScheme.onSurface
                          .withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null)
            TextButton(
              onPressed: onTapTrailing,
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.72),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(trailing!, style: const TextStyle(fontSize: 12)),
                  const Icon(Icons.chevron_right_rounded, size: 18),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 底部玻璃导航条。
class GlassNavItem {
  const GlassNavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

class GlassBottomNav extends StatelessWidget {
  const GlassBottomNav({
    super.key,
    required this.items,
    required this.index,
    required this.onChanged,
  });

  final List<GlassNavItem> items;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: LiquidGlass(
        radius: 30,
        blur: 28,
        tint: isLight
            ? Colors.white.withValues(alpha: 0.82)
            : Colors.black.withValues(alpha: 0.24),
        borderColor: isLight
            ? Colors.black.withValues(alpha: 0.10)
            : Colors.white.withValues(alpha: 0.18),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(
          children: List.generate(items.length, (i) {
            final item = items[i];
            final selected = i == index;
            return Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    gradient: selected
                        ? LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              GlassPalette.accent.withValues(alpha: 0.24),
                              GlassPalette.violet.withValues(alpha: 0.20),
                            ],
                          )
                        : null,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedScale(
                        duration: const Duration(milliseconds: 220),
                        scale: selected ? 1.08 : 1,
                        child: Icon(
                          selected ? item.activeIcon : item.icon,
                          size: 23,
                          color: selected
                              ? GlassPalette.accent
                              : (isLight
                                    ? const Color(0xFF68758A)
                                    : GlassPalette.inkFaint),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.label,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: selected
                              ? (isLight
                                    ? const Color(0xFF152033)
                                    : GlassPalette.ink)
                              : (isLight
                                    ? const Color(0xFF68758A)
                                    : GlassPalette.inkFaint),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

/// 通用页面骨架：极光背景 + 内容。
class GlassScaffold extends StatelessWidget {
  const GlassScaffold({
    super.key,
    required this.child,
    this.bottomNav,
    this.resizeToAvoidBottomInset = true,
  });

  final Widget child;
  final Widget? bottomNav;
  final bool resizeToAvoidBottomInset;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF14122B)
          : const Color(0xFFF6F7FB),
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      body: AuroraBackground(
        child: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              Positioned.fill(child: child),
              if (bottomNav != null)
                Positioned(left: 0, right: 0, bottom: 0, child: bottomNav!),
            ],
          ),
        ),
      ),
    );
  }
}

/// 底部玻璃弹层。
Future<T?> showGlassSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool isScrollControlled = true,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: isDark ? 0.55 : 0.28),
    builder: (context) {
      final dark = Theme.of(context).brightness == Brightness.dark;
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: LiquidGlass(
          radius: GlassPalette.radiusXl,
          blur: 30,
          tint: dark ? const Color(0xE61A2238) : const Color(0xF2FFFFFF),
          borderColor: dark
              ? Colors.white.withValues(alpha: 0.14)
              : Colors.white.withValues(alpha: 0.85),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: (dark ? Colors.white : Colors.black).withValues(
                        alpha: dark ? 0.22 : 0.16,
                      ),
                    ),
                  ),
                  builder(context),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

void showGlassMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

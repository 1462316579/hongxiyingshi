import 'package:flutter/material.dart';

import '../theme/glass_theme.dart';
import 'liquid_glass.dart';

class GlassLoading extends StatelessWidget {
  const GlassLoading({super.key, this.label = '正在加载'});

  final String label;

  @override
  Widget build(BuildContext context) {
    final fg = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
          const SizedBox(height: 14),
          Text(
            label,
            style: TextStyle(fontSize: 12.5, color: fg, letterSpacing: 0.4),
          ),
        ],
      ),
    );
  }
}

class GlassEmpty extends StatelessWidget {
  const GlassEmpty({
    super.key,
    required this.message,
    this.icon = Icons.movie_filter_outlined,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = Theme.of(context).colorScheme.onSurface;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 74,
              height: 74,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : const Color(0xFFF2F3F5),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : const Color(0xFFE5E7EB),
                ),
              ),
              child: Icon(icon, size: 32, color: fg.withValues(alpha: 0.45)),
            ),
            const SizedBox(height: 18),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.6,
                color: fg.withValues(alpha: 0.7),
              ),
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: 18),
              GlassPill(label: actionLabel!, onTap: onAction),
            ],
          ],
        ),
      ),
    );
  }
}

class GlassErrorView extends StatelessWidget {
  const GlassErrorView({
    super.key,
    required this.message,
    this.onRetry,
    this.retryLabel = '重新加载',
  });

  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: LiquidGlass(
          radius: GlassPalette.radiusLg,
          blur: 18,
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 34,
                color: GlassPalette.pink,
              ),
              const SizedBox(height: 14),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13.5,
                  height: 1.55,
                  color: GlassPalette.inkSoft,
                ),
              ),
              if (onRetry != null) ...[
                const SizedBox(height: 18),
                GlassPill(
                  label: retryLabel,
                  icon: Icons.refresh_rounded,
                  selected: true,
                  onTap: onRetry,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

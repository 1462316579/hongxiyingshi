import 'package:flutter/material.dart';

/// Content cover fallback used for dead links / empty / malformed images.
class AppImageFallback extends StatelessWidget {
  const AppImageFallback({
    super.key,
    this.loading = false,
    this.label = '暂无封面',
    this.icon = Icons.movie_outlined,
  });

  final bool loading;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF16203A), Color(0xFF251A3D), Color(0xFF31204A)],
        ),
      ),
      child: Center(
        child: loading
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 1.8,
                  color: onSurface.withValues(alpha: 0.55),
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 28,
                    color: onSurface.withValues(alpha: 0.28),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      color: onSurface.withValues(alpha: 0.45),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

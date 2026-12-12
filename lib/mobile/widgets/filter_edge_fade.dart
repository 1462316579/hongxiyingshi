import 'package:flutter/material.dart';

/// A horizontal filter scroller with a trailing overflow hint.
///
/// The right-edge fade + chevron make truncated labels look intentionally
/// scrollable without consuming extra filter space.
class FilterEdgeFade extends StatelessWidget {
  const FilterEdgeFade({
    super.key,
    required this.child,
    this.height = 44,
    this.trailingChevron = true,
    this.trailingInset = 0,
  });

  final Widget child;
  final double height;
  final bool trailingChevron;
  final double trailingInset;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          Positioned.fill(
            child: ShaderMask(
              shaderCallback: (rect) {
                return const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  stops: [0, 0.88, 1],
                  colors: [Colors.white, Colors.white, Colors.transparent],
                ).createShader(rect);
              },
              blendMode: BlendMode.dstIn,
              child: child,
            ),
          ),
          if (trailingChevron)
            Positioned(
              right: trailingInset,
              top: 0,
              bottom: 0,
              child: IgnorePointer(
                child: SizedBox(
                  width: 22,
                  child: Center(
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: Theme.of(context).colorScheme.onSurface
                          .withValues(alpha: 0.55),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

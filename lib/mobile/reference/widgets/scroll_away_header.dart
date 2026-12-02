import 'package:flutter/material.dart';

/// 随列表向下滚动收起、向上滚动重新显示的顶部区域。
///
/// 不替换子控件本身，因此玻璃背景、搜索框和分类 Tab 的样式保持不变。
class ScrollAwayHeader extends StatefulWidget {
  final Widget child;

  const ScrollAwayHeader({super.key, required this.child});

  @override
  State<ScrollAwayHeader> createState() => _ScrollAwayHeaderState();
}

class _ScrollAwayHeaderState extends State<ScrollAwayHeader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  double _lastPixels = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _onNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;

    if (notification is ScrollStartNotification) {
      _lastPixels = notification.metrics.pixels;
      return false;
    }
    if (notification is! ScrollUpdateNotification) return false;

    final pixels = notification.metrics.pixels;
    final delta = pixels - _lastPixels;
    _lastPixels = pixels;

    if (pixels <= 24) {
      if (_controller.status == AnimationStatus.forward ||
          _controller.status == AnimationStatus.completed) {
        _controller.reverse();
      }
      return false;
    }
    if (delta > 3) {
      if (_controller.status != AnimationStatus.forward) _controller.forward();
    } else if (delta < -3) {
      if (_controller.status != AnimationStatus.reverse) _controller.reverse();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _onNotification,
      child: SizeTransition(
        sizeFactor: CurvedAnimation(parent: _controller, curve: Curves.easeOut),
        alignment: AlignmentDirectional.topCenter,
        child: widget.child,
      ),
    );
  }
}

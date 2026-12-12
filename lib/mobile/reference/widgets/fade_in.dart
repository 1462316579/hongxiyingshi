import 'package:flutter/material.dart';

/// 记录哪些列表项已经进入可视区域。一个滚动区域对应一个 [FadeInScope]。
class FadeInController extends ValueNotifier<Set<int>> {
  FadeInController(int initialCount)
    : super(<int>{for (var i = 0; i < initialCount; i++) i});

  void reveal(int index) {
    if (value.contains(index)) return;
    final next = Set<int>.from(value)..add(index);
    value = next;
  }

  void revealRange(int start, int end) {
    if (end < start) return;
    final next = Set<int>.from(value);
    var changed = false;
    for (var i = start; i <= end; i++) {
      if (next.add(i)) changed = true;
    }
    if (changed) value = next;
  }
}

/// 包裹真正发生滚动的组件。ScrollNotification 会冒泡到父级，因此 Scope 必须放在
/// ListView / GridView / SingleChildScrollView 外层，而不是放在 item 里。
class FadeInScope extends StatefulWidget {
  final Widget child;
  final double itemExtent;
  final int crossAxisCount;
  final int initialCount;

  const FadeInScope({
    super.key,
    required this.child,
    this.itemExtent = 180,
    this.crossAxisCount = 1,
    this.initialCount = 8,
  });

  @override
  State<FadeInScope> createState() => _FadeInScopeState();

  static FadeInController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_FadeInScopeData>()?.notifier;
}

class _FadeInScopeState extends State<FadeInScope> {
  late final FadeInController _controller;

  @override
  void initState() {
    super.initState();
    _controller = FadeInController(widget.initialCount);
  }

  @override
  void didUpdateWidget(covariant FadeInScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialCount > oldWidget.initialCount) {
      _controller.revealRange(oldWidget.initialCount, widget.initialCount - 1);
    }
  }

  void _onScroll(ScrollNotification notification) {
    final metrics = notification.metrics;
    final extent = metrics.extentBefore;
    final row = (extent / widget.itemExtent).floor();
    final visibleRows =
        (metrics.viewportDimension / widget.itemExtent).ceil() + 3;
    final first = row * widget.crossAxisCount;
    final last = (row + visibleRows) * widget.crossAxisCount - 1;
    _controller.revealRange(first < 0 ? 0 : first, last);
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        _onScroll(notification);
        return false;
      },
      child: _FadeInScopeData(controller: _controller, child: widget.child),
    );
  }
}

class _FadeInScopeData extends InheritedNotifier<FadeInController> {
  const _FadeInScopeData({
    required FadeInController controller,
    required super.child,
  }) : super(notifier: controller);
}

/// 列表项渐显：首次进入可视区域时播放一次淡入 + 轻微上移动画。
/// 不会把 child 从树中移除，因此 TV 遥控器焦点顺序和播放器状态都不受影响。
class FadeInItem extends StatefulWidget {
  final int index;
  final Widget child;
  final Duration duration;
  final Duration delay;
  final double offsetY;

  const FadeInItem({
    super.key,
    required this.index,
    required this.child,
    this.duration = const Duration(milliseconds: 280),
    this.delay = const Duration(milliseconds: 20),
    this.offsetY = 14,
  });

  @override
  State<FadeInItem> createState() => _FadeInItemState();
}

class _FadeInItemState extends State<FadeInItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;
  bool _frameScheduled = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    _animation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _startIfRevealed();
  }

  @override
  void didUpdateWidget(covariant FadeInItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }
    _startIfRevealed();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _startIfRevealed();
  }

  void _startIfRevealed() {
    if (!mounted || _controller.isAnimating || _controller.isCompleted) return;
    final scope = FadeInScope.maybeOf(context);
    final revealed = scope == null || scope.value.contains(widget.index);
    if (!revealed) {
      // GridView.builder 只会构建视口附近的 item；若尚未被滚动计算标记为可见，
      // 在下一帧主动标记，避免加载更多后出现“空白但数据已存在”的问题。
      // 只保留一个 pending frame，避免每帧重复 schedule + reschedule。
      if (_frameScheduled) return;
      _frameScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _frameScheduled = false;
        if (!mounted) return;
        final s = FadeInScope.maybeOf(context);
        if (s != null && !s.value.contains(widget.index)) {
          s.reveal(widget.index);
        }
        _startIfRevealed();
      });
      return;
    }
    final stagger = Duration(
      milliseconds: (widget.index % 8) * widget.delay.inMilliseconds,
    );
    Future<void>.delayed(stagger, () {
      if (mounted && !_controller.isCompleted && !_controller.isAnimating) {
        _controller.forward();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = FadeInScope.maybeOf(context);
    final revealed = scope == null || scope.value.contains(widget.index);
    return AnimatedBuilder(
      animation: _animation,
      child: widget.child,
      builder: (context, child) {
        final progress = _animation.value;
        return Opacity(
          opacity: revealed ? progress : 0,
          child: Transform.translate(
            offset: Offset(0, (1 - _animation.value) * widget.offsetY),
            child: child,
          ),
        );
      },
    );
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/legacy.dart';

import 'pc_theme.dart';

/// PC 端自定义窗口控制：最小化 / 最大化恢复 / 关闭。
class PcWindowControls extends StatefulWidget {
  const PcWindowControls({super.key});

  @override
  State<PcWindowControls> createState() => _PcWindowControlsState();
}

class _PcWindowControlsState extends State<PcWindowControls>
    with WindowListener {
  bool _maximized = false;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      windowManager.addListener(this);
      _syncMaximized();
    }
  }

  @override
  void dispose() {
    if (!kIsWeb) windowManager.removeListener(this);
    super.dispose();
  }

  Future<void> _syncMaximized() async {
    try {
      final value = await windowManager.isMaximized();
      if (!mounted) return;
      setState(() => _maximized = value);
    } catch (_) {
      // 非桌面平台或插件未就绪时忽略。
    }
  }

  @override
  void onWindowMaximize() {
    if (mounted) setState(() => _maximized = true);
  }

  @override
  void onWindowUnmaximize() {
    if (mounted) setState(() => _maximized = false);
  }

  @override
  void onWindowRestore() {
    if (mounted) setState(() => _maximized = false);
  }

  Future<void> _toggleMaximize() async {
    try {
      if (await windowManager.isMaximized()) {
        await windowManager.unmaximize();
      } else {
        await windowManager.maximize();
      }
    } catch (_) {}
    _syncMaximized();
  }

  Future<void> _minimize() async {
    try {
      await windowManager.minimize();
    } catch (_) {}
  }

  Future<void> _close() async {
    try {
      await windowManager.close();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _WindowButton(
          tooltip: '最小化',
          icon: Icons.remove_rounded,
          onTap: _minimize,
        ),
        const SizedBox(width: 4),
        _WindowButton(
          tooltip: _maximized ? '向下还原' : '最大化',
          icon: _maximized
              ? Icons.filter_none_rounded
              : Icons.crop_square_rounded,
          onTap: _toggleMaximize,
        ),
        const SizedBox(width: 4),
        _WindowButton(
          tooltip: '关闭',
          icon: Icons.close_rounded,
          onTap: _close,
          danger: true,
        ),
      ],
    );
  }
}

class _WindowButton extends StatefulWidget {
  const _WindowButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.danger = false,
  });

  final String tooltip;
  final IconData icon;
  final Future<void> Function() onTap;
  final bool danger;

  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: _hover
                  ? (widget.danger
                        ? PcColors.danger.withValues(alpha: 0.85)
                        : Colors.white.withValues(alpha: 0.08))
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              widget.icon,
              size: 17,
              color: _hover ? Colors.white : PcColors.textSoft,
            ),
          ),
        ),
      ),
    );
  }
}

/// 标题栏拖拽区域：拖动移动窗口，双击切换最大化。
class PcDragRegion extends StatelessWidget {
  const PcDragRegion({
    super.key,
    required this.child,
    this.enableDoubleTap = true,
  });

  final Widget child;
  final bool enableDoubleTap;

  Future<void> _toggleMaximize() async {
    try {
      if (await windowManager.isMaximized()) {
        await windowManager.unmaximize();
      } else {
        await windowManager.maximize();
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) async {
        try {
          await windowManager.startDragging();
        } catch (_) {}
      },
      onDoubleTap: enableDoubleTap ? _toggleMaximize : null,
      child: child,
    );
  }
}

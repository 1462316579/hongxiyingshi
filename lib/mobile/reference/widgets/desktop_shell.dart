import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// PC 客户端导航项。Windows / macOS / Linux 共用同一套结构与样式。
class DesktopNavItem {
  final String label;
  final IconData icon;
  final IconData activeIcon;

  const DesktopNavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });
}

/// 桌面影视软件风格外壳：左侧导航栏 + 顶部工具栏 + 内容区。
///
/// 键鼠适配：
/// - 鼠标悬停高亮、点击切换；
/// - `Ctrl/Alt + ←/→` 切换模块；
/// - `Ctrl + 数字` 直接跳转模块；
/// - `Esc` 返回上一页，`F1` 打开设置。
class DesktopShell extends StatefulWidget {
  final List<DesktopNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget content;
  final VoidCallback? onHistory;
  final VoidCallback? onFavorites;
  final VoidCallback? onSettings;

  const DesktopShell({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    required this.content,
    this.onHistory,
    this.onFavorites,
    this.onSettings,
  });

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  int? _hoveredIndex;

  static const Color _sidebarColor = Color(0xFF0D1119);
  static const Color _toolbarColor = Color(0xFF121824);
  static const Color _borderColor = Color(0xFF242C3A);

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final logical = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    final modifier = keyboard.isControlPressed || keyboard.isAltPressed;

    if (logical == LogicalKeyboardKey.escape) {
      final navigator = Navigator.of(context);
      if (navigator.canPop()) navigator.pop();
      return KeyEventResult.handled;
    }
    if (logical == LogicalKeyboardKey.f1 && widget.onSettings != null) {
      widget.onSettings!.call();
      return KeyEventResult.handled;
    }
    if (modifier && logical == LogicalKeyboardKey.arrowLeft) {
      final next = (widget.selectedIndex - 1).clamp(0, widget.items.length - 1);
      widget.onSelected(next);
      return KeyEventResult.handled;
    }
    if (modifier && logical == LogicalKeyboardKey.arrowRight) {
      final next = (widget.selectedIndex + 1).clamp(0, widget.items.length - 1);
      widget.onSelected(next);
      return KeyEventResult.handled;
    }
    if (keyboard.isControlPressed) {
      final index = int.tryParse(logical.keyLabel);
      if (index != null && index >= 1 && index <= widget.items.length) {
        widget.onSelected(index - 1);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  Widget _buildSidebar(bool compact) {
    return Container(
      width: compact ? 78 : 218,
      color: _sidebarColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(height: compact ? 18 : 22),
          Row(
            mainAxisAlignment: compact
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.deepPurple,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.play_arrow, color: Colors.white),
              ),
              if (!compact) ...<Widget>[
                const SizedBox(width: 10),
                const Text(
                  'OVOFUN',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ],
          ),
          SizedBox(height: compact ? 18 : 26),
          Expanded(
            child: ListView.builder(
              padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12),
              itemCount: widget.items.length,
              itemBuilder: (context, index) {
                final item = widget.items[index];
                final selected = index == widget.selectedIndex;
                final hovered = index == _hoveredIndex;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    onEnter: (_) => setState(() => _hoveredIndex = index),
                    onExit: (_) => setState(() => _hoveredIndex = null),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => widget.onSelected(index),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        padding: EdgeInsets.symmetric(
                          horizontal: compact ? 8 : 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? Colors.deepPurple.withValues(alpha: 0.22)
                              : hovered
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? Colors.deepPurpleAccent
                                : Colors.transparent,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: compact
                              ? MainAxisAlignment.center
                              : MainAxisAlignment.start,
                          children: <Widget>[
                            Icon(
                              selected ? item.activeIcon : item.icon,
                              color: selected
                                  ? Colors.deepPurpleAccent
                                  : Colors.white70,
                              size: 22,
                            ),
                            if (!compact) ...<Widget>[
                              const SizedBox(width: 12),
                              Text(
                                item.label,
                                style: TextStyle(
                                  color: selected
                                      ? Colors.white
                                      : Colors.white70,
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (!compact)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
              child: Text(
                'Ctrl+1~9 切换模块\nCtrl+←/→ 上一项/下一项\nEsc 返回 · F1 设置',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.38),
                  fontSize: 11,
                  height: 1.7,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _toolbarButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: IconButton(
          icon: Icon(icon, size: 20),
          color: Colors.white70,
          onPressed: onPressed,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 1100;
    final current = widget.items.isEmpty
        ? '首页'
        : widget
              .items[widget.selectedIndex.clamp(0, widget.items.length - 1)]
              .label;

    return Focus(
      autofocus: true,
      onKeyEvent: _handleKey,
      child: Scaffold(
        body: Row(
          children: <Widget>[
            _buildSidebar(compact),
            Container(width: 1, color: _borderColor),
            Expanded(
              child: Column(
                children: <Widget>[
                  Container(
                    height: 56,
                    color: _toolbarColor,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Row(
                      children: <Widget>[
                        Text(
                          current,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        if (widget.onHistory != null)
                          _toolbarButton(
                            icon: Icons.history,
                            tooltip: '观看历史',
                            onPressed: widget.onHistory!,
                          ),
                        if (widget.onFavorites != null)
                          _toolbarButton(
                            icon: Icons.favorite_border,
                            tooltip: '我的收藏',
                            onPressed: widget.onFavorites!,
                          ),
                        if (widget.onSettings != null)
                          _toolbarButton(
                            icon: Icons.settings_outlined,
                            tooltip: '设置 (F1)',
                            onPressed: widget.onSettings!,
                          ),
                      ],
                    ),
                  ),
                  Container(height: 1, color: _borderColor),
                  Expanded(child: widget.content),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

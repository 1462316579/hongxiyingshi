import 'package:flutter/material.dart';

import '../mobile/core/app_config.dart';
import 'pc_theme.dart';

class PcNavEntry {
  const PcNavEntry({
    required this.key,
    required this.label,
    required this.icon,
    required this.activeIcon,
    this.typeId,
  });

  final String key;
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final int? typeId;
}

/// PC 左侧导航：固定项 + 后端视频分类。
class PcSidebar extends StatelessWidget {
  const PcSidebar({
    super.key,
    required this.entries,
    required this.selectedKey,
    required this.onSelected,
  });

  final List<PcNavEntry> entries;
  final String selectedKey;
  final ValueChanged<PcNavEntry> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 224,
      color: PcColors.sidebar,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 18),
          _Logo(),
          const SizedBox(height: 18),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Column(
                children: [
                  for (final entry in entries) ...[
                    _NavTile(
                      entry: entry,
                      selected: selectedKey == entry.key,
                      onTap: () => onSelected(entry),
                    ),
                    const SizedBox(height: 4),
                  ],
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              gradient: PcColors.accentGradient,
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: PcColors.accent.withValues(alpha: 0.25),
                  blurRadius: 12,
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.asset(
                'assets/image/app_icon.png',
                width: 36,
                height: 36,
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              AppConfig.appName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: PcColors.text,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavTile extends StatefulWidget {
  const _NavTile({
    required this.entry,
    required this.selected,
    required this.onTap,
  });

  final PcNavEntry entry;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_NavTile> createState() => _NavTileState();
}

class _NavTileState extends State<_NavTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: selected
                ? PcColors.accent.withValues(alpha: 0.14)
                : (_hover
                      ? Colors.white.withValues(alpha: 0.045)
                      : Colors.transparent),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? PcColors.accent.withValues(alpha: 0.30)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 3,
                height: 18,
                margin: const EdgeInsets.only(right: 11),
                decoration: BoxDecoration(
                  color: selected ? PcColors.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Icon(
                selected ? widget.entry.activeIcon : widget.entry.icon,
                size: 19,
                color: selected
                    ? PcColors.accent
                    : (_hover ? PcColors.text : PcColors.textSoft),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  widget.entry.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected
                        ? PcColors.text
                        : (_hover ? PcColors.text : PcColors.textSoft),
                    fontSize: 14.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

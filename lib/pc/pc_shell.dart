import 'package:flutter/material.dart';

import '../mobile/core/session.dart';
import 'pc_browse_page.dart';
import 'pc_home_page.dart';
import 'pc_login_dialog.dart';
import 'pc_search_page.dart';
import 'pc_watch_together_page.dart';
import 'pc_sidebar.dart';
import 'pc_theme.dart';
import 'pc_window_controls.dart';

/// PC 桌面主壳层：固定侧边栏 + 顶部导航 + 主内容区。
///
/// 左侧解决“去哪看”，顶部负责搜索/账户/窗口控制，
/// 右侧内容区是独立 Navigator，主视觉区和卡片网格都在这里展示。
class PcShell extends StatefulWidget {
  const PcShell({super.key});

  @override
  State<PcShell> createState() => _PcShellState();
}

class _PcShellState extends State<PcShell> {
  String _selected = '首页';
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _selectNav(String label) {
    setState(() => _selected = label);
    final state = _navigatorKey.currentState;
    if (state == null) return;

    final Widget page = switch (label) {
      '首页' => const PcHomePage(),
      '剧集' => const PcBrowsePage(title: '剧集'),
      '一起看' => const PcWatchTogetherPage(),
      '短剧' => const PcBrowsePage(title: '短剧'),
      '小说' => const PcBrowsePage(title: '小说'),
      '漫画' => const PcBrowsePage(title: '漫画'),
      _ => PcBrowsePage(title: label),
    };

    state.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => page),
      (route) => false,
    );
  }

  void _submitSearch(String raw) {
    final keyword = raw.trim();
    if (keyword.isEmpty) return;
    _navigatorKey.currentState?.push(
      MaterialPageRoute(builder: (_) => PcSearchPage(keyword: keyword)),
    );
  }

  void _showAccount() {
    showDialog(context: context, builder: (_) => const PcAccountDialog());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PcColors.bg,
      body: Row(
        children: [
          PcSidebar(selected: _selected, onSelected: _selectNav),
          Expanded(
            child: Column(
              children: [
                _PcHeader(
                  searchController: _searchController,
                  searchFocus: _searchFocus,
                  onSearch: _submitSearch,
                  onAccountTap: _showAccount,
                ),
                Expanded(
                  child: ClipRect(
                    child: Navigator(
                      key: _navigatorKey,
                      onGenerateRoute: (settings) {
                        return MaterialPageRoute(
                          builder: (_) => const PcHomePage(),
                          settings: settings,
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PcHeader extends StatelessWidget {
  const _PcHeader({
    required this.searchController,
    required this.searchFocus,
    required this.onSearch,
    required this.onAccountTap,
  });

  final TextEditingController searchController;
  final FocusNode searchFocus;
  final ValueChanged<String> onSearch;
  final VoidCallback onAccountTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: PcColors.bgElevated,
        border: Border(bottom: BorderSide(color: PcColors.line)),
      ),
      child: PcDragRegion(
        child: Row(
          children: [
            _AppBreadcrumb(),
            const Spacer(),
            SizedBox(
              width: 380,
              child: _SearchField(
                controller: searchController,
                focusNode: searchFocus,
                onSearch: onSearch,
              ),
            ),
            const SizedBox(width: 16),
            _AccountButton(onTap: onAccountTap),
            const SizedBox(width: 14),
            const PcWindowControls(),
          ],
        ),
      ),
    );
  }
}

class _AppBreadcrumb extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: PcColors.surface,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: PcColors.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Image.asset(
            'assets/image/app_icon.png',
            width: 34,
            height: 34,
            fit: BoxFit.cover,
          ),
        ),

      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.onSearch,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onSearch;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      textInputAction: TextInputAction.search,
      onSubmitted: onSearch,
      decoration: InputDecoration(
        hintText: '搜索电影、电视剧、动漫...',
        prefixIcon: const Icon(Icons.search_rounded, size: 20),
        isDense: true,
        suffixIcon: AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            if (controller.text.isEmpty) return const SizedBox.shrink();
            return IconButton(
              tooltip: '清空',
              iconSize: 18,
              onPressed: () => controller.clear(),
              icon: const Icon(Icons.close_rounded),
            );
          },
        ),
      ),
    );
  }
}

class _AccountButton extends StatefulWidget {
  const _AccountButton({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_AccountButton> createState() => _AccountButtonState();
}

class _AccountButtonState extends State<_AccountButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Session.instance,
      builder: (context, _) {
        final session = Session.instance;
        final user = session.user;
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: Tooltip(
              message: session.isLoggedIn
                  ? '${user?.displayName ?? ''} · ${user?.groupLabel ?? ''}'
                  : '登录账户',
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: _hover
                      ? PcColors.accent.withValues(alpha: 0.14)
                      : Colors.white.withValues(alpha: 0.04),
                  shape: BoxShape.circle,
                  border: Border.all(color: PcColors.line),
                ),
                child: session.isLoggedIn
                    ? CircleAvatar(
                        radius: 17,
                        backgroundColor: PcColors.accent.withValues(alpha: 0.2),
                        child: Text(
                          (user?.displayName.isNotEmpty ?? false)
                              ? user!.displayName.substring(0, 1)
                              : '我',
                          style: const TextStyle(
                            color: PcColors.accent,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    : const Icon(
                        Icons.person_outline_rounded,
                        size: 19,
                        color: PcColors.textSoft,
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}

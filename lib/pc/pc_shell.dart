import 'package:flutter/material.dart';

import '../mobile/core/api/mobile_api.dart';
import '../mobile/core/session.dart';
import 'pc_browse_page.dart';
import 'pc_home_page.dart';
import 'pc_login_dialog.dart';
import 'pc_history_page.dart';
import 'pc_favorites_page.dart';
import 'pc_search_page.dart';
import 'pc_sidebar.dart';
import 'pc_theme.dart';
import 'pc_window_controls.dart';
import 'pc_widgets.dart';

/// PC 桌面主壳层：固定侧边栏 + 顶部导航 + 主内容区。
class PcShell extends StatefulWidget {
  const PcShell({super.key});

  @override
  State<PcShell> createState() => _PcShellState();
}

class _PcShellState extends State<PcShell> {
  String _selectedKey = 'home';
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final MobileApi _api = MobileApi.instance;

  List<PcNavEntry> _entries = const [
    PcNavEntry(
      key: 'home',
      label: '首页',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      final types = await _api.fetchTypes(mid: 1);
      if (!mounted) return;
      final cats = types
          .where((t) => t.id > 0 && t.name.trim().isNotEmpty)
          .map(
            (t) => PcNavEntry(
              key: 'type:${t.id}',
              label: t.name.trim(),
              icon: _iconForCategory(t.name),
              activeIcon: _activeIconForCategory(t.name),
              typeId: t.id,
            ),
          )
          .toList(growable: false);
      setState(() {
        _entries = [
          const PcNavEntry(
            key: 'home',
            label: '首页',
            icon: Icons.home_outlined,
            activeIcon: Icons.home_rounded,
          ),
          ...cats,
        ];
      });
    } catch (_) {
      // 保留默认项，避免侧边栏空白。
    }
  }

  IconData _iconForCategory(String name) {
    final n = name.toLowerCase();
    if (n.contains('电影') || n.contains('movie')) return Icons.movie_outlined;
    if (n.contains('剧') || n.contains('tv') || n.contains('series')) {
      return Icons.live_tv_outlined;
    }
    if (n.contains('综艺') || n.contains('variety')) {
      return Icons.mic_external_on_outlined;
    }
    if (n.contains('动漫') || n.contains('动画') || n.contains('anime')) {
      return Icons.auto_awesome_outlined;
    }
    if (n.contains('纪录') || n.contains('doc')) return Icons.explore_outlined;
    if (n.contains('体育') || n.contains('sport')) {
      return Icons.sports_soccer_outlined;
    }
    if (n.contains('少儿') || n.contains('kids')) {
      return Icons.child_care_outlined;
    }
    return Icons.category_outlined;
  }

  IconData _activeIconForCategory(String name) {
    final n = name.toLowerCase();
    if (n.contains('电影') || n.contains('movie')) return Icons.movie_rounded;
    if (n.contains('剧') || n.contains('tv') || n.contains('series')) {
      return Icons.live_tv_rounded;
    }
    if (n.contains('综艺') || n.contains('variety')) {
      return Icons.mic_external_on_rounded;
    }
    if (n.contains('动漫') || n.contains('动画') || n.contains('anime')) {
      return Icons.auto_awesome_rounded;
    }
    if (n.contains('纪录') || n.contains('doc')) return Icons.explore_rounded;
    if (n.contains('体育') || n.contains('sport')) {
      return Icons.sports_soccer_rounded;
    }
    if (n.contains('少儿') || n.contains('kids')) {
      return Icons.child_care_rounded;
    }
    return Icons.category_rounded;
  }

  void _selectNav(PcNavEntry entry) {
    setState(() => _selectedKey = entry.key);
    final state = _navigatorKey.currentState;
    if (state == null) return;

    final Widget page;
    if (entry.key == 'home') {
      page = const PcHomePage();
    } else if (entry.typeId != null) {
      page = PcBrowsePage(title: entry.label, typeId: entry.typeId);
    } else {
      page = PcBrowsePage(title: entry.label);
    }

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

  void _openHistory() {
    _navigatorKey.currentState?.push(
      MaterialPageRoute(builder: (_) => const PcHistoryPage()),
    );
  }

  void _openFavorites() {
    _navigatorKey.currentState?.push(
      MaterialPageRoute(builder: (_) => const PcFavoritesPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PcColors.bg,
      body: Row(
        children: [
          PcSidebar(
            entries: _entries,
            selectedKey: _selectedKey,
            onSelected: _selectNav,
          ),
          Expanded(
            child: Column(
              children: [
                _PcHeader(
                  searchController: _searchController,
                  searchFocus: _searchFocus,
                  onSearch: _submitSearch,
                  onAccountTap: _showAccount,
                  onHistoryTap: _openHistory,
                  onFavoritesTap: _openFavorites,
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
    required this.onHistoryTap,
    required this.onFavoritesTap,
  });

  final TextEditingController searchController;
  final FocusNode searchFocus;
  final ValueChanged<String> onSearch;
  final VoidCallback onAccountTap;
  final VoidCallback onHistoryTap;
  final VoidCallback onFavoritesTap;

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
            const Spacer(),
            SizedBox(
              width: 380,
              child: _SearchField(
                controller: searchController,
                focusNode: searchFocus,
                onSearch: onSearch,
              ),
            ),
            const SizedBox(width: 12),
            _HeaderIconButton(
              icon: Icons.history_rounded,
              tooltip: '历史记录',
              onTap: onHistoryTap,
            ),
            const SizedBox(width: 6),
            _HeaderIconButton(
              icon: Icons.favorite_border_rounded,
              tooltip: '收藏',
              onTap: onFavoritesTap,
            ),
            const SizedBox(width: 10),
            _AccountButton(onTap: onAccountTap),
            const SizedBox(width: 14),
            const PcWindowControls(),
          ],
        ),
      ),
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

class _HeaderIconButton extends StatefulWidget {
  const _HeaderIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_HeaderIconButton> createState() => _HeaderIconButtonState();
}

class _HeaderIconButtonState extends State<_HeaderIconButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Tooltip(
          message: widget.tooltip,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: _hover
                  ? PcColors.accent.withValues(alpha: 0.14)
                  : Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _hover
                    ? PcColors.accent.withValues(alpha: 0.28)
                    : PcColors.line,
              ),
            ),
            child: Icon(
              widget.icon,
              size: 20,
              color: _hover ? PcColors.accent : PcColors.textSoft,
            ),
          ),
        ),
      ),
    );
  }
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
                  border: Border.all(
                    color: session.isLoggedIn || _hover
                        ? PcColors.accent.withValues(alpha: 0.35)
                        : PcColors.line,
                  ),
                ),
                child: ClipOval(child: PcUserAvatar(size: 38)),
              ),
            ),
          ),
        );
      },
    );
  }
}

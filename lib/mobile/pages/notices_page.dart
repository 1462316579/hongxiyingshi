import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/format.dart';
import '../core/models/content_models.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';

class NoticesPage extends StatefulWidget {
  const NoticesPage({super.key});

  @override
  State<NoticesPage> createState() => _NoticesPageState();
}

class _NoticesPageState extends State<NoticesPage> {
  final MobileApi _api = MobileApi.instance;
  final ScrollController _scrollController = ScrollController();

  List<NoticeItem> _items = const [];
  int _page = 0;
  int _pages = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _fetch(1);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 320) {
      _loadMore();
    }
  }

  Future<void> _fetch(int page) async {
    if (page == 1) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      final result = await _api.fetchNotices(page: page, limit: 20);
      if (!mounted) return;
      setState(() {
        _items = page == 1 ? result.items : [..._items, ...result.items];
        _page = result.page;
        _pages = result.pages;
        _loading = false;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore) return;
    if (_pages > 0 && _page >= _pages) return;
    await _fetch(_page + 1);
  }

  void _openNotice(NoticeItem notice) {
    showGlassSheet(
      context,
      builder: (sheetContext) => ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (notice.isTop)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GlassPill(
                      label: '置顶',
                      compact: true,
                      selected: true,
                      selectedColor: GlassPalette.amber,
                    ),
                  ),
                Expanded(
                  child: Text(
                    notice.title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: GlassPalette.ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              formatRelativeTime(notice.time),
              style: const TextStyle(
                fontSize: 11,
                color: GlassPalette.inkFaint,
              ),
            ),
            const SizedBox(height: 14),
            Flexible(
              child: SingleChildScrollView(
                child: Text(
                  notice.content.isNotEmpty
                      ? notice.content
                      : (notice.intro.isNotEmpty ? notice.intro : '暂无内容'),
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.75,
                    color: GlassPalette.inkSoft,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: GlassPill(
                label: '关闭',
                onTap: () => Navigator.of(sheetContext).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 18, 8),
            child: Row(
              children: [
                GlassIconButton(
                  icon: Icons.arrow_back_ios_new_rounded,
                  size: 40,
                  iconSize: 18,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    '站内公告',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: GlassPalette.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const GlassLoading(label: '正在加载公告');
    if (_error != null && _items.isEmpty) {
      return GlassErrorView(message: _error!, onRetry: () => _fetch(1));
    }
    if (_items.isEmpty) {
      return const GlassEmpty(
        message: '暂无公告',
        icon: Icons.campaign_outlined,
      );
    }

    return RefreshIndicator(
      onRefresh: () => _fetch(1),
      color: GlassPalette.accent,
      backgroundColor: const Color(0xFF0B1224),
      child: ListView.separated(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        itemCount: _items.length + (_loadingMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          if (index >= _items.length) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          }
          final notice = _items[index];
          return _NoticeCard(notice: notice, onTap: () => _openNotice(notice));
        },
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.notice, required this.onTap});

  final NoticeItem notice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final preview = notice.intro.isNotEmpty ? notice.intro : notice.content;
    return GestureDetector(
      onTap: onTap,
      child: LiquidGlass(
        radius: GlassPalette.radiusMd,
        blur: 14,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (notice.isTop)
                  Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: GlassPalette.amber.withValues(alpha: 0.2),
                    ),
                    child: const Text(
                      '置顶',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: GlassPalette.amber,
                      ),
                    ),
                  ),
                Expanded(
                  child: Text(
                    notice.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: GlassPalette.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  formatRelativeTime(notice.time),
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: GlassPalette.inkFaint,
                  ),
                ),
              ],
            ),
            if (preview.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                preview,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.55,
                  color: GlassPalette.inkSoft,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

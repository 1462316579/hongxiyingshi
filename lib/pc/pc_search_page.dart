import 'package:flutter/material.dart';

import '../mobile/core/api/mobile_api.dart';
import '../mobile/core/models/video.dart';
import 'pc_detail_page.dart';
import 'pc_theme.dart';
import 'pc_widgets.dart';

/// PC 搜索结果页。
class PcSearchPage extends StatefulWidget {
  const PcSearchPage({super.key, required this.keyword});

  final String keyword;

  @override
  State<PcSearchPage> createState() => _PcSearchPageState();
}

class _PcSearchPageState extends State<PcSearchPage> {
  final MobileApi _api = MobileApi.instance;
  final ScrollController _scroll = ScrollController();

  static const int _limit = 24;

  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;

  int _page = 1;
  List<VideoItem> _items = const [];
  List<String> _hotWords = const [];

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _loadHotWords();
    _load();
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final paged = await _api.search(widget.keyword, page: 1, limit: _limit);
      if (!mounted) return;
      setState(() {
        _items = paged.items;
        _page = 1;
        _hasMore = paged.hasMore;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 600) {
      _loadMore();
    }
  }

  Future<void> _loadHotWords() async {
    try {
      final words = await _api.fetchSearchHotWords();
      if (!mounted) return;
      setState(() => _hotWords = words.take(12).toList(growable: false));
    } catch (_) {}
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _loading) return;
    setState(() => _loadingMore = true);
    try {
      final paged = await _api.search(
        widget.keyword,
        page: _page + 1,
        limit: _limit,
      );
      if (!mounted) return;
      setState(() {
        _items = [..._items, ...paged.items];
        _page += 1;
        _hasMore = paged.hasMore;
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _open(VideoItem item, {bool autoPlay = false}) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => PcDetailPage(vodId: item.id, autoPlay: autoPlay),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PcColors.bg,
      body: CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 24, 32, 16),
              child: Row(
                children: [
                  IconButton(
                    tooltip: '返回',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '搜索 “${widget.keyword}”',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: PcColors.text,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    '${_items.length} 个结果',
                    style: const TextStyle(
                      color: PcColors.textFaint,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_hotWords.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(32, 0, 32, 14),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(right: 4),
                      child: Text(
                        '热门搜索：',
                        style: TextStyle(
                          color: PcColors.textFaint,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    for (final word in _hotWords)
                      ActionChip(
                        label: Text(word),
                        labelStyle: const TextStyle(
                          color: PcColors.text,
                          fontSize: 12,
                        ),
                        backgroundColor: PcColors.surface,
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.10),
                        ),
                        onPressed: () {
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute(
                              builder: (_) => PcSearchPage(keyword: word),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          if (_loading)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(child: CircularProgressIndicator()),
              ),
            )
          else if (_error != null)
            SliverToBoxAdapter(
              child: PcStatusView(
                message: _error!,
                icon: Icons.cloud_off_rounded,
                onRetry: _load,
              ),
            )
          else if (_items.isEmpty)
            const SliverToBoxAdapter(
              child: PcStatusView(
                message: '没有找到相关内容，换个关键词试试',
                icon: Icons.search_off_rounded,
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(32, 8, 32, 32),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 260,
                  mainAxisSpacing: 20,
                  crossAxisSpacing: 20,
                  childAspectRatio: 0.56,
                ),
                delegate: SliverChildBuilderDelegate((context, index) {
                  final item = _items[index];
                  return PcPosterCard(
                    item: item,
                    onTap: () => _open(item),
                    onPlay: () => _open(item, autoPlay: true),
                  );
                }, childCount: _items.length),
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: _loadingMore
                    ? const CircularProgressIndicator()
                    : (_hasMore
                          ? const SizedBox.shrink()
                          : const Text(
                              '已经到底了',
                              style: TextStyle(
                                color: PcColors.textFaint,
                                fontSize: 12.5,
                              ),
                            )),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/models/content_models.dart';
import '../reference/utils/history_navigation.dart';
import '../reference/models/user_model.dart' as legacy_user;
import '../widgets/state_views.dart';

class LikesPage extends StatefulWidget {
  const LikesPage({super.key});

  @override
  State<LikesPage> createState() => _LikesPageState();
}

class _LikesPageState extends State<LikesPage> {
  final MobileApi _api = MobileApi.instance;
  final ScrollController _scrollController = ScrollController();

  List<FavoriteItem> _items = const [];
  int _page = 0;
  int _pages = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  static const List<(int, String)> _modules = [
    (1, '剧集'),
    (13, '短剧'),
    (2, '小说'),
    (12, '漫画'),
  ];
  int _selectedMid = 0; // 0=全部
  int _loadGeneration = 0;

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
    final generation = _loadGeneration;
    if (page == 1) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      if (_selectedMid == 0) {
        final groups = await Future.wait(
          _modules.map(
            (m) => _api.fetchLikes(page: page, limit: 20, mid: m.$1),
          ),
        );
        if (generation != _loadGeneration || !mounted) return;
        final merged = <FavoriteItem>[];
        for (final g in groups) {
          merged.addAll(g.items);
        }
        final seen = <String>{};
        final deduped = <FavoriteItem>[];
        for (final it in merged) {
          if (seen.add('${it.mid}-${it.vodId}-${it.favoriteId}'))
            deduped.add(it);
        }
        setState(() {
          _items = page == 1
              ? deduped
              : [
                  ..._items,
                  ...deduped.where(
                    (it) => !_items.any(
                      (x) =>
                          x.favoriteId == it.favoriteId && x.vodId == it.vodId,
                    ),
                  ),
                ];
          _page = page;
          _pages = 1;
          _loading = false;
          _loadingMore = false;
        });
      } else {
        final result = await _api.fetchLikes(
          page: page,
          limit: 20,
          mid: _selectedMid,
        );
        if (generation != _loadGeneration || !mounted) return;
        setState(() {
          _items = page == 1
              ? result.items
              : [
                  ..._items,
                  ...result.items.where(
                    (it) => !_items.any(
                      (x) => x.vodId == it.vodId && x.mid == it.mid,
                    ),
                  ),
                ];
          _page = result.page;
          _pages = result.pages;
          _loading = false;
          _loadingMore = false;
        });
      }
    } catch (e) {
      if (generation != _loadGeneration || !mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  void _loadMore() {
    if (_loading || _loadingMore || _selectedMid == 0) return;
    if (_pages > 0 && _page >= _pages) return;
    _fetch(_page + 1);
  }

  void _switchMid(int mid) {
    if (_selectedMid == mid) return;
    _selectedMid = mid;
    _loadGeneration++;
    _page = 0;
    _pages = 0;
    _items = const [];
    _fetch(1);
  }

  Future<void> _openItem(FavoriteItem item) async {
    final history = legacy_user.WatchHistoryItem(
      historyId: '',
      mid: item.mid,
      videoId: item.vodId.toString(),
      episodeIndex: 0,
      positionSeconds: 0,
      durationSeconds: 0,
      playFrom: '',
      timestamp: DateTime.now(),
      videoTitle: item.name,
      videoCover: item.pic,
    );
    await openWatchHistoryEntry(context, history);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF14122B)
          : const Color(0xFFF6F7FB),
      appBar: AppBar(title: const Text('我的喜欢'), centerTitle: true),
      body: Column(
        children: [
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                _chip('全部', 0),
                for (final m in _modules) _chip(m.$2, m.$1),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _chip(String label, int mid) {
    final selected = _selectedMid == mid;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => _switchMid(mid),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _items.isEmpty) {
      return GlassErrorView(message: _error!, onRetry: () => _fetch(1));
    }
    if (_items.isEmpty) {
      return const GlassEmpty(message: '暂无喜欢内容');
    }
    return RefreshIndicator(
      onRefresh: () => _fetch(1),
      child: ListView.separated(
        controller: _scrollController,
        padding: const EdgeInsets.all(12),
        itemCount: _items.length + (_loadingMore ? 1 : 0),
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          if (index >= _items.length) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final item = _items[index];
          return InkWell(
            onTap: () => _openItem(item),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: CachedNetworkImage(
                      imageUrl: item.pic,
                      width: 72,
                      height: 96,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => Container(
                        width: 72,
                        height: 96,
                        color: Colors.grey[200],
                        child: const Icon(Icons.broken_image),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _moduleLabel(item.mid),
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: Colors.grey),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String _moduleLabel(int mid) {
    for (final m in _modules) {
      if (m.$1 == mid) return m.$2;
    }
    return '剧集';
  }
}

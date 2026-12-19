import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/format.dart';
import '../core/models/content_models.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';
import '../reference/utils/history_navigation.dart';
import '../reference/models/user_model.dart' as legacy_user;

class _FavoriteCacheEntry {
  const _FavoriteCacheEntry({required this.items, required this.loadedAt});

  final List<FavoriteItem> items;
  final DateTime loadedAt;

  bool isFresh(Duration ttl, DateTime now) {
    final age = now.difference(loadedAt);
    return !age.isNegative && age < ttl;
  }
}

const _favoriteCacheTtl = Duration(seconds: 30);
final _favoriteCache = <String, _FavoriteCacheEntry>{};

class FavoritesPage extends StatefulWidget {
  const FavoritesPage({super.key});

  @override
  State<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends State<FavoritesPage> {
  final MobileApi _api = MobileApi.instance;
  final ScrollController _scrollController = ScrollController();

  List<FavoriteItem> _items = const [];
  int _page = 0;
  int _pages = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  final Set<int> _removingIds = <int>{};
  static const List<(int, String)> _modules = [
    (1, '剧集'),
    (2, '小说'),
    (12, '漫画'),
    (13, '短剧'),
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

  String _favoriteCacheKey(int page) {
    final mid = _selectedMid == 0 ? 'all' : _selectedMid;
    return '$mid-$page';
  }

  bool _hasFreshFavoriteCache(int page) {
    final cached = _favoriteCache[_favoriteCacheKey(page)];
    return cached != null && cached.isFresh(_favoriteCacheTtl, DateTime.now());
  }

  Future<void> _fetch(int page) async {
    final generation = _loadGeneration;
    if (!_hasFreshFavoriteCache(page)) {
      // Cache miss or stale → 设置 loading 并发起请求
      if (page == 1) {
        setState(() {
          _loading = true;
          _error = null;
        });
      } else {
        setState(() => _loadingMore = true);
      }
    } else {
      // Cache hit → 直接用缓存，无需请求
      if (page == 1) {
        final cached = _favoriteCache[_favoriteCacheKey(page)]!.items;
        setState(() {
          _items = page == 1 ? cached : [..._items, ...cached];
          _loading = false;
          _loadingMore = false;
        });
        return;
      } else {
        final cached = _favoriteCache[_favoriteCacheKey(page)]!.items;
        setState(() {
          _items = [..._items, ...cached];
          _loadingMore = false;
        });
        return;
      }
    }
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
            (m) => _api.fetchFavorites(page: page, limit: 20, mid: m.$1),
          ),
        );
        if (generation != _loadGeneration) return;
        if (!mounted) return;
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
                    (it) => !_items.any((x) => x.favoriteId == it.favoriteId),
                  ),
                ];
          _page = page;
          _pages = 1;
          _loading = false;
          _loadingMore = false;
        });
        // 缓存本次请求结果
        final cachedItems = page == 1
            ? deduped
            : [
                ..._items,
                ...deduped.where(
                  (it) => !_items.any((x) => x.favoriteId == it.favoriteId),
                ),
              ];
        _favoriteCache[_favoriteCacheKey(page)] = _FavoriteCacheEntry(
          items: cachedItems,
          loadedAt: DateTime.now(),
        );
      } else {
        final result = await _api.fetchFavorites(
          page: page,
          limit: 20,
          mid: _selectedMid,
        );
        if (generation != _loadGeneration) return;
        if (!mounted) return;
        setState(() {
          _items = page == 1 ? result.items : [..._items, ...result.items];
          _page = result.page;
          _pages = result.pages;
          _loading = false;
          _loadingMore = false;
        });
        // 缓存本次请求结果
        _favoriteCache[_favoriteCacheKey(page)] = _FavoriteCacheEntry(
          items: page == 1 ? result.items : [..._items, ...result.items],
          loadedAt: DateTime.now(),
        );
      }
    } catch (error) {
      if (generation != _loadGeneration) return;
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

  Future<void> _remove(FavoriteItem item) async {
    if (_removingIds.contains(item.favoriteId)) return;
    final previous = List<FavoriteItem>.from(_items);
    setState(() {
      _removingIds.add(item.favoriteId);
      _items = _items
          .where((it) => it.favoriteId != item.favoriteId)
          .toList(growable: false);
    });
    showGlassMessage(context, '已取消收藏');
    try {
      await _api.toggleFavorite(
        vodId: item.vodId,
        favorite: false,
        mid: item.mid > 0 ? item.mid : (_selectedMid == 0 ? 1 : _selectedMid),
        favoriteId: item.favoriteId,
      );
    } catch (_) {
      // 本地已删除；服务端同步失败时下次刷新可能恢复
      if (!mounted) return;
      setState(() {
        _items = previous;
      });
      showGlassMessage(context, '取消收藏同步失败，已恢复');
    } finally {
      if (mounted) {
        setState(() => _removingIds.remove(item.favoriteId));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = Theme.of(context).colorScheme.onSurface;
    return GlassScaffold(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: SizedBox(
              height: 40,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: GlassIconButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      size: 40,
                      iconSize: 18,
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                  Text(
                    '我的收藏',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                  ),
                ],
              ),
            ),
          ),

          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const GlassLoading(label: '正在加载收藏');
    if (_error != null && _items.isEmpty) {
      return GlassErrorView(message: _error!, onRetry: () => _fetch(1));
    }
    if (_items.isEmpty) {
      return const GlassEmpty(
        message: '还没有收藏影片',
        icon: Icons.bookmark_border_rounded,
      );
    }

    return RefreshIndicator(
      onRefresh: () => _fetch(1),
      color: GlassPalette.accent,
      backgroundColor: Colors.transparent,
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
          final item = _items[index];
          return _FavoriteCard(
            item: item,
            removing: _removingIds.contains(item.favoriteId),
            onTap: () => openWatchHistoryDetail(
              context,
              legacy_user.WatchHistoryItem(
                mid: item.mid,
                videoId: item.vodId.toString(),
                episodeIndex: 0,
                positionSeconds: 0,
                playFrom: '',
                timestamp: DateTime.now(),
                videoTitle: item.name,
                videoCover: item.pic,
              ),
            ),
            onRemove: () => _remove(item),
          );
        },
      ),
    );
  }
}

class _FavoriteCard extends StatelessWidget {
  const _FavoriteCard({
    required this.item,
    required this.removing,
    required this.onTap,
    required this.onRemove,
  });

  final FavoriteItem item;
  final bool removing;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final image = MobileApi.instance.imageUrl(item.pic);
    final typeLabel = switch (item.mid) {
      13 => '短剧',
      2 => '小说',
      12 => '漫画',
      _ => '剧集',
    };
    return GestureDetector(
      onTap: onTap,
      child: LiquidGlass(
        radius: GlassPalette.radiusMd,
        blur: 14,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 74,
                height: 104,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (image.isEmpty)
                      _fallback()
                    else
                      CachedNetworkImage(
                        imageUrl: image,
                        fit: BoxFit.cover,
                        placeholder: (context, url) => _fallback(loading: true),
                        errorWidget: (context, url, error) => _fallback(),
                      ),
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.58),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          typeLabel,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: GlassPalette.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.remarks.isEmpty ? '已收藏' : item.remarks,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: GlassPalette.accent,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    formatRelativeTime(item.time),
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: GlassPalette.inkFaint,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            GlassIconButton(
              icon: removing
                  ? Icons.hourglass_top_rounded
                  : Icons.bookmark_remove_outlined,
              size: 40,
              iconSize: 20,
              color: GlassPalette.pink,
              onTap: removing ? null : onRemove,
            ),
          ],
        ),
      ),
    );
  }

  Widget _fallback({bool loading = false}) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF16203A), Color(0xFF251A3D)],
        ),
      ),
      child: Center(
        child: loading
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 1.8),
              )
            : Icon(
                Icons.movie_outlined,
                color: Colors.white.withValues(alpha: 0.25),
              ),
      ),
    );
  }
}

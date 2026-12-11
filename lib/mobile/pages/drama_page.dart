import 'dart:math';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../core/api/mobile_api.dart';
import '../core/app_config.dart';
import '../core/models/paged.dart';
import '../core/models/json_utils.dart';
import '../core/models/video.dart';
import '../core/navigation.dart';
import '../reference/models/banner_model.dart';
import '../reference/page/models/banner.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/poster_card.dart';
import '../widgets/state_views.dart';
import 'module_search_page.dart';

part 'drama_detail_page.dart';

class DramaPage extends StatefulWidget {
  const DramaPage({
    super.key,
    this.asTab = false,
    this.tabActive = false,
    this.onFeedModeChanged,
  });

  final bool asTab;
  final bool tabActive;
  final ValueChanged<bool>? onFeedModeChanged;

  @override
  State<DramaPage> createState() => _DramaPageState();
}

class _DramaPageState extends State<DramaPage> {
  final _api = MobileApi.instance;
  final ScrollController _scrollController = ScrollController();

  List<dynamic> _categories = const [];
  List<VideoItem> _items = const [];
  List<BannerModel> _banners = const [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _loadingBanners = false;
  String? _error;
  int _selectedCategory = 0;
  int _page = 1;
  int _requestId = 0;
  bool _hasMore = true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onFeedModeChanged?.call(false);
      _bootstrap();
    });
  }

  @override
  void didUpdateWidget(covariant DramaPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tabActive && !oldWidget.tabActive) {
      widget.onFeedModeChanged?.call(false);
      _bootstrap(refresh: true);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap({bool refresh = false}) async {
    // 聚合接口优先：一次请求拿到分类+轮播，减少卡顿
    try {
      setState(() => _loadingBanners = true);
      final boot = await _api.fetchBootstrap(mid: AppConfig.dramaMid);
      if (!mounted) return;
      final cats = asList(boot['categories'])
          .whereType<Map>()
          .map((m) => asMap(m))
          .toList();
      final banners = asList(boot['banners'])
          .whereType<Map>()
          .map(
            (m) => BannerModel(
              vodId: asInt(m['vod_id']),
              vodName: asString(m['vod_name']),
              imageUrl: asString(m['image_url']),
            ),
          )
          .where((b) => b.imageUrl.trim().isNotEmpty)
          .toList();
      setState(() {
        _categories = cats;
        _banners = banners;
        _loadingBanners = false;
      });
      if (banners.isEmpty) {
        await _loadBanners();
      }
    } catch (_) {
      if (mounted) setState(() => _loadingBanners = false);
      await Future.wait([_loadCategories(), _loadBanners()]);
    }
    await _loadItems(refresh: refresh || _items.isEmpty);
  }

  Future<void> _loadCategories() async {
    try {
      final cats = await _api.fetchTypes(mid: AppConfig.dramaMid);
      if (!mounted) return;
      setState(() => _categories = cats);
    } catch (_) {}
  }

  Future<void> _loadBanners() async {
    setState(() => _loadingBanners = true);
    try {
      final items = await _api.fetchBanners(limit: 8);
      if (!mounted) return;
      setState(() {
        _banners = items
            .map(
              (b) => BannerModel(
                vodId: b.vodId,
                vodName: b.name,
                imageUrl: b.imageUrl,
              ),
            )
            .where((b) => b.imageUrl.trim().isNotEmpty)
            .toList();
      });
    } catch (_) {
      // ignore
    } finally {
      if (mounted) setState(() => _loadingBanners = false);
    }
  }

  Future<void> _loadItems({bool refresh = false}) async {
    if (_loadingMore) return;
    final nextPage = refresh ? 1 : _page + 1;
    if (!refresh && !_hasMore) return;
    final rid = ++_requestId;
    setState(() {
      if (refresh) {
        _loading = true;
        _error = null;
      } else {
        _loadingMore = true;
      }
    });
    try {
      final res = await _api.fetchDramaList(
        typeId: _selectedCategory > 0 ? _selectedCategory : 0,
        page: nextPage,
        limit: 18,
      );
      if (!mounted || rid != _requestId) return;
      final list = res.items.map((m) => VideoItem.fromJson(m)).toList();
      setState(() {
        _page = nextPage;
        _hasMore = res.hasMore;
        _items = refresh ? list : [..._items, ...list];
      });
    } catch (e) {
      if (!mounted || rid != _requestId) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted && rid == _requestId) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 500) {
      _loadItems();
    }
  }

  void _selectCategory(int id) {
    if (_selectedCategory == id) return;
    setState(() {
      _selectedCategory = id;
      _items = const [];
      _hasMore = true;
      _error = null;
    });
    _loadItems(refresh: true);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AuroraBackground(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: () => _bootstrap(refresh: true),
            child: CustomScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(child: _buildHeader(context, isDark)),
                if (_loadingBanners || _banners.isNotEmpty)
                  SliverToBoxAdapter(child: _buildBanner()),
                SliverToBoxAdapter(child: _buildCategoryTabs(isDark)),
                if (_loading && _items.isEmpty)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: GlassLoading(),
                  )
                else if (_error != null && _items.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: GlassErrorView(
                      message: _error!,
                      onRetry: () => _loadItems(refresh: true),
                    ),
                  )
                else if (_items.isEmpty)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: GlassEmpty(message: '暂无短剧'),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                    sliver: SliverGrid(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final item = _items[index];
                        return PosterCard(
                          video: item,
                          onTap: () => openGlassPage(
                            context,
                            DramaDetailPage(vodId: item.id),
                          ),
                        );
                      }, childCount: _items.length),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            mainAxisSpacing: 12,
                            crossAxisSpacing: 10,
                            childAspectRatio: 0.55,
                          ),
                    ),
                  ),
                if (_loadingMore)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool dark) {
    final fg = dark ? Colors.white : Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '短剧',
            style: TextStyle(
              color: fg,
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: () => openGlassPage(
              context,
              const ModuleSearchPage(title: '搜索短剧', mid: AppConfig.dramaMid),
            ),
            child: Container(
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: dark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.white,
                borderRadius: BorderRadius.circular(21),
                border: Border.all(
                  color: dark ? Colors.white12 : Colors.black12,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.search_rounded,
                    color: fg.withValues(alpha: 0.55),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '搜索短剧',
                    style: TextStyle(
                      color: fg.withValues(alpha: 0.45),
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBanner() {
    if (_loadingBanners) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: SizedBox(
          height: 160,
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    }
    if (_banners.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: BannerWidget(
        banners: _banners,
        height: 160,
        onBannerTap: (vodId) =>
            openGlassPage(context, DramaDetailPage(vodId: vodId)),
      ),
    );
  }

  Widget _buildCategoryTabs(bool dark) {
    final fg = dark ? Colors.white : Theme.of(context).colorScheme.onSurface;
    Widget tab(int id, String name) {
      final selected = id == _selectedCategory;
      return GestureDetector(
        onTap: () => _selectCategory(id),
        child: Container(
          margin: const EdgeInsets.only(right: 18),
          padding: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? GlassPalette.accent : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Text(
            name,
            style: TextStyle(
              color: selected ? fg : fg.withValues(alpha: 0.6),
              fontSize: 15,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          tab(0, '推荐'),
          for (final c in _categories) tab(c.id, c.name),
        ],
      ),
    );
  }
}

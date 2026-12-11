import 'package:cached_network_image/cached_network_image.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/models/json_utils.dart';
import '../core/models/paged.dart';
import '../reference/models/banner_model.dart';
import '../reference/page/models/banner.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';
import '../core/navigation.dart';
import 'module_search_page.dart';

/// Shared search, category and paginated list used by novel, comic and drama.
class ModuleContentList extends StatefulWidget {
  const ModuleContentList({
    super.key,
    required this.title,
    required this.mid,
    required this.asTab,
    required this.onItemTap,
    this.grid = true,
    this.showFeatured = true,
    this.showBanner = false,
  });

  final String title;
  final int mid;
  final bool asTab;
  final bool grid;
  final bool showFeatured;
  final bool showBanner;
  final ValueChanged<Map<String, dynamic>> onItemTap;

  @override
  State<ModuleContentList> createState() => _ModuleContentListState();
}

class _ModuleListCache {
  const _ModuleListCache({
    required this.items,
    required this.page,
    required this.total,
    required this.hasMore,
  });
  final List<Map<String, dynamic>> items;
  final int page;
  final int total;
  final bool hasMore;
}

class _ModuleContentListState extends State<ModuleContentList>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  final _api = MobileApi.instance;
  final _scrollController = ScrollController();
  final ScrollController _categoryScrollController = ScrollController();
  final ScrollController _areaScrollController = ScrollController();
  final ScrollController _classScrollController = ScrollController();
  final ScrollController _langScrollController = ScrollController();
  final ScrollController _yearScrollController = ScrollController();
  List<dynamic> _categories = const [];
  List<Map<String, dynamic>> _items = const [];
  List<BannerModel> _banners = const [];
  bool _loadingBanners = false;
  int _category = 0;
  int _page = 1;
  int _total = 0;
  int _generation = 0;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String _keyword = '';
  String? _error;
  final Map<String, _ModuleListCache> _listCache = {};

  Map<String, List<String>> _extendOptions = {};
  String _selectedArea = '全部';
  String _selectedLang = '全部';
  String _selectedYear = '全部';
  String _selectedClass = '全部';
  String _selectedSort = 'new';

  bool get _showExtendAreaLangYear => widget.mid != 12 && widget.mid != 2;

  bool get _hasExtendFilter =>
      (_showExtendAreaLangYear && _selectedArea != '全部') ||
      (_showExtendAreaLangYear && _selectedLang != '全部') ||
      (_showExtendAreaLangYear && _selectedYear != '全部') ||
      _selectedClass != '全部' ||
      _selectedSort != 'new';

  bool get _recommendationOnly => _category == 0 && _keyword.isEmpty;

  bool get _hasVisibleBanners =>
      widget.showBanner && _category == 0 && _banners.isNotEmpty;

  void _resetExtends() {
    _selectedArea = '全部';
    _selectedLang = '全部';
    _selectedYear = '全部';
    _selectedClass = '全部';
    _selectedSort = 'new';
  }

  Future<void> _fetchExtends() async {
    if (_category <= 0) {
      if (mounted) setState(() => _extendOptions = {});
      return;
    }
    try {
      final res = await _api.fetchVodExtends(
        typeId: _category,
        mid: widget.mid,
      );
      if (!mounted) return;
      List<String> pick(String key) {
        final raw = res[key];
        if (raw is List)
          return raw
              .map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList();
        if (raw is String && raw.isNotEmpty)
          return raw
              .split(',')
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList();
        return const [];
      }

      setState(() {
        _extendOptions = {
          'area': pick('area'),
          'lang': pick('lang'),
          'year': pick('year'),
          'class': pick('class'),
        };
      });
    } catch (_) {
      if (mounted) setState(() => _extendOptions = {});
    }
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadBanners();
    _loadCategories();
  }

  void _onScroll() {
    if (!_scrollController.hasClients || _loading || _loadingMore || !_hasMore)
      return;
    final pos = _scrollController.position;
    if (pos.maxScrollExtent <= 0 || pos.pixels >= pos.maxScrollExtent - 600) {
      _loadMore();
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    _page += 1;
    await _load();
  }

  Future<void> _loadBanners() async {
    if (!widget.showBanner || (widget.mid != 2 && widget.mid != 12)) return;
    setState(() => _loadingBanners = true);
    try {
      final result = widget.mid == 2
          ? await _api.fetchNovelList(level: '9', page: 1, limit: 8)
          : await _api.fetchComicList(level: '9', page: 1, limit: 8);
      if (!mounted) return;
      final banners = <BannerModel>[];
      for (final item in result.items) {
        final map = item;
        final id = asInt(map['art_id'] ?? map['manga_id'] ?? map['id']);
        final name = asString(
          map['art_name'] ?? map['manga_name'] ?? map['name'] ?? map['title'],
        );
        final pic = _api.imageUrl(
          asString(
            map['art_pic_slide'] ??
                map['manga_pic_slide'] ??
                map['art_pic'] ??
                map['manga_pic'] ??
                map['pic'] ??
                map['cover'],
          ),
        );
        if (id <= 0) continue;
        banners.add(BannerModel(vodId: id, vodName: name, imageUrl: pic));
      }
      setState(() {
        _banners = banners;
        _loadingBanners = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingBanners = false);
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _categoryScrollController.dispose();
    _areaScrollController.dispose();
    _classScrollController.dispose();
    _langScrollController.dispose();
    _yearScrollController.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    // 内容优先加载，分类/筛选并行预加载
    _load();
    try {
      final categories = await _api.fetchTypes(mid: widget.mid);
      if (!mounted) return;
      setState(() {
        _categories = categories;
      });
      // 预加载当前分类筛选项（不阻塞内容）
      if (_category > 0) unawaited(_fetchExtends());
    } catch (_) {
      // Keep the curated category available when category loading fails.
    }
  }

  String get _listCacheKey {
    final cls = _selectedClass == '全部' ? '' : _selectedClass;
    final area = _selectedArea == '全部' ? '' : _selectedArea;
    final lang = _selectedLang == '全部' ? '' : _selectedLang;
    final year = _selectedYear == '全部' ? '' : _selectedYear;
    return '${widget.mid}|$_category|${_keyword.trim()}|$area|$lang|$year|$cls|$_selectedSort';
  }

  Future<void> _load({bool refresh = false}) async {
    if (!mounted) return;
    if (refresh) {
      _page = 1;
      _hasMore = true;
      _items = const [];
    }
    if (_loadingMore && !refresh) return;
    final generation = ++_generation;
    final requestedPage = _page;
    setState(() {
      _error = null;
      if (_page == 1) {
        _loading = true;
      } else {
        _loadingMore = true;
      }
    });
    try {
      late final Paged<Map<String, dynamic>> result;
      if (_category > 0 && _hasExtendFilter) {
        result = await _api.fetchVodExtendList(
          typeId: _category,
          mid: widget.mid,
          page: requestedPage,
          limit: 20,
          area: (_showExtendAreaLangYear && _selectedArea != '全部')
              ? _selectedArea
              : '',
          lang: (_showExtendAreaLangYear && _selectedLang != '全部')
              ? _selectedLang
              : '',
          year: (_showExtendAreaLangYear && _selectedYear != '全部')
              ? _selectedYear
              : '',
          className: _selectedClass == '全部' ? '' : _selectedClass,
          sort: _selectedSort,
        );
      } else {
        result = switch (widget.mid) {
          2 => await _api.fetchNovelList(
            typeId: _category,
            keyword: _keyword,
            // 推荐页 = 随机推荐；轮播图单独使用 level=9 指定推荐
            order: _recommendationOnly ? 'rand' : '',
            page: requestedPage,
            limit: 20,
          ),
          12 => await _api.fetchComicList(
            typeId: _category,
            keyword: _keyword,
            // 推荐页 = 随机推荐；轮播图单独使用 level=9 指定推荐
            order: _recommendationOnly ? 'rand' : '',
            page: requestedPage,
            limit: 20,
          ),
          _ => await _api.fetchDramaList(
            typeId: _category,
            keyword: _keyword,
            page: requestedPage,
            limit: 20,
          ),
        };
      }
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = requestedPage == 1
            ? result.items
            : [..._items, ...result.items];
        _total = result.total;
        _page = requestedPage;
        _hasMore = _items.length < _total;
        _loading = false;
        _loadingMore = false;
        _listCache[_listCacheKey] = _ModuleListCache(
          items: _items,
          page: _page,
          total: _total,
          hasMore: _hasMore,
        );
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _onScroll();
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = error.toString();
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  Future<void> _selectCategory(int id) async {
    if (_category == id && _keyword.isEmpty) return;
    setState(() {
      _category = id;
      _keyword = '';
      _resetExtends();
    });
    final key = _listCacheKey;
    final cached = _listCache[key];
    if (cached != null && cached.items.isNotEmpty) {
      setState(() {
        _items = cached.items;
        _page = cached.page;
        _total = cached.total;
        _hasMore = cached.hasMore;
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
      unawaited(_fetchExtends());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _onScroll();
      });
      return;
    }
    setState(() {
      _items = const [];
      _page = 1;
      _hasMore = true;
      _total = 0;
    });
    // 内容优先加载，筛选项并行预加载
    unawaited(_fetchExtends());
    _load(refresh: true);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AuroraBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Row(
                  children: [
                    if (!widget.asTab) ...[
                      GlassIconButton(
                        icon: Icons.arrow_back_ios_new_rounded,
                        size: 40,
                        iconSize: 18,
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: GestureDetector(
                        onTap: () => openGlassPage(
                          context,
                          ModuleSearchPage(
                            title: widget.title,
                            mid: widget.mid,
                          ),
                        ),
                        child: Container(
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : const Color(0xFFF2F3F5),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.search_rounded,
                                size: 20,
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.55,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '搜索${widget.title}',
                                style: TextStyle(
                                  color: theme.colorScheme.onSurface.withValues(
                                    alpha: 0.45,
                                  ),
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 44,
                child: ListView(
                  controller: _categoryScrollController,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    if (widget.showFeatured)
                      _categoryChip(0, '精选')
                    else if (widget.showBanner)
                      _categoryChip(0, '推荐'),
                    for (final category in _categories)
                      _categoryChip(category.id, category.name),
                  ],
                ),
              ),
              if (_category > 0) _buildExtendSelector(),
              Expanded(child: _body()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExtendSelector() {
    final hasOptions = _extendOptions.values.any((v) => v.isNotEmpty);
    if (!hasOptions) return const SizedBox.shrink();
    final theme = Theme.of(context);
    Widget chip(String text, bool selected, VoidCallback onTap) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? GlassPalette.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              color: selected
                  ? Colors.white
                  : theme.colorScheme.onSurface.withValues(alpha: 0.8),
            ),
          ),
        ),
      );
    }

    Widget row(
      String selected,
      List<String> options,
      ValueChanged<String> onChanged, {
      ScrollController? controller,
    }) {
      final all = ['全部', ...options.where((e) => e != '全部')];
      return SingleChildScrollView(
        controller: controller,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            for (final opt in all)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: chip(opt, selected == opt, () {
                  if (selected != opt) onChanged(opt);
                }),
              ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ((_extendOptions['class'] ?? []).isNotEmpty) ...[
            row(_selectedClass, _extendOptions['class']!, (v) {
              setState(() => _selectedClass = v);
              _load(refresh: true);
            }, controller: _classScrollController),
            const SizedBox(height: 6),
          ],
          if (_showExtendAreaLangYear &&
              (_extendOptions['area'] ?? []).isNotEmpty) ...[
            row(_selectedArea, _extendOptions['area']!, (v) {
              setState(() => _selectedArea = v);
              _load(refresh: true);
            }, controller: _areaScrollController),
            const SizedBox(height: 6),
          ],
          if (_showExtendAreaLangYear &&
              (_extendOptions['lang'] ?? []).isNotEmpty) ...[
            row(_selectedLang, _extendOptions['lang']!, (v) {
              setState(() => _selectedLang = v);
              _load(refresh: true);
            }, controller: _langScrollController),
            const SizedBox(height: 6),
          ],
          if (_showExtendAreaLangYear &&
              (_extendOptions['year'] ?? []).isNotEmpty)
            row(_selectedYear, _extendOptions['year']!, (v) {
              setState(() => _selectedYear = v);
              _load(refresh: true);
            }, controller: _yearScrollController),
        ],
      ),
    );
  }

  Widget _categoryChip(int id, String name) {
    final selected = _category == id;
    final theme = Theme.of(context);
    final fg = theme.colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.only(right: 18),
      child: GestureDetector(
        onTap: () => _selectCategory(id),
        behavior: HitTestBehavior.opaque,
        child: Center(
          child: Text(
            name,
            style: TextStyle(
              fontSize: 16,
              fontWeight: selected ? FontWeight.bold : FontWeight.normal,
              color: selected ? fg : fg.withValues(alpha: 0.65),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading && _items.isEmpty) {
      if (_category == 0 && (_loadingBanners || _hasVisibleBanners)) {
        return RefreshIndicator(
          onRefresh: () => _load(refresh: true),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(0, 0, 0, 100),
            children: [
              _bannerSection(),
              const Padding(
                padding: EdgeInsets.only(top: 40),
                child: GlassLoading(),
              ),
            ],
          ),
        );
      }
      return const GlassLoading();
    }
    if (_error != null && _items.isEmpty && !_hasVisibleBanners) {
      return GlassErrorView(
        message: _error!,
        onRetry: () => _load(refresh: true),
      );
    }
    if (_items.isEmpty && !_hasVisibleBanners) {
      return GlassEmpty(message: '暂无${widget.title}数据');
    }
    return RefreshIndicator(
      onRefresh: () async {
        await _loadBanners();
        await _load(refresh: true);
      },
      child: CustomScrollView(
        controller: _scrollController,
        cacheExtent: 900,
        slivers: [
          if (_hasVisibleBanners) SliverToBoxAdapter(child: _bannerSection()),
          if (_items.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 40),
                child: GlassEmpty(message: '暂无${widget.title}数据'),
              ),
            )
          else if (widget.grid)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.56,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) => _card(_items[index], grid: true),
                  childCount: _items.length,
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) => _card(_items[index], grid: false),
                  childCount: _items.length,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _bannerSection() {
    if (!_hasVisibleBanners) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: BannerWidget(
        banners: _banners,
        height: 180,
        onBannerTap: (id) {
          final match = _items.where((e) {
            final itemId = asInt(e['art_id'] ?? e['manga_id'] ?? e['id']);
            return itemId == id;
          });
          final item = match.isNotEmpty
              ? match.first
              : <String, dynamic>{
                  if (widget.mid == 2) 'art_id': id else 'manga_id': id,
                  if (widget.mid == 2)
                    'art_name': _bannerName(id)
                  else
                    'manga_name': _bannerName(id),
                  if (widget.mid == 2)
                    'art_pic': _bannerPic(id)
                  else
                    'manga_pic': _bannerPic(id),
                };
          widget.onItemTap(item);
        },
      ),
    );
  }

  String _bannerName(int id) {
    for (final b in _banners) {
      if (b.vodId == id) return b.vodName;
    }
    return widget.title;
  }

  String _bannerPic(int id) {
    for (final b in _banners) {
      if (b.vodId == id) return b.imageUrl;
    }
    return '';
  }

  Widget _card(Map<String, dynamic> item, {required bool grid}) {
    final name = asString(
      item['vod_name'] ??
          item['drama_name'] ??
          item['art_name'] ??
          item['manga_name'] ??
          item['name'] ??
          item['title'],
    );
    final image = _api.imageUrl(
      asString(
        item['vod_pic'] ??
            item['drama_pic'] ??
            item['art_pic'] ??
            item['manga_pic'] ??
            item['pic'] ??
            item['cover'],
      ),
    );
    final subtitle = asString(
      item['vod_remarks'] ??
          item['drama_remarks'] ??
          item['art_author'] ??
          item['manga_remarks'] ??
          item['remarks'] ??
          item['author'] ??
          item['art_blurb'],
    );
    return Padding(
      padding: EdgeInsets.only(bottom: grid ? 0 : 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => widget.onItemTap(item),
        child: grid
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AspectRatio(aspectRatio: 3 / 4, child: _cover(image)),
                  const SizedBox(height: 5),
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface
                            .withValues(alpha: 0.6),
                        fontSize: 10,
                      ),
                    ),
                ],
              )
            : LiquidGlass(
                radius: GlassPalette.radiusMd,
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    SizedBox(width: 64, height: 86, child: _cover(image)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (subtitle.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.onSurface
                                      .withValues(alpha: 0.65),
                                  fontSize: 11,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _cover(String image) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? GlassPalette.glassFillStrong : const Color(0xFFF2F3F5);
    final iconColor = isDark ? GlassPalette.inkFaint : const Color(0xFFB0B8C4);
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: image.isEmpty
          ? ColoredBox(
              color: bg,
              child: Center(
                child: Icon(Icons.auto_stories_rounded, color: iconColor),
              ),
            )
          : CachedNetworkImage(
              imageUrl: image,
              width: double.infinity,
              height: double.infinity,
              fit: BoxFit.cover,
              errorWidget: (_, _, _) => ColoredBox(color: bg),
            ),
    );
  }
}

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/models/json_utils.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';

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
  });

  final String title;
  final int mid;
  final bool asTab;
  final bool grid;
  final bool showFeatured;
  final ValueChanged<Map<String, dynamic>> onItemTap;

  @override
  State<ModuleContentList> createState() => _ModuleContentListState();
}

class _ModuleContentListState extends State<ModuleContentList> {
  final _api = MobileApi.instance;
  final _search = TextEditingController();
  List<dynamic> _categories = const [];
  List<Map<String, dynamic>> _items = const [];
  int _category = 0;
  int _page = 1;
  int _total = 0;
  int _generation = 0;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String _keyword = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      final categories = await _api.fetchTypes(mid: widget.mid);
      if (!mounted) return;
      setState(() => _categories = categories);
    } catch (_) {
      // Keep the curated category available when category loading fails.
    }
    _load();
  }

  Future<void> _load({bool refresh = false}) async {
    if (refresh) {
      _page = 1;
      _hasMore = true;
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
      final result = switch (widget.mid) {
        2 => await _api.fetchNovelList(
          typeId: _category,
          keyword: _keyword,
          page: requestedPage,
          limit: 20,
        ),
        12 => await _api.fetchComicList(
          typeId: _category,
          keyword: _keyword,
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

  void _searchFor(String value) {
    _keyword = value.trim();
    _load(refresh: true);
  }

  void _selectCategory(int id) {
    if (_category == id && _keyword.isEmpty) return;
    _category = id;
    _keyword = '';
    _search.clear();
    _load(refresh: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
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
                    child: TextField(
                      controller: _search,
                      textInputAction: TextInputAction.search,
                      onSubmitted: _searchFor,
                      style: TextStyle(color: theme.colorScheme.onSurface),
                      decoration: InputDecoration(
                        hintText: '搜索${widget.title}',
                        prefixIcon: const Icon(Icons.search_rounded, size: 19),
                        filled: true,
                        fillColor: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : const Color(0xFFF2F3F5),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                onPressed: () {
                                  _search.clear();
                                  _searchFor('');
                                },
                                icon: const Icon(Icons.close_rounded, size: 18),
                              ),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _categoryChip(0, widget.showFeatured ? '精选' : '全部'),
                  for (final category in _categories)
                    _categoryChip(category.id, category.name),
                ],
              ),
            ),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _categoryChip(int id, String name) {
    final selected = _category == id;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(name),
        selected: selected,
        onSelected: (_) => _selectCategory(id),
        labelStyle: TextStyle(
          color: selected
              ? Colors.white
              : theme.colorScheme.onSurface.withValues(alpha: 0.85),
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        ),
        selectedColor: GlassPalette.accent,
        backgroundColor: isDark
            ? Colors.white.withValues(alpha: 0.08)
            : const Color(0xFFF2F3F5),
        side: BorderSide(
          color: selected
              ? GlassPalette.accent
              : (isDark
                    ? Colors.white.withValues(alpha: 0.12)
                    : const Color(0xFFE5E7EB)),
        ),
        showCheckmark: false,
      ),
    );
  }

  Widget _body() {
    if (_loading && _items.isEmpty) return const GlassLoading();
    if (_error != null && _items.isEmpty) {
      return GlassErrorView(
        message: _error!,
        onRetry: () => _load(refresh: true),
      );
    }
    if (_items.isEmpty) return GlassEmpty(message: '暂无${widget.title}数据');
    return RefreshIndicator(
      onRefresh: () => _load(refresh: true),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.extentAfter < 220 &&
              !_loadingMore &&
              _hasMore) {
            _page++;
            _load();
          }
          return false;
        },
        child: widget.grid ? _grid() : _list(),
      ),
    );
  }

  Widget _grid() => GridView.builder(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 3,
      mainAxisSpacing: 12,
      crossAxisSpacing: 10,
      childAspectRatio: 0.62,
    ),
    itemCount: _items.length,
    itemBuilder: (context, index) => _card(_items[index], grid: true),
  );

  Widget _list() => ListView.builder(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
    itemCount: _items.length,
    itemBuilder: (context, index) => _card(_items[index], grid: false),
  );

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
                  Expanded(child: _cover(image)),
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
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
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
                                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65),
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

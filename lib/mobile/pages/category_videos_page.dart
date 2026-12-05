import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/models/json_utils.dart';
import '../core/models/video.dart';
import '../core/navigation.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/poster_card.dart';
import '../widgets/state_views.dart';
import 'detail_page.dart';

/// 分类筛选条件。
class _Filters {
  String area = '';
  String year = '';
  String lang = '';
  String className = '';
  String sort = '';

  bool get isEmpty =>
      area.isEmpty &&
      year.isEmpty &&
      lang.isEmpty &&
      className.isEmpty &&
      sort.isEmpty;

  int get activeCount =>
      [area, year, lang, className, sort].where((e) => e.isNotEmpty).length;

  _Filters copy() {
    return _Filters()
      ..area = area
      ..year = year
      ..lang = lang
      ..className = className
      ..sort = sort;
  }
}

/// 独立分类片单页，由首页分类胶囊 / 榜单“全部”进入。
class CategoryVideosPage extends StatefulWidget {
  const CategoryVideosPage({
    super.key,
    required this.typeId,
    required this.typeName,
  });

  final int typeId;
  final String typeName;

  @override
  State<CategoryVideosPage> createState() => _CategoryVideosPageState();
}

class _CategoryVideosPageState extends State<CategoryVideosPage> {
  final MobileApi _api = MobileApi.instance;
  final ScrollController _controller = ScrollController();

  List<VideoItem> _items = const [];
  int _page = 0;
  int _pages = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  _Filters _filters = _Filters();
  Map<String, List<String>> _options = const {};
  bool _optionsLoaded = false;

  static const _sortOptions = <String, String>{
    '': '最新',
    'hot': '最热',
    'score': '评分',
    'comments': '评论',
  };

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
    _fetch(1);
    _loadOptions();
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    try {
      final data = await _api.fetchVodExtends(typeId: widget.typeId);
      if (!mounted) return;
      setState(() {
        _options = {
          'area': asList(data['area']).map((e) => e.toString()).toList(),
          'year': asList(data['year']).map((e) => e.toString()).toList(),
          'lang': asList(data['lang']).map((e) => e.toString()).toList(),
          'class': asList(data['class']).map((e) => e.toString()).toList(),
        };
        _optionsLoaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _optionsLoaded = true);
    }
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    final position = _controller.position;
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
      final result = _filters.isEmpty
          ? await _api.fetchClassify(
              typeId: widget.typeId,
              page: page,
              limit: 24,
            )
          : await _api.fetchClassifyFiltered(
              typeId: widget.typeId,
              page: page,
              limit: 24,
              area: _filters.area,
              year: _filters.year,
              lang: _filters.lang,
              className: _filters.className,
              sort: _filters.sort,
            );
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

  void _applyFilters(_Filters next) {
    setState(() => _filters = next);
    _fetch(1);
  }

  Future<void> _openFilters() async {
    final draft = _filters.copy();
    final applied = await showGlassSheet<bool>(
      context,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          return SizedBox(
            height: MediaQuery.of(context).size.height * 0.66,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      '筛选',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: GlassPalette.ink,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () {
                        setSheetState(
                          () => draft
                            ..area = ''
                            ..year = ''
                            ..lang = ''
                            ..className = ''
                            ..sort = '',
                        );
                      },
                      child: const Text('重置'),
                    ),
                  ],
                ),
                Expanded(
                  child: ListView(
                    children: [
                      _filterGroup(
                        '排序',
                        _sortOptions.entries
                            .map((e) => MapEntry(e.key, e.value))
                            .toList(),
                        draft.sort,
                        (value) => setSheetState(() => draft.sort = value),
                      ),
                      if (_options['class']?.isNotEmpty ?? false)
                        _filterGroup(
                          '类型',
                          _options['class']!
                              .map((e) => MapEntry(e, e))
                              .toList(),
                          draft.className,
                          (value) =>
                              setSheetState(() => draft.className = value),
                        ),
                      if (_options['area']?.isNotEmpty ?? false)
                        _filterGroup(
                          '地区',
                          _options['area']!.map((e) => MapEntry(e, e)).toList(),
                          draft.area,
                          (value) => setSheetState(() => draft.area = value),
                        ),
                      if (_options['year']?.isNotEmpty ?? false)
                        _filterGroup(
                          '年份',
                          _options['year']!.map((e) => MapEntry(e, e)).toList(),
                          draft.year,
                          (value) => setSheetState(() => draft.year = value),
                        ),
                      if (_options['lang']?.isNotEmpty ?? false)
                        _filterGroup(
                          '语言',
                          _options['lang']!.map((e) => MapEntry(e, e)).toList(),
                          draft.lang,
                          (value) => setSheetState(() => draft.lang = value),
                        ),
                      if (!_optionsLoaded)
                        const Padding(
                          padding: EdgeInsets.all(20),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: GradientButton(
                    label: '确定',
                    icon: Icons.check_rounded,
                    onTap: () => Navigator.of(context).pop(true),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (applied == true) _applyFilters(draft);
  }

  Widget _filterGroup(
    String title,
    List<MapEntry<String, String>> options,
    String selected,
    ValueChanged<String> onSelect,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 8),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: 0.72),
            ),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in options)
              GlassPill(
                label: option.value,
                selected: selected == option.key,
                compact: true,
                onTap: () => onSelect(option.key),
              ),
          ],
        ),
      ],
    );
  }

  String get _filterLabel {
    if (_filters.isEmpty) return '筛选';
    return '筛选 ${_filters.activeCount}';
  }

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      child: Column(
        children: [
          _buildTitleBar(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildTitleBar() {
    return Padding(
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
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.typeName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: GlassPalette.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _items.isEmpty ? '片单加载中' : '共 ${_items.length} 部已加载',
                  style: TextStyle(
                    fontSize: 11,
                    color: GlassPalette.inkFaint,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: GlassPill(
          label: _filterLabel,
          icon: Icons.tune_rounded,
          compact: true,
          selected: !_filters.isEmpty,
          onTap: _openFilters,
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const GlassLoading(label: '正在加载片单');
    }
    if (_error != null && _items.isEmpty) {
      return GlassErrorView(message: _error!, onRetry: () => _fetch(1));
    }
    if (_items.isEmpty) {
      return Column(
        children: [
          _buildFilterBar(),
          const Expanded(child: GlassEmpty(message: '该分类暂时没有片源')),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: () => _fetch(1),
      color: GlassPalette.accent,
      backgroundColor: const Color(0xFF0B1224),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 720
              ? 6
              : (constraints.maxWidth >= 560
                    ? 5
                    : (constraints.maxWidth >= 420 ? 4 : 3));
          return CustomScrollView(
            controller: _controller,
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(child: _buildFilterBar()),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 16,
                    childAspectRatio: 0.55,
                  ),
                  delegate: SliverChildBuilderDelegate((context, index) {
                    if (index >= _items.length) {
                      return const Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      );
                    }
                    return PosterCard(
                      item: _items[index],
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => VedioDetailPage(id: _items[index].id),
                        ),
                      ),
                    );
                  }, childCount: _items.length + (_loadingMore ? 2 : 0)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _filterGroup(
    String title,
    List<MapEntry<String, String>> options,
    String selected,
    ValueChanged<String> onSelect,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 8),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: 0.72),
            ),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in options)
              GlassPill(
                label: option.value,
                selected: selected == option.key,
                compact: true,
                onTap: () => onSelect(option.key),
              ),
          ],
        ),
      ],
    );
  }

  String get _filterLabel {
    if (_filters.isEmpty) return '筛选';
    return '筛选 ${_filters.activeCount}';
  }

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      child: _buildBody(),
    );
  }

  Widget _buildHeader() {
    return Padding(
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
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.typeName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: GlassPalette.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _items.isEmpty ? '片单加载中' : '共 ${_items.length} 部已加载',
                  style: TextStyle(
                    fontSize: 11,
                    color: GlassPalette.inkFaint,
                  ),
                ),
              ],
            ),
          ),
          GlassPill(
            label: _filterLabel,
            icon: Icons.tune_rounded,
            compact: true,
            selected: !_filters.isEmpty,
            onTap: _openFilters,
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const GlassLoading(label: '正在加载片单');
    if (_error != null && _items.isEmpty) {
      return GlassErrorView(message: _error!, onRetry: () => _fetch(1));
    }
    if (_items.isEmpty) {
      return const GlassEmpty(message: '该分类暂时没有片源');
    }

    return RefreshIndicator(
      onRefresh: () => _fetch(1),
      color: GlassPalette.accent,
      backgroundColor: const Color(0xFF0B1224),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 720
              ? 6
              : (constraints.maxWidth >= 560
                    ? 5
                    : (constraints.maxWidth >= 420 ? 4 : 3));
          return GridView.builder(
            controller: _controller,
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 12,
              mainAxisSpacing: 16,
              childAspectRatio: 0.55,
            ),
            itemCount: _items.length + (_loadingMore ? 2 : 0),
            itemBuilder: (context, index) {
              if (index >= _items.length) {
                return const Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                );
              }
              final video = _items[index];
              return PosterCard(
                video: video,
                onTap: () =>
                    openGlassPage(context, DetailPage(vodId: video.id)),
              );
            },
          );
        },
      ),
    );
  }
}

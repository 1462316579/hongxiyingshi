import 'package:flutter/material.dart';

import '../mobile/core/api/mobile_api.dart';
import '../mobile/core/app_config.dart';
import '../mobile/core/models/json_utils.dart';
import '../mobile/core/models/paged.dart';
import '../mobile/core/models/video.dart';
import 'pc_comic_detail_page.dart';
import 'pc_content_item.dart';
import 'pc_detail_page.dart';
import 'pc_novel_detail_page.dart';
import 'pc_theme.dart';
import 'pc_widgets.dart';

/// PC 分类页：后端视频分类 / 旧版内容类型，支持筛选 + 无限加载。
class PcBrowsePage extends StatefulWidget {
  const PcBrowsePage({super.key, required this.title, this.typeId});

  final String title;
  final int? typeId;

  @override
  State<PcBrowsePage> createState() => _PcBrowsePageState();
}

class _PcBrowsePageState extends State<PcBrowsePage> {
  final MobileApi _api = MobileApi.instance;
  final ScrollController _scroll = ScrollController();
  final TextEditingController _keywordController = TextEditingController();

  static const int _limit = 24;

  PcContentKind get _kind =>
      widget.typeId != null ? PcContentKind.video : _kindFor(widget.title);

  bool get _isVideo => _kind == PcContentKind.video;
  bool get _isDrama => _kind == PcContentKind.drama;
  bool get _isNovel => _kind == PcContentKind.novel;
  bool get _isComic => _kind == PcContentKind.comic;

  int get _mid {
    if (_isDrama) return AppConfig.dramaMid;
    if (_isNovel) return AppConfig.novelMid;
    if (_isComic) return AppConfig.comicMid;
    return AppConfig.videoMid;
  }

  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;

  List<CategoryItem> _types = const [];
  int _selectedType = 0;
  int _page = 1;
  List<PcContentItem> _items = const [];

  // 剧集高级筛选（对齐 /v1/vod_extend_list + /v1/vod_extends）
  String _area = '';
  String _year = '';
  String _lang = '';
  String _className = '';
  String _sort = '';
  String _keyword = '';
  Map<String, List<String>> _options = const {};

  static const Map<String, String> _sortOptions = {
    '': '最新',
    'hot': '最热',
    'score': '评分',
    'comments': '评论',
  };

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _keywordController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final types = await _api
          .fetchTypes(mid: _mid)
          .catchError((_) => <CategoryItem>[]);
      _types = types;
      if (widget.typeId != null && widget.typeId! > 0) {
        _selectedType = widget.typeId!;
      } else {
        final matches = _matchingTypes();
        _selectedType = matches.isNotEmpty ? matches.first.id : 0;
      }
      if (_isVideo) await _loadOptions();
      final paged = await _fetchPage(1);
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

  Future<void> _loadOptions() async {
    try {
      final data = await _api.fetchVodExtends(typeId: _selectedType);
      if (!mounted) return;
      setState(() {
        _options = {
          'area': asList(data['area']).map((e) => e.toString()).toList(),
          'year': asList(data['year']).map((e) => e.toString()).toList(),
          'lang': asList(data['lang']).map((e) => e.toString()).toList(),
          'class': asList(data['class']).map((e) => e.toString()).toList(),
        };
      });
    } catch (_) {}
  }

  Future<Paged<PcContentItem>> _fetchPage(int page) async {
    final typeId = _selectedType;
    final keyword = _keyword.trim();

    if (_isVideo) {
      final result = _hasActiveFilters
          ? await _api.fetchClassifyFiltered(
              typeId: typeId,
              page: page,
              limit: _limit,
              area: _area,
              year: _year,
              lang: _lang,
              className: _className,
              sort: _sort,
            )
          : await _api.fetchClassify(typeId: typeId, page: page, limit: _limit);
      return Paged<PcContentItem>(
        items: result.items
            .map((v) => PcContentItem.fromVideo(v))
            .toList(growable: false),
        total: result.total,
        page: result.page,
        limit: result.limit,
        pages: result.pages,
      );
    }

    if (_isDrama) {
      final result = await _api.fetchDramaList(
        typeId: typeId,
        keyword: keyword,
        page: page,
        limit: _limit,
      );
      return Paged<PcContentItem>(
        items: result.items
            .map((m) => PcContentItem.fromDrama(m))
            .where((v) => v.id > 0)
            .toList(growable: false),
        total: result.total,
        page: result.page,
        limit: result.limit,
        pages: result.pages,
      );
    }

    if (_isNovel) {
      final result = await _api.fetchNovelList(
        typeId: typeId,
        keyword: keyword,
        page: page,
        limit: _limit,
      );
      return Paged<PcContentItem>(
        items: result.items
            .map((m) => PcContentItem.fromNovel(m))
            .where((v) => v.id > 0)
            .toList(growable: false),
        total: result.total,
        page: result.page,
        limit: result.limit,
        pages: result.pages,
      );
    }

    final result = await _api.fetchComicList(
      typeId: typeId,
      keyword: keyword,
      page: page,
      limit: _limit,
    );
    return Paged<PcContentItem>(
      items: result.items
          .map((m) => PcContentItem.fromComic(m))
          .where((v) => v.id > 0)
          .toList(growable: false),
      total: result.total,
      page: result.page,
      limit: result.limit,
      pages: result.pages,
    );
  }

  bool get _hasActiveFilters =>
      _area.isNotEmpty ||
      _year.isNotEmpty ||
      _lang.isNotEmpty ||
      _className.isNotEmpty ||
      _sort.isNotEmpty;

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 600) {
      _loadMore();
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _loading) return;
    setState(() => _loadingMore = true);
    try {
      final paged = await _fetchPage(_page + 1);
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

  Future<void> _reload({bool reset = true}) async {
    setState(() {
      _loading = true;
      if (reset) _items = const [];
    });
    try {
      final paged = await _fetchPage(1);
      if (!mounted) return;
      setState(() {
        _items = paged.items;
        _page = 1;
        _hasMore = paged.hasMore;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _hasMore = false;
      });
    }
  }

  Future<void> _applyType(int typeId) async {
    if (_selectedType == typeId) return;
    setState(() => _selectedType = typeId);
    if (_isVideo) await _loadOptions();
    await _reload();
  }

  void _applyFilter(String key, String value) {
    setState(() {
      switch (key) {
        case 'area':
          _area = value;
        case 'year':
          _year = value;
        case 'lang':
          _lang = value;
        case 'class':
          _className = value;
        case 'sort':
          _sort = value;
      }
    });
    _reload();
  }

  void _clearFilters() {
    setState(() {
      _area = '';
      _year = '';
      _lang = '';
      _className = '';
      _sort = '';
    });
    _reload();
  }

  void _applyKeyword() {
    setState(() => _keyword = _keywordController.text.trim());
    _reload();
  }

  List<CategoryItem> _matchingTypes() {
    if (_types.isEmpty) return const [];
    final keywords = _keywordsFor(widget.title);
    final result = _types
        .where((t) => keywords.any((k) => t.name.contains(k)))
        .toList(growable: false);
    if (result.isNotEmpty) return result;
    return _types.where((t) => t.isTopLevel).toList(growable: false);
  }

  List<String> _keywordsFor(String title) {
    switch (title) {
      case '剧集':
      case '电视剧':
        return const [
          '电视剧',
          '连续剧',
          '剧集',
          '国产剧',
          '欧美剧',
          '美剧',
          '韩剧',
          '日剧',
          '港剧',
          '台剧',
          '海外剧',
          '泰剧',
        ];
      case '电影':
        return const ['电影', '影片', '院线'];
      case '综艺':
        return const ['综艺', '真人秀', '晚会'];
      case '动漫':
        return const ['动漫', '动画', '番剧', '卡通'];
      case '短剧':
        return const ['短剧', '短视频'];
      case '小说':
        return const ['小说', '书'];
      case '漫画':
        return const ['漫画', '动漫', '国漫', '日漫'];
      default:
        return [title];
    }
  }

  void _open(PcContentItem item, {bool autoPlay = false}) {
    final page = switch (item.kind) {
      PcContentKind.novel => PcNovelDetailPage(
        artId: item.id,
        title: item.title,
        pic: item.pic,
      ),
      PcContentKind.comic => PcComicDetailPage(
        mangaId: item.id,
        title: item.title,
        pic: item.pic,
      ),
      PcContentKind.drama => PcDetailPage(
        vodId: item.id,
        drama: true,
        autoPlay: autoPlay,
      ),
      PcContentKind.video => PcDetailPage(vodId: item.id, autoPlay: autoPlay),
    };
    Navigator.of(
      context,
      rootNavigator: true,
    ).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final chips = <CategoryItem>[
      const CategoryItem(id: 0, name: '全部'),
      ..._matchingTypes(),
    ];

    return Scaffold(
      backgroundColor: PcColors.bg,
      body: CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 24, 32, 12),
              child: _Header(
                title: widget.title,
                count: _items.length,
                kind: _kind,
                keywordController: _keywordController,
                onSearch: _applyKeyword,
                onClearKeyword: () {
                  _keywordController.clear();
                  _keyword = '';
                  _reload();
                },
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 0, 32, 8),
              child: _FilterBar(
                typeChips: chips,
                selectedType: _selectedType,
                onTypeSelected: _applyType,
                kind: _kind,
                sortOptions: _sortOptions,
                options: _options,
                selectedSort: _sort,
                selectedArea: _area,
                selectedYear: _year,
                selectedLang: _lang,
                selectedClass: _className,
                onFilter: _applyFilter,
                onClear: _clearFilters,
                hasActiveFilters: _hasActiveFilters,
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
                message: '没有找到相关内容，调整分类或筛选试试',
                icon: Icons.search_off_rounded,
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(32, 8, 32, 32),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 240,
                  mainAxisSpacing: 18,
                  crossAxisSpacing: 18,
                  childAspectRatio: 0.56,
                ),
                delegate: SliverChildBuilderDelegate((context, index) {
                  final item = _items[index];
                  return PcPosterCard(
                    item: item.toVideoItem(),
                    title: item.title,
                    subtitle: _subtitle(item),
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

  String _subtitle(PcContentItem item) {
    if (item.subtitle.isNotEmpty) return item.subtitle;
    if (item.remarks.isNotEmpty) return item.remarks;
    return switch (item.kind) {
      PcContentKind.video => '剧集',
      PcContentKind.drama => '短剧',
      PcContentKind.novel => '小说',
      PcContentKind.comic => '漫画',
    };
  }

  static PcContentKind _kindFor(String title) {
    return switch (title) {
      '短剧' => PcContentKind.drama,
      '小说' => PcContentKind.novel,
      '漫画' => PcContentKind.comic,
      _ => PcContentKind.video,
    };
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.count,
    required this.kind,
    required this.keywordController,
    required this.onSearch,
    required this.onClearKeyword,
  });

  final String title;
  final int count;
  final PcContentKind kind;
  final TextEditingController keywordController;
  final VoidCallback onSearch;
  final VoidCallback onClearKeyword;

  @override
  Widget build(BuildContext context) {
    final icon = switch (kind) {
      PcContentKind.drama => Icons.bolt_rounded,
      PcContentKind.novel => Icons.menu_book_rounded,
      PcContentKind.comic => Icons.image_rounded,
      PcContentKind.video => Icons.movie_rounded,
    };
    return Row(
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: Icon(icon, color: PcColors.accent),
        ),
        Text(
          title,
          style: const TextStyle(
            color: PcColors.text,
            fontSize: 30,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(width: 12),
        Text(
          '$count 个结果',
          style: const TextStyle(color: PcColors.textFaint, fontSize: 13),
        ),
        const Spacer(),
        if (kind != PcContentKind.video)
          SizedBox(
            width: 260,
            child: TextField(
              controller: keywordController,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: '搜索${title}...',
                isDense: true,
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                suffixIcon: AnimatedBuilder(
                  animation: keywordController,
                  builder: (context, _) => keywordController.text.isEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                          iconSize: 16,
                          onPressed: onClearKeyword,
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
              onSubmitted: (_) => onSearch(),
            ),
          ),
      ],
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.typeChips,
    required this.selectedType,
    required this.onTypeSelected,
    required this.kind,
    required this.sortOptions,
    required this.options,
    required this.selectedSort,
    required this.selectedArea,
    required this.selectedYear,
    required this.selectedLang,
    required this.selectedClass,
    required this.onFilter,
    required this.onClear,
    required this.hasActiveFilters,
  });

  final List<CategoryItem> typeChips;
  final int selectedType;
  final ValueChanged<int> onTypeSelected;
  final PcContentKind kind;
  final Map<String, String> sortOptions;
  final Map<String, List<String>> options;
  final String selectedSort;
  final String selectedArea;
  final String selectedYear;
  final String selectedLang;
  final String selectedClass;
  final void Function(String key, String value) onFilter;
  final VoidCallback onClear;
  final bool hasActiveFilters;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              '分类',
              style: TextStyle(
                color: PcColors.textSoft,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final c in typeChips)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _Chip(
                          label: c.name,
                          selected: selectedType == c.id,
                          onTap: () => onTypeSelected(c.id),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (kind == PcContentKind.video) ...[
          const SizedBox(height: 8),
          _FilterGroup(
            label: '排序',
            value: selectedSort,
            options: sortOptions,
            onSelected: (v) => onFilter('sort', v),
          ),
          _FilterGroup(
            label: '地区',
            value: selectedArea,
            options: _withAll(options['area'] ?? const []),
            onSelected: (v) => onFilter('area', v),
          ),
          _FilterGroup(
            label: '年份',
            value: selectedYear,
            options: _withAll(options['year'] ?? const []),
            onSelected: (v) => onFilter('year', v),
          ),
          _FilterGroup(
            label: '语言',
            value: selectedLang,
            options: _withAll(options['lang'] ?? const []),
            onSelected: (v) => onFilter('lang', v),
          ),
          _FilterGroup(
            label: '类型',
            value: selectedClass,
            options: _withAll(options['class'] ?? const []),
            onSelected: (v) => onFilter('class', v),
          ),
          if (hasActiveFilters) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onClear,
                icon: const Icon(Icons.filter_alt_off_rounded, size: 16),
                label: const Text('清除筛选'),
              ),
            ),
          ],
        ],
      ],
    );
  }

  Map<String, String> _withAll(List<String> options) {
    return {'': '全部', for (final o in options) o: o};
  }
}

class _FilterGroup extends StatelessWidget {
  const _FilterGroup({
    required this.label,
    required this.value,
    required this.options,
    required this.onSelected,
  });

  final String label;
  final String value;
  final Map<String, String> options;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    if (options.length <= 1) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            child: Text(
              label,
              style: const TextStyle(color: PcColors.textFaint, fontSize: 12),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final entry in options.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: _Chip(
                        label: entry.value,
                        selected: value == entry.key,
                        onTap: () => onSelected(entry.key),
                        compact: true,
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
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.compact = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 9 : 12,
          vertical: compact ? 4 : 7,
        ),
        decoration: BoxDecoration(
          color: selected
              ? PcColors.accent.withValues(alpha: 0.16)
              : PcColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected
                ? PcColors.accent.withValues(alpha: 0.5)
                : PcColors.line,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? PcColors.accent : PcColors.textSoft,
            fontSize: compact ? 11.5 : 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../core/app_config.dart';
import '../core/api/mobile_api.dart';
import '../core/models/video.dart';
import '../core/navigation.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/poster_card.dart';
import '../widgets/state_views.dart';
import 'detail_page.dart';
import 'drama_page.dart';

class CategoriesPage extends StatefulWidget {
  const CategoriesPage({super.key});

  @override
  State<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<CategoriesPage>
    with AutomaticKeepAliveClientMixin {
  final MobileApi _api = MobileApi.instance;
  final ScrollController _gridController = ScrollController();

  List<CategoryItem> _types = const [];
  CategoryItem? _selected;
  List<VideoItem> _items = const [];
  int _page = 0;
  int _pages = 0;
  bool _loadingTypes = true;
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  Map<String, List<String>> _extendOptions = const {};
  String _selectedArea = '全部';
  String _selectedLang = '全部';
  String _selectedYear = '全部';
  String _selectedClass = '全部';
  String _selectedSort = 'new';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _gridController.addListener(_onScroll);
    _loadTypes();
  }

  @override
  void dispose() {
    _gridController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_gridController.hasClients) return;
    final position = _gridController.position;
    if (position.pixels >= position.maxScrollExtent - 320) {
      _loadMore();
    }
  }

  Future<void> _loadTypes() async {
    setState(() {
      _loadingTypes = true;
      _error = null;
    });
    try {
      final types =
          [
                ...await _api.fetchTypes(mid: AppConfig.videoMid),
                ...await _api.fetchTypes(mid: AppConfig.dramaMid),
              ]
              .map(
                (item) => item.mid == AppConfig.dramaMid
                    ? CategoryItem(
                        id: item.id,
                        name: item.name,
                        en: item.en,
                        parentId: item.parentId,
                        mid: AppConfig.dramaMid,
                      )
                    : item,
              )
              .toList(growable: false);
      if (!mounted) return;
      final selectable = types.where((item) => item.name.isNotEmpty).toList();
      setState(() {
        _types = types;
        _loadingTypes = false;
        _selected = selectable.isEmpty ? null : selectable.first;
      });
      final selected = _selected;
      if (selected != null) {
        await _fetchExtends(selected.id);
        if (!mounted || _selected?.id != selected.id) return;
        await _fetch(selected.id, page: 1);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingTypes = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _fetch(int typeId, {required int page}) async {
    if (_selected?.id != typeId) return;
    if (page == 1) {
      setState(() {
        _loading = true;
        _error = null;
        _items = const [];
        _page = 0;
        _pages = 0;
      });
    } else {
      setState(() => _loadingMore = true);
    }

    try {
      final sort = _selectedSort == 'new' ? '' : _selectedSort;
      final isDrama = _selected?.mid == AppConfig.dramaMid;
      final result = isDrama
          ? await _api.fetchDramaList(typeId: typeId, page: page, limit: 18)
          : await _api.fetchClassifyFiltered(
              typeId: typeId,
              page: page,
              limit: 18,
              area: _selectedArea == '全部' ? '' : _selectedArea,
              lang: _selectedLang == '全部' ? '' : _selectedLang,
              year: _selectedYear == '全部' ? '' : _selectedYear,
              className: _selectedClass == '全部' ? '' : _selectedClass,
              sort: sort,
            );
      if (!mounted) return;
      if (_selected?.id != typeId) return;
      setState(() {
        final items = isDrama
            ? (result as dynamic).items
                  .map<VideoItem>(
                    (item) => VideoItem.fromJson(item as Map<String, dynamic>),
                  )
                  .toList(growable: false)
            : (result as dynamic).items as List<VideoItem>;
        _items = page == 1 ? items : [..._items, ...items];
        _page = result.page;
        _pages = result.pages;
        _loading = false;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      if (_selected?.id != typeId) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || _selected == null) return;
    if (_pages > 0 && _page >= _pages) return;
    await _fetch(_selected!.id, page: _page + 1);
  }

  void _select(CategoryItem type) {
    if (_selected?.id == type.id) return;
    setState(() {
      _selected = type;
      _extendOptions = const {};
      _selectedArea = '全部';
      _selectedLang = '全部';
      _selectedYear = '全部';
      _selectedClass = '全部';
      _selectedSort = 'new';
    });
    _fetch(type.id, page: 1);
    _fetchExtends(type.id);
  }

  Future<void> _fetchExtends(int typeId) async {
    if (_selected?.mid == AppConfig.dramaMid) {
      if (mounted) setState(() => _extendOptions = const {});
      return;
    }
    try {
      final data = await _api.fetchVodExtends(typeId: typeId);
      if (!mounted || _selected?.id != typeId) return;
      final options = <String, List<String>>{};
      for (final key in ['area', 'class', 'lang', 'year']) {
        final value = data[key];
        final values = value is List
            ? value
                  .map((item) => item.toString().trim())
                  .where((item) => item.isNotEmpty)
                  .toList()
            : <String>[];
        if (values.isNotEmpty) options[key] = values;
      }
      setState(() => _extendOptions = options);
    } catch (_) {
      if (!mounted) return;
      setState(() => _extendOptions = const {});
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return _buildBody();
  }

  Widget _buildBody() {
    if (_loadingTypes) return const GlassLoading(label: '正在加载分类');
    if (_error != null && _types.isEmpty) {
      return GlassErrorView(message: _error!, onRetry: _loadTypes);
    }
    if (_types.isEmpty) {
      return const GlassEmpty(message: '暂无可用分类', icon: Icons.category_outlined);
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 88,
          child: LiquidGlass(
            radius: 16,
            blur: 10,
            margin: const EdgeInsets.fromLTRB(6, 0, 4, 0),
            padding: const EdgeInsets.all(4),
            child: _buildRail(),
          ),
        ),
        Expanded(
          child: Column(
            children: [
              _buildExtendSelector(),
              Expanded(child: _buildGridArea()),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildExtendSelector() {
    Widget selector(
      String key,
      String selected,
      List<String> options,
      ValueChanged<String> onChanged,
    ) {
      final values = key == 'sort'
          ? options
          : ['全部', ...options.where((value) => value != '全部')];
      return SizedBox(
        height: 34,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final value in values) ...[
                if (value != values.first) const SizedBox(width: 6),
                GestureDetector(
                  onTap: () => onChanged(value),
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    decoration: BoxDecoration(
                      color: selected == value
                          ? GlassPalette.accentDeep
                          : Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected == value
                            ? GlassPalette.accentDeep
                            : Colors.white.withValues(alpha: 0.16),
                      ),
                    ),
                    child: Text(
                      value,
                      style: TextStyle(
                        fontSize: 12,
                        color: selected == value
                            ? Colors.white
                            : GlassPalette.inkSoft,
                        fontWeight: selected == value
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    Widget row(String key, String selected, ValueChanged<String> onChanged) {
      final options = _extendOptions[key];
      if (options == null || options.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: selector(key, selected, options, (value) {
          onChanged(value);
          if (_selected != null) _fetch(_selected!.id, page: 1);
        }),
      );
    }

    const sorts = <(String, String)>[
      ('new', '最新'),
      ('hot', '最热'),
      ('score', '高分'),
      ('comments', '评论最多'),
    ];
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return LiquidGlass(
      radius: 16,
      blur: 10,
      margin: const EdgeInsets.fromLTRB(6, 0, 10, 4),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 2),
      tint: isDark ? const Color(0x331A2035) : Colors.white.withValues(alpha: 0.78),
      borderColor: isDark ? Colors.white.withValues(alpha: 0.10) : GlassPalette.glassBorder,
      child: Column(
        children: [
          row(
            'area',
            _selectedArea,
            (value) => setState(() => _selectedArea = value),
          ),
          row(
            'class',
            _selectedClass,
            (value) => setState(() => _selectedClass = value),
          ),
          row(
            'lang',
            _selectedLang,
            (value) => setState(() => _selectedLang = value),
          ),
          row(
            'year',
            _selectedYear,
            (value) => setState(() => _selectedYear = value),
          ),
          selector(
            'sort',
            _selectedSort,
            sorts.map((entry) => entry.$2).toList(),
            (label) {
              final sort = sorts.firstWhere((entry) => entry.$2 == label).$1;
              setState(() => _selectedSort = sort);
              if (_selected != null) _fetch(_selected!.id, page: 1);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildRail() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 120),
      itemCount: _types.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final type = _types[index];
        final selected = type.id == _selected?.id;
        return GestureDetector(
          onTap: () => _select(type),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(GlassPalette.radiusSm),
              gradient: selected
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        GlassPalette.accent.withValues(alpha: 0.26),
                        GlassPalette.violet.withValues(alpha: 0.2),
                      ],
                    )
                  : null,
              color: selected ? null : Colors.white.withValues(alpha: 0.05),
              border: Border.all(
                color: selected
                    ? GlassPalette.accent.withValues(alpha: 0.5)
                    : Colors.white.withValues(alpha: 0.08),
              ),
            ),
            child: Text(
              type.name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                height: 1.3,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? GlassPalette.accent : GlassPalette.inkSoft,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildGridArea() {
    final type = _selected;
    if (type == null) {
      return const GlassEmpty(message: '请选择左侧分类');
    }

    if (_loading) return const GlassLoading(label: '正在加载片单');

    if (_error != null && _items.isEmpty) {
      return GlassErrorView(
        message: _error!,
        onRetry: () => _fetch(type.id, page: 1),
      );
    }

    if (_items.isEmpty) {
      return GlassEmpty(
        message: '「${type.name}」暂时没有片源',
        icon: Icons.video_library_outlined,
      );
    }

    return RefreshIndicator(
      onRefresh: () => _fetch(type.id, page: 1),
      color: GlassPalette.accent,
      backgroundColor: Colors.transparent,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 560
              ? 4
              : (constraints.maxWidth >= 330 ? 3 : 2);
          return GridView.builder(
            controller: _gridController,
            padding: const EdgeInsets.fromLTRB(8, 2, 18, 120),
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 10,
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
              final isDrama =
                  video.typeId == AppConfig.dramaMid ||
                  (_selected?.mid == AppConfig.dramaMid);
              return PosterCard(
                video: video,
                onTap: () => openGlassPage(
                  context,
                  isDrama
                      ? DramaDetailPage(vodId: video.id)
                      : DetailPage(vodId: video.id),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

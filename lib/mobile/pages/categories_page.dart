import 'package:flutter/material.dart';

import '../core/app_config.dart';
import '../core/filter_options.dart';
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
    if (!_gridController.hasClients || _loading || _loadingMore) return;
    if (_pages > 0 && _page >= _pages) return;
    final position = _gridController.position;
    if (position.maxScrollExtent <= 0 ||
        position.pixels >= position.maxScrollExtent - 600) {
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
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _selected?.id == typeId) _onScroll();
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
        Expanded(child: _buildGridArea()),
      ],
    );
  }

  Widget _buildExtendSelector() {
    if (_selected?.mid == AppConfig.dramaMid) return const SizedBox.shrink();

    const sorts = kVodSortOptions;

    bool chipActive(String selected, String value) =>
        selected == value && value != '全部';

    Widget filterGroup(
      StateSetter setSheetState,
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
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in options)
                GlassPill(
                  label: option.value,
                  selected: chipActive(selected, option.key),
                  compact: true,
                  onTap: () => onSelect(option.key),
                ),
            ],
          ),
        ],
      );
    }

    List<MapEntry<String, String>> allOptions(List<String> options) => [
      const MapEntry('全部', '全部'),
      for (final option in options.where((e) => e != '全部'))
        MapEntry(option, option),
    ];

    void apply(StateSetter setSheetState, VoidCallback mutate) {
      setSheetState(mutate);
      setState(() {});
      if (_selected != null) _fetch(_selected!.id, page: 1);
    }

    Future<void> openFilterSheet() async {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) => StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(sheetContext).size.height * 0.66,
                ),
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        const Text(
                          '全部筛选',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () => apply(setSheetState, () {
                            _selectedArea = '全部';
                            _selectedClass = '全部';
                            _selectedLang = '全部';
                            _selectedYear = '全部';
                            _selectedSort = 'new';
                          }),
                          child: const Text('重置'),
                        ),
                      ],
                    ),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          filterGroup(
                            setSheetState,
                            '排序',
                            [
                              for (final entry in sorts)
                                MapEntry(entry.$1, entry.$2),
                            ],
                            _selectedSort,
                            (value) => apply(
                              setSheetState,
                              () => _selectedSort = value,
                            ),
                          ),
                          if ((_extendOptions['class'] ?? []).isNotEmpty)
                            filterGroup(
                              setSheetState,
                              '类型',
                              allOptions(_extendOptions['class']!),
                              _selectedClass,
                              (value) => apply(
                                setSheetState,
                                () => _selectedClass = value,
                              ),
                            ),
                          if ((_extendOptions['area'] ?? []).isNotEmpty)
                            filterGroup(
                              setSheetState,
                              '地区',
                              allOptions(_extendOptions['area']!),
                              _selectedArea,
                              (value) => apply(
                                setSheetState,
                                () => _selectedArea = value,
                              ),
                            ),
                          if ((_extendOptions['year'] ?? []).isNotEmpty)
                            filterGroup(
                              setSheetState,
                              '年份',
                              allOptions(_extendOptions['year']!),
                              _selectedYear,
                              (value) => apply(
                                setSheetState,
                                () => _selectedYear = value,
                              ),
                            ),
                          if ((_extendOptions['lang'] ?? []).isNotEmpty)
                            filterGroup(
                              setSheetState,
                              '语言',
                              allOptions(_extendOptions['lang']!),
                              _selectedLang,
                              (value) => apply(
                                setSheetState,
                                () => _selectedLang = value,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('确定'),
                        onPressed: () => Navigator.of(sheetContext).pop(),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    }

    final activeLabels = <String>[
      if (_selectedClass != '全部') _selectedClass,
      if (_selectedArea != '全部') _selectedArea,
      if (_selectedYear != '全部') _selectedYear,
      if (_selectedLang != '全部') _selectedLang,
      if (_selectedSort != 'new')
        sorts
            .firstWhere(
              (entry) => entry.$1 == _selectedSort,
              orElse: () => (_selectedSort, _selectedSort),
            )
            .$2,
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 10, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              activeLabels.isEmpty ? '全部' : activeLabels.join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
          ),
          TextButton.icon(
            icon: const Icon(Icons.filter_list_rounded, size: 18),
            label: Text(
              activeLabels.isEmpty ? '筛选' : '筛选 ${activeLabels.length}',
            ),
            onPressed: openFilterSheet,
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
      return RefreshIndicator(
        onRefresh: () => _fetch(type.id, page: 1),
        color: GlassPalette.accent,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            _buildExtendSelector(),
            const SizedBox(height: 120),
            GlassErrorView(
              message: _error!,
              onRetry: () => _fetch(type.id, page: 1),
            ),
          ],
        ),
      );
    }

    if (_items.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _fetch(type.id, page: 1),
        color: GlassPalette.accent,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            _buildExtendSelector(),
            const SizedBox(height: 120),
            GlassEmpty(
              message: '「${type.name}」暂时没有片源',
              icon: Icons.video_library_outlined,
            ),
          ],
        ),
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
          return CustomScrollView(
            controller: _gridController,
            cacheExtent: 800,
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(child: _buildExtendSelector()),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(8, 2, 18, 120),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 16,
                    childAspectRatio: 0.55,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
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
                    childCount: _items.length + (_loadingMore ? 2 : 0),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'login_page.dart';

import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:share_plus/share_plus.dart';
import 'package:castscreen/castscreen.dart';

import '../reference/page/models/vlc_video_controller.dart';

import '../core/api/mobile_api.dart';
import '../core/filter_options.dart';
import '../core/media_control_service.dart';
import '../core/session.dart';
import '../reference/services/download_manager.dart';
import '../reference/models/user_model.dart' as legacy_user;
import '../core/models/json_utils.dart';
import '../core/models/paged.dart';
import '../core/models/video.dart';
import '../core/navigation.dart';
import '../reference/models/ads_model.dart';
import '../core/app_config.dart';
import '../reference/ads/ads_config.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/poster_card.dart';
import '../widgets/state_views.dart';
import '../widgets/app_loading_gif.dart';
import '../widgets/drama_speed.dart';
import '../utils/sniff_webview.dart';
import 'module_search_page.dart';
import 'drama_player_page.dart';

part 'drama_detail_page.dart';

Color _parseDanmakuColor(String? colorStr) {
  final raw = (colorStr ?? '').trim();
  if (raw.isEmpty) return Colors.white;
  try {
    if (raw.startsWith('#')) {
      final hex = raw.substring(1);
      if (hex.length == 6) return Color(int.parse('FF$hex', radix: 16));
      if (hex.length == 8) return Color(int.parse(hex, radix: 16));
    }
    final n = int.tryParse(raw);
    if (n != null) return Color(0xFF000000 | (n & 0xFFFFFF));
  } catch (_) {}
  return Colors.white;
}

DanmakuItemType _parseDanmakuType(dynamic mode, dynamic position) {
  final p = (position ?? '').toString();
  if (p == 'top') return DanmakuItemType.top;
  if (p == 'bottom') return DanmakuItemType.bottom;
  final m = mode is int ? mode : int.tryParse(mode?.toString() ?? '');
  if (m == 1) return DanmakuItemType.top;
  if (m == 2) return DanmakuItemType.bottom;
  return DanmakuItemType.scroll;
}

Future<ResolvedPlay> _resolveDramaPlayUrl(
  BuildContext context, {
  required MobileApi api,
  required String rawUrl,
  required PlaySource source,
}) async {
  final raw = rawUrl.trim().replaceAll(r'\/', '/');
  final needsParse = source.needsParse;
  final from = source.code.isNotEmpty ? source.code : source.show;
  final parseUrl = source.parseUrl.trim();

  // 所有解析通过后端完成：不在客户端本地嗅探/抓页。
  try {
    final resolved = await resolveWithSniff(
      context,
      api: api,
      rawUrl: raw,
      customParseUrl: parseUrl.isNotEmpty ? parseUrl : null,
      needsParse: needsParse,
      from: from,
      module: 'drama',
      mid: 13,
    );
    final v = (resolved ?? '').trim();
    if (isValidPlayUrl(v)) return ResolvedPlay(url: v);
  } catch (_) {}

  try {
    final parsed = await api.resolvePlayDetailed(
      raw,
      customParseUrl: parseUrl.isNotEmpty ? parseUrl : null,
      needsParse: true,
      from: from,
      module: 'drama',
      mid: 13,
    );
    final u = parsed.url.trim();
    if (isValidPlayUrl(u)) return parsed;
  } catch (_) {}

  if (isValidPlayUrl(raw)) return ResolvedPlay(url: raw);
  return const ResolvedPlay();
}

/// 短剧模块：分类、搜索、分页列表与短剧详情。
class DramaPage extends StatefulWidget {
  const DramaPage({
    super.key,
    this.asTab = false,
    this.tabActive = true,
    this.onFeedModeChanged,
  });

  final bool asTab;
  final bool tabActive;
  final ValueChanged<bool>? onFeedModeChanged;

  @override
  State<DramaPage> createState() => _DramaPageState();
}

class _DramaListCache {
  const _DramaListCache({required this.items, required this.page});
  final List<Map<String, dynamic>> items;
  final int page;
}

class _DramaPageState extends State<DramaPage> {
  final _api = MobileApi.instance;
  final PageController _feedController = PageController();
  final ScrollController _categoryScrollController = ScrollController();
  late Future<List<dynamic>> _categoriesFuture;
  List<Map<String, dynamic>> _items = const [];
  int _selectedCategory = 0;
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  String _keyword = '';
  String? _error;
  int _generation = 0;
  final _random = Random();
  int _activeIndex = 0;
  int _recommendationGeneration = 0;
  final Map<int, VideoDetail> _recommendedDetails = {};
  final Map<int, int> _recommendedEpisodes = {};
  final Map<int, int> _recommendedSources = {};
  final Map<int, int> _recommendedPositions = {};
  bool _detailOpen = false;
  int _feedSwipeCount = 0;
  static const int _drawAdInterval = 3; // 每隔3条内容插1条
  static const int _drawAdStart = 2; // 第2条后开始
  bool _adGateLocked = false;
  final Map<String, _DramaListCache> _listCache = {};

  bool get _drawAdEnabled => AdsManager.instance.hasDrawAd;

  bool _isDrawAdPage(int page) {
    if (!_drawAdEnabled) return false;
    if (_items.length <= _drawAdStart) return false;
    if (page < _drawAdStart) return false;
    return (page - _drawAdStart) % (_drawAdInterval + 1) == 0;
  }

  int _drawAdsBefore(int page) {
    if (!_drawAdEnabled ||
        _items.length <= _drawAdStart ||
        page <= _drawAdStart)
      return 0;
    final delta = page - _drawAdStart;
    return (delta ~/ (_drawAdInterval + 1)) +
        ((delta % (_drawAdInterval + 1) == 0) ? 0 : 1);
  }

  int _itemIndexFromPage(int page) {
    final idx = page - _drawAdsBefore(page);
    if (idx < 0) return 0;
    if (_items.isEmpty) return 0;
    if (idx >= _items.length) return _items.length - 1;
    return idx;
  }

  int _feedPageCount() {
    final n = _items.length;
    if (!_drawAdEnabled || n <= _drawAdStart) return n;
    final adCount = ((n - _drawAdStart - 1) ~/ _drawAdInterval) + 1;
    return n + adCount;
  }

  Map<String, List<String>> _extendOptions = {};
  String _selectedClass = '全部';
  String _selectedSort = 'new';
  String _selectedArea = '全部';
  String _selectedLang = '全部';
  String _selectedYear = '全部';

  bool _initialLoaded = false;

  @override
  void initState() {
    unawaited(AdsManager.instance.showInterstitialAd());
    unawaited(legacy_user.UserStore().loadWatchHistory());
    super.initState();
    if (widget.tabActive || !widget.asTab) {
      _categoriesFuture = _api.fetchTypes(mid: AppConfig.dramaMid);
      _initialLoaded = true;
      _load(refresh: true);
    } else {
      // 短剧分类懒加载：进入 tab 时再加载
      _categoriesFuture = Future.value(const <dynamic>[]);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _notifyFeedMode());
  }

  @override
  void didUpdateWidget(covariant DramaPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tabActive && !oldWidget.tabActive) {
      // 返回短剧页时保留当前列表和播放位置，避免从头开始
      if (!_initialLoaded || _items.isEmpty) {
        setState(() {
          _categoriesFuture = _api.fetchTypes(mid: AppConfig.dramaMid);
          _page = 1;
          _items = const [];
        });
        _load(refresh: true);
        _initialLoaded = true;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => _notifyFeedMode());
    }
  }

  @override
  void dispose() {
    _feedController.dispose();
    _categoryScrollController.dispose();
    super.dispose();
  }

  bool get _hasExtendFilter =>
      _selectedClass != '全部' ||
      _selectedSort != 'new' ||
      _selectedArea != '全部' ||
      _selectedLang != '全部' ||
      _selectedYear != '全部';

  Future<void> _fetchExtends() async {
    if (_selectedCategory <= 0) {
      if (mounted) setState(() => _extendOptions = {});
      return;
    }
    try {
      final res = await _api.fetchVodExtends(
        typeId: _selectedCategory,
        mid: AppConfig.dramaMid,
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

  String get _listCacheKey {
    final cls = _selectedClass == '全部' ? '' : _selectedClass;
    final area = _selectedArea == '全部' ? '' : _selectedArea;
    final year = _selectedYear == '全部' ? '' : _selectedYear;
    final lang = _selectedLang == '全部' ? '' : _selectedLang;
    return '${_selectedCategory}|${_keyword.trim()}|$cls|$area|$year|$lang|$_selectedSort|$_isFeedMode|$_hasExtendFilter';
  }

  Future<void> _load({bool refresh = false}) async {
    if (refresh) {
      _page = 1;
      _items = const [];
    }
    if (_loadingMore && !refresh) return;
    final generation = ++_generation;
    final page = _page;
    setState(() {
      _loading = page == 1;
      _loadingMore = page > 1;
      if (page == 1) _error = null;
    });
    try {
      try {
        await legacy_user.UserStore().loadWatchHistory();
      } catch (_) {}
      late final Paged<Map<String, dynamic>> result;
      if (!_isFeedMode && _hasExtendFilter) {
        result = await _api.fetchVodExtendList(
          typeId: _selectedCategory,
          mid: AppConfig.dramaMid,
          page: page,
          limit: 20,
          className: _selectedClass == '全部' ? '' : _selectedClass,
          area: _selectedArea == '全部' ? '' : _selectedArea,
          year: _selectedYear == '全部' ? '' : _selectedYear,
          lang: _selectedLang == '全部' ? '' : _selectedLang,
          sort: _selectedSort,
        );
      } else {
        result = await _api.fetchDramaList(
          typeId: _selectedCategory,
          keyword: _keyword,
          page: page,
          limit: 20,
        );
      }
      if (!mounted || generation != _generation) return;
      setState(() {
        final pageItems = [...result.items];
        if (page == 1 && _keyword.isEmpty && _isFeedMode)
          pageItems.shuffle(_random);
        _items = page == 1 ? pageItems : [..._items, ...pageItems];
        _loading = false;
        _loadingMore = false;
        _listCache[_listCacheKey] = _DramaListCache(items: _items, page: page);
      });
      if (page == 1 && result.items.isNotEmpty && _isFeedMode) {
        _activeIndex = 0;
        _recommendationGeneration++;
        _startRandomFeedAt(_activeIndex);
      }
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = error.toString();
      });
      showGlassMessage(context, '加载短剧失败：$error');
    }
  }

  void _resetExtends() {
    _selectedClass = '全部';
    _selectedSort = 'new';
    _selectedArea = '全部';
    _selectedLang = '全部';
    _selectedYear = '全部';
  }

  bool get _isFeedMode => _selectedCategory == 0 && _keyword.isEmpty;

  void _notifyFeedMode() {
    widget.onFeedModeChanged?.call(_isFeedMode);
  }

  @override
  Widget build(BuildContext context) {
    final feedMode = _isFeedMode;
    return Scaffold(
      // 推荐页纯黑背景（全屏播放器）；分类页跟随全局背景。
      backgroundColor: feedMode ? Colors.black : Colors.transparent,
      body: feedMode
          ? ColoredBox(color: Colors.black, child: _buildFeed(context))
          : AuroraBackground(child: _buildCategoryGrid(context)),
    );
  }

  Widget _buildFeed(BuildContext context) {
    // 短剧推荐是全屏播放器；顶部叠加分类/推荐栏，方便切换到分类筛选。
    final feed = _items.isEmpty && !_loading
        ? const GlassEmpty(message: '暂无短剧')
        : PageView.builder(
            controller: _feedController,
            scrollDirection: Axis.vertical,
            physics: _adGateLocked
                ? const NeverScrollableScrollPhysics()
                : const PageScrollPhysics(),
            itemCount: _feedPageCount(),
            onPageChanged: (page) {
              if (_isDrawAdPage(page)) {
                setState(() {
                  _adGateLocked = true;
                  _activeIndex = -1; // 暂停内容播放
                });
                return;
              }
              if (_adGateLocked) {
                setState(() => _adGateLocked = false);
              }
              final index = _itemIndexFromPage(page);
              final forward = index > _activeIndex;
              setState(() {
                if (forward) _recommendedPositions[index] = 0;
                _activeIndex = index;
                _recommendationGeneration++;
              });
              _startRandomFeedAt(index);
              if (index >= _items.length - 2 && !_loadingMore) {
                _page++;
                _load();
              }
            },
            itemBuilder: (context, page) {
              if (_isDrawAdPage(page)) {
                return _DrawFeedAdPage(
                  onUnlock: () {
                    if (mounted) setState(() => _adGateLocked = false);
                  },
                  onClose: () {
                    if (mounted) setState(() => _adGateLocked = false);
                    if (_feedController.hasClients) {
                      _feedController.nextPage(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOut,
                      );
                    }
                  },
                );
              }
              final index = _itemIndexFromPage(page);
              if (index >= _items.length) {
                return const Center(child: CircularProgressIndicator());
              }
              final item = _items[index];
              final id = asInt(
                item['vod_id'] ?? item['drama_id'] ?? item['id'],
              );
              return _DramaFeedCard(
                key: ValueKey('${item['vod_id'] ?? item['id']}:$index'),
                item: VideoItem.fromJson(item),
                api: _api,
                isActive:
                    index == _activeIndex && widget.tabActive && !_detailOpen,
                detail: _recommendedDetails[index],
                initialEpisodeIndex: _recommendedEpisodes[index] ?? 0,
                initialSourceIndex: _recommendedSources[index] ?? 0,
                initialPositionSeconds: _recommendedPositions[index] ?? 0,
                onPositionChanged: (pos) => _recommendedPositions[index] = pos,
                onNext: () {
                  if (index + 1 < _items.length && _feedController.hasClients) {
                    _recommendedPositions[index + 1] = 0;
                    _feedController.nextPage(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOut,
                    );
                  }
                },
                onOpen: (sourceIndex, episodeIndex, positionSeconds) async {
                  if (id <= 0) return;
                  final detail = _recommendedDetails[index];
                  _recommendedSources[index] = sourceIndex;
                  _recommendedEpisodes[index] = episodeIndex;
                  _recommendedPositions[index] = positionSeconds;
                  setState(() => _detailOpen = true);
                  final result = await Navigator.of(context)
                      .push<Map<String, dynamic>>(
                        MaterialPageRoute(
                          builder: (_) => DramaDetailPage(
                            vodId: id,
                            initialDetail: detail,
                            initialSourceIndex: sourceIndex,
                            initialEpisodeIndex: episodeIndex,
                            initialPositionSeconds: positionSeconds,
                          ),
                        ),
                      );
                  if (!mounted) return;
                  setState(() {
                    _detailOpen = false;
                    if (result != null) {
                      _recommendedSources[index] = asInt(
                        result['sourceIndex'],
                        sourceIndex,
                      );
                      _recommendedEpisodes[index] = asInt(
                        result['episodeIndex'],
                        episodeIndex,
                      );
                      _recommendedPositions[index] = asInt(
                        result['positionSeconds'],
                        positionSeconds,
                      );
                    }
                    _recommendationGeneration++;
                  });
                  if (_activeIndex == index) _startRandomFeedAt(index);
                },
              );
            },
          );
    return Stack(
      children: [
        Positioned.fill(child: feed),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Container(
            padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xAA000000), Color(0x00000000)],
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildTopBar(dark: true),
                _buildCategoryTabs(dark: true),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryGrid(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          _buildTopBar(dark: dark),
          _buildCategoryTabs(dark: dark),
          Expanded(
            child: _loading && _items.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      if (_selectedCategory > 0) _buildExtendSelector(),
                      const SizedBox(height: 120),
                      const GlassLoading(),
                    ],
                  )
                : _error != null && _items.isEmpty
                ? RefreshIndicator(
                    onRefresh: () async {
                      await _fetchExtends();
                      await _load(refresh: true);
                    },
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        if (_selectedCategory > 0) _buildExtendSelector(),
                        const SizedBox(height: 120),
                        GlassErrorView(
                          message: _error!,
                          onRetry: () => _load(refresh: true),
                        ),
                      ],
                    ),
                  )
                : _items.isEmpty
                ? RefreshIndicator(
                    onRefresh: () async {
                      await _fetchExtends();
                      await _load(refresh: true);
                    },
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        if (_selectedCategory > 0) _buildExtendSelector(),
                        const SizedBox(height: 120),
                        GlassEmpty(
                          message: _keyword.isEmpty ? '暂无短剧' : '没有找到相关短剧',
                        ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: () async {
                      await _fetchExtends();
                      await _load(refresh: true);
                    },
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (notification) {
                        if (notification.metrics.extentAfter < 320 &&
                            !_loadingMore &&
                            !_loading) {
                          _page++;
                          _load();
                        }
                        return false;
                      },
                      child: CustomScrollView(
                        cacheExtent: 800,
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          if (_selectedCategory > 0)
                            SliverToBoxAdapter(child: _buildExtendSelector()),
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                            sliver: SliverGrid(
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 3,
                                    mainAxisSpacing: 12,
                                    crossAxisSpacing: 10,
                                    childAspectRatio: 0.55,
                                  ),
                              delegate: SliverChildBuilderDelegate(
                                (context, index) {
                                  if (index >= _items.length) {
                                    return const Center(
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    );
                                  }
                                  final item = VideoItem.fromJson(
                                    _items[index],
                                  );
                                  return PosterCard(
                                    video: item,
                                    onTap: () => openGlassPage(
                                      context,
                                      DramaDetailPage(vodId: item.id),
                                    ),
                                  );
                                },
                                childCount:
                                    _items.length + (_loadingMore ? 1 : 0),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildExtendSelector() {
    if (_selectedCategory <= 0) return const SizedBox.shrink();

    final hasOptions = _extendOptions.values.any((v) => v.isNotEmpty);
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
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.72),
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
      _load(refresh: true);
    }

    Future<void> openFilterSheet() async {
      var draftArea = _selectedArea;
      var draftClass = _selectedClass;
      var draftLang = _selectedLang;
      var draftYear = _selectedYear;
      var draftSort = _selectedSort;
      final applied = await showGlassSheet<bool>(
        context,
        builder: (context) => StatefulBuilder(
          builder: (context, setSheetState) {
            void applyDraft(VoidCallback mutate) {
              setSheetState(mutate);
            }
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
                        onPressed: () => applyDraft(() {
                          draftArea = '全部';
                          draftClass = '全部';
                          draftLang = '全部';
                          draftYear = '全部';
                          draftSort = 'new';
                        }),
                        child: const Text('重置'),
                      ),
                    ],
                  ),
                  Expanded(
                    child: ListView(
                      children: [
                          filterGroup(
                            setSheetState,
                            '排序',
                            [
                              for (final entry in sorts)
                                MapEntry(entry.$1, entry.$2),
                            ],
                            draftSort,
                            (value) => applyDraft(() => draftSort = value),
                          ),
                          if ((_extendOptions['class'] ?? []).isNotEmpty)
                            filterGroup(
                              setSheetState,
                              '类型',
                              allOptions(_extendOptions['class']!),
                              draftClass,
                              (value) => applyDraft(() => draftClass = value),
                            ),
                          if ((_extendOptions['area'] ?? []).isNotEmpty)
                            filterGroup(
                              setSheetState,
                              '地区',
                              allOptions(_extendOptions['area']!),
                              draftArea,
                              (value) => applyDraft(() => draftArea = value),
                            ),
                          if ((_extendOptions['year'] ?? []).isNotEmpty)
                            filterGroup(
                              setSheetState,
                              '年份',
                              allOptions(_extendOptions['year']!),
                              draftYear,
                              (value) => applyDraft(() => draftYear = value),
                            ),
                          if ((_extendOptions['lang'] ?? []).isNotEmpty)
                            filterGroup(
                              setSheetState,
                              '语言',
                              allOptions(_extendOptions['lang']!),
                              draftLang,
                              (value) => applyDraft(() => draftLang = value),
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
      if (applied == true) {
        setState(() {
          _selectedArea = draftArea;
          _selectedClass = draftClass;
          _selectedLang = draftLang;
          _selectedYear = draftYear;
          _selectedSort = draftSort;
        });
        _load(refresh: true);
      }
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

    // Keep selector hidden only when there are no options at all (same as video behavior context),
    // but still show sort-capable filter when options exist.
    if (!hasOptions && activeLabels.isEmpty && _selectedSort == 'new') {
      // no-op: still render filter row for consistency? video shows when selected type exists.
    }

    final color = activeLabels.isEmpty
        ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.72)
        : const Color(0xFF2E76F5);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: openFilterSheet,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.tune_rounded, size: 18, color: color),
                if (activeLabels.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 260),
                    child: Text(
                      activeLabels.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar({required bool dark}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: GestureDetector(
        onTap: () => openGlassPage(
          context,
          const ModuleSearchPage(title: '短剧', mid: 13),
        ),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.dark
                ? Colors.white.withValues(alpha: 0.08)
                : const Color(0xFFF2F3F5),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              Icon(
                Icons.search_rounded,
                size: 20,
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.55),
              ),
              const SizedBox(width: 8),
              Text(
                '搜索短剧',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.45),
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryTabs({required bool dark}) {
    final fg = dark ? Colors.white : Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      height: 44,
      child: FutureBuilder<List<dynamic>>(
        future: _categoriesFuture,
        builder: (context, snapshot) {
          final categories = snapshot.data ?? const [];
          return ListView(
            controller: _categoryScrollController,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _feedCategory(0, '推荐', dark: dark, fg: fg),
              for (final category in categories)
                _feedCategory(category.id, category.name, dark: dark, fg: fg),
            ],
          );
        },
      ),
    );
  }

  legacy_user.WatchHistoryItem? _watchedDrama(int playId) {
    for (final h in legacy_user.UserStore().watchHistory) {
      if (h.mid == 13 && h.videoId == playId.toString()) return h;
    }
    return null;
  }

  (int sourceIndex, int episodeIndex, int positionSeconds) _pickDramaStart(
    VideoDetail detail,
    int playId,
  ) {
    final sources = detail.playSources
        .where((s) => s.episodes.isNotEmpty)
        .toList();
    if (sources.isEmpty) return (0, 0, 0);
    final watched = _watchedDrama(playId);
    if (watched != null) {
      var si = detail.playSources.indexWhere(
        (s) => s.code == watched.playFrom && s.episodes.isNotEmpty,
      );
      if (si < 0)
        si = detail.playSources.indexWhere((s) => s.episodes.isNotEmpty);
      si = si < 0 ? 0 : si;
      final maxEp = detail.playSources[si].episodes.length - 1;
      final ei = watched.episodeIndex.clamp(0, maxEp < 0 ? 0 : maxEp);
      return (si, ei, watched.positionSeconds);
    }
    final source = sources.first;
    final si = detail.playSources.indexOf(source);
    return (si < 0 ? 0 : si, 0, 0);
  }

  Future<void> _startRandomFeedAt(int index) async {
    if (!_isFeedMode) return;
    if (index < 0 || index >= _items.length) return;
    final generation = _recommendationGeneration;
    final playId = asInt(_items[index]['vod_id'] ?? _items[index]['id']);
    if (playId <= 0) return;

    Future<(int, int, int)> resolvePick(VideoDetail detail) async {
      var pick = _pickDramaStart(detail, playId);
      if (pick.$3 <= 0) {
        try {
          final server = await _api.fetchHistoryItem(
            vodId: playId,
            mid: 13,
            episodeIndex: pick.$2,
          );
          if (server != null && server.progress > 0) {
            var si = detail.playSources.indexWhere(
              (s) => s.code == server.playSource && s.episodes.isNotEmpty,
            );
            if (si < 0) si = pick.$1;
            final maxEp = detail.playSources[si].episodes.length - 1;
            final ei = server.episodeIndex.clamp(0, maxEp < 0 ? 0 : maxEp);
            pick = (si, ei, server.progress);
          }
        } catch (_) {}
      }
      return pick;
    }

    if (_recommendedDetails.containsKey(index)) {
      final detail = _recommendedDetails[index]!;
      if (detail.playSources.any((s) => s.episodes.isNotEmpty)) {
        final pick = await resolvePick(detail);
        if (!mounted || generation != _recommendationGeneration) return;
        setState(() {
          _recommendedSources[index] = pick.$1;
          _recommendedEpisodes[index] = pick.$2;
          _recommendedPositions[index] = pick.$3;
        });
        return;
      }
    }
    try {
      final detail = await _api.fetchDramaVideoDetail(playId);
      if (!mounted || generation != _recommendationGeneration) return;
      if (!detail.playSources.any((s) => s.episodes.isNotEmpty)) return;
      final pick = await resolvePick(detail);
      if (mounted && generation == _recommendationGeneration) {
        setState(() {
          _recommendedDetails[index] = detail;
          _recommendedEpisodes[index] = pick.$2;
          _recommendedSources[index] = pick.$1;
          _recommendedPositions[index] = pick.$3;
        });
      }
    } catch (_) {
      // Keep the poster visible if random recommendation playback cannot load.
    }
  }

  Widget _feedCategory(
    int id,
    String label, {
    required bool dark,
    required Color fg,
  }) => Padding(
    padding: const EdgeInsets.only(right: 16),
    child: InkWell(
      onTap: () async {
        if (_selectedCategory == id) return;
        setState(() {
          _selectedCategory = id;
          _page = 1;
          _activeIndex = 0;
          _resetExtends();
        });
        _notifyFeedMode();
        final key = _listCacheKey;
        final cached = _listCache[key];
        if (cached != null && cached.items.isNotEmpty) {
          setState(() {
            _items = cached.items;
            _page = cached.page;
            _loading = false;
            _loadingMore = false;
            _error = null;
          });
          unawaited(_fetchExtends());
          return;
        }
        setState(() {
          _items = const [];
        });
        // 内容优先加载，筛选项并行预加载
        unawaited(_fetchExtends());
        _load(refresh: true);
      },
      child: Center(
        child: Text(
          label,
          style: TextStyle(
            color: _selectedCategory == id ? fg : fg.withValues(alpha: 0.65),
            fontSize: 16,
            fontWeight: _selectedCategory == id
                ? FontWeight.bold
                : FontWeight.normal,
          ),
        ),
      ),
    ),
  );
}

class _DramaFeedCard extends StatefulWidget {
  const _DramaFeedCard({
    super.key,
    required this.item,
    required this.api,
    required this.onOpen,
    required this.isActive,
    required this.detail,
    required this.initialEpisodeIndex,
    required this.initialSourceIndex,
    this.initialPositionSeconds = 0,
    required this.onNext,
    this.onPositionChanged,
  });
  final VideoItem item;
  final MobileApi api;
  final void Function(int sourceIndex, int episodeIndex, int positionSeconds)
  onOpen;
  final bool isActive;
  final VideoDetail? detail;
  final int initialEpisodeIndex;
  final int initialSourceIndex;
  final int initialPositionSeconds;
  final VoidCallback onNext;
  final ValueChanged<int>? onPositionChanged;

  @override
  State<_DramaFeedCard> createState() => _DramaFeedCardState();
}

class _DramaFeedCardState extends State<_DramaFeedCard> {
  VlcVideoController? _controller;
  DanmakuController? _danmakuController;
  int _playGeneration = 0;
  bool _videoLoading = false;
  String? _videoError;
  bool _danmaku = true;
  bool _favorite = false;
  bool _liked = false;
  bool _busy = false;
  bool _showHeartAnim = false;
  Timer? _heartAnimTimer;
  int? _sourceIndexOverride;
  int? _episodeIndexOverride;
  int _lastHistorySaveSecond = -1;
  bool _isPlaying = false;
  bool _userPaused = false;
  final _speed = DramaSpeedController();
  bool _completionOpened = false;
  final _commentController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _speed.onSpeedChanged = _setSpeed;
    _restoreStatus();
    _syncPlayback();
  }

  @override
  void didUpdateWidget(covariant _DramaFeedCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final contentChanged =
        oldWidget.detail != widget.detail ||
        oldWidget.initialEpisodeIndex != widget.initialEpisodeIndex ||
        oldWidget.initialSourceIndex != widget.initialSourceIndex;
    if (contentChanged) {
      _sourceIndexOverride = null;
      _episodeIndexOverride = null;
      _completionOpened = false;
    }
    if (oldWidget.initialPositionSeconds != widget.initialPositionSeconds &&
        widget.initialPositionSeconds > 0) {
      final c = _controller;
      final pos = c?.value.position.inSeconds ?? 0;
      if (c != null && c.value.isInitialized && pos <= 2) {
        final seekTo = widget.initialPositionSeconds;
        unawaited(() async {
          await c.seekTo(Duration(seconds: seekTo));
          await Future<void>.delayed(const Duration(milliseconds: 1200));
          if (!mounted) return;
          final c2 = _controller;
          if (c2 == null || !c2.value.isInitialized) return;
          final p2 = c2.value.position.inSeconds;
          if (p2 < (seekTo - 5) && p2 < 5) {
            await c2.seekTo(Duration(seconds: seekTo));
          }
        }());
      }
    }
    if (contentChanged) {
      _syncPlayback();
      return;
    }
    if (oldWidget.isActive != widget.isActive) {
      if (widget.isActive) {
        final c = _controller;
        if (c != null && c.value.isInitialized) {
          if (!_userPaused) {
            c.play();
            if (mounted) setState(() => _isPlaying = true);
            if (_danmaku && _danmakuOn && !_clearScreen)
              _danmakuController?.resume();
          }
        } else {
          _syncPlayback();
        }
      } else {
        _controller?.pause();
        _danmakuController?.pause();
        _danmakuController?.clear();
        if (mounted) setState(() => _isPlaying = false);
      }
    }
  }

  @override
  void dispose() {
    _speed.onSpeedChanged = null;
    _speed.dispose();
    _heartAnimTimer?.cancel();
    _saveWatchProgress();
    _playGeneration++;
    _controller?.dispose();
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _setSpeed(double speed) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    try {
      await controller.setPlaybackSpeed(speed);
    } catch (_) {}
  }

  bool _memberAllowed() {
    if (!AdsConfig.memberMode) return true;
    if (!Session.instance.isLoggedIn) return false;
    final u = Session.instance.user;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if ((u?.endTime ?? 0) > now) return true;
    if ((u?.groupId ?? 0) > 1) return true;
    return false;
  }

  Future<void> _syncPlayback() async {
    if (!_memberAllowed()) {
      if (mounted) {
        setState(() {
          _videoLoading = false;
          _videoError = Session.instance.isLoggedIn
              ? '会员模式已开启，请先开通会员或观看广告获取会员'
              : '会员模式已开启，请先登录后观看';
        });
      }
      return;
    }
    final generation = ++_playGeneration;
    _completionOpened = false;
    final oldController = _controller;
    _controller = null;
    _isPlaying = false;
    _danmakuItems = const [];
    _lastDanmakuSecond = -1;
    _danmakuController?.clear();
    _danmakuController?.pause();
    if (oldController != null) {
      _saveWatchProgress(oldController);
      await oldController.disposeSafely();
    }
    if (!widget.isActive || !mounted) return;
    final detail = widget.detail;
    if (detail == null || detail.playSources.isEmpty) return;
    final sourceIndex = (_sourceIndexOverride ?? widget.initialSourceIndex)
        .clamp(0, detail.playSources.length - 1);
    final source = detail.playSources[sourceIndex];
    if (source.episodes.isEmpty) return;
    final episodeIndex = (_episodeIndexOverride ?? widget.initialEpisodeIndex)
        .clamp(0, source.episodes.length - 1);
    setState(() {
      _videoLoading = true;
      _videoError = null;
    });
    try {
      final resolvedPlay = await _resolveDramaPlayUrl(
        context,
        api: widget.api,
        rawUrl: source.episodes[episodeIndex].url,
        source: source,
      );
      final resolvedUrl = resolvedPlay.url.trim();
      if (!mounted || generation != _playGeneration) return;
      if (!isValidPlayUrl(resolvedUrl)) {
        setState(() {
          _videoLoading = false;
          _videoError = '播放失败';
          _resolvedPlayUrl = null;
        });
        return;
      }
      _resolvedPlayUrl = resolvedUrl;
      final controller = VlcVideoController();
      final seekTo = widget.initialPositionSeconds;
      try {
        await controller.open(
          resolvedUrl,
          headers: {
            'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/124.0 Mobile Safari/537.36',
            if (source.referer.isNotEmpty) 'Referer': source.referer,
            ...resolvedPlay.headers,
          },
          play: false,
          start: seekTo > 3 ? Duration(seconds: seekTo) : null,
        );
      } catch (_) {
        await controller.disposeSafely();
        rethrow;
      }
      if (!mounted || generation != _playGeneration) {
        await controller.disposeSafely();
        return;
      }
      controller.setLooping(false);
      controller.addListener(() => _onVideoChanged(controller));
      setState(() {
        _controller = controller;
        _videoLoading = false;
        _isPlaying = false;
        _userPaused = false;
      });
      _fetchDanmaku();
      await controller.setPlaybackSpeed(_speed.currentSpeed);
      if (seekTo > 0) {
        await controller.seekTo(Duration(seconds: seekTo));
      }
      // 自动播放（短剧）；仅在当前卡片仍激活时播放，避免切换后抢占。
      if (mounted &&
          generation == _playGeneration &&
          widget.isActive &&
          !_userPaused) {
        try {
          await controller.play();
          // 部分内核在 play 前 seek 无效，播放后再补一次，并多次重试兜底
          if (seekTo > 0) {
            await controller.seekTo(Duration(seconds: seekTo));
            unawaited(() async {
              for (final delayMs in const [400, 1200, 2500, 4500]) {
                await Future<void>.delayed(Duration(milliseconds: delayMs));
                if (!mounted || generation != _playGeneration) return;
                final c = _controller;
                if (c == null || !c.value.isInitialized) return;
                final pos = c.value.position.inSeconds;
                if (pos >= (seekTo - 3)) {
                  debugPrint(
                    '[Resume][drama-feed:${widget.detail?.item.id}] ok delay=${delayMs}ms target=${seekTo}s current=${pos}s',
                  );
                  return;
                }
                if (pos < 10 || pos < (seekTo - 10)) {
                  debugPrint(
                    '[Resume][drama-feed:${widget.detail?.item.id}] retry delay=${delayMs}ms target=${seekTo}s current=${pos}s',
                  );
                  try {
                    await c.seekTo(Duration(seconds: seekTo));
                  } catch (_) {}
                }
              }
            }());
          }
          if (mounted && generation == _playGeneration) {
            setState(() => _isPlaying = true);
          }
        } catch (_) {}
      }
      // 仅在有明确恢复进度时写入；避免打开即写 0 秒覆盖历史
      if (seekTo > 0) {
        unawaited(
          legacy_user.UserStore().addWatchHistory(
            legacy_user.WatchHistoryItem(
              mid: 13,
              videoId: widget.item.id.toString(),
              episodeIndex: episodeIndex,
              positionSeconds: seekTo,
              playFrom: source.code,
              timestamp: DateTime.now(),
              videoTitle: widget.item.name,
              videoCover: widget.item.pic,
            ),
          ),
        );
      }
    } catch (error) {
      final failedController = _controller;
      _controller = null;
      _isPlaying = false;
      await failedController?.disposeSafely();
      if (!mounted || generation != _playGeneration) return;
      setState(() {
        _videoLoading = false;
        _videoError = '播放失败';
      });
    }
  }

  void _saveWatchProgress([VlcVideoController? c]) {
    final controller = c ?? _controller;
    final detail = widget.detail;
    if (controller == null || detail == null || detail.playSources.isEmpty)
      return;
    final si = (_sourceIndexOverride ?? widget.initialSourceIndex).clamp(
      0,
      detail.playSources.length - 1,
    );
    final source = detail.playSources[si];
    if (source.episodes.isEmpty) return;
    final ei = (_episodeIndexOverride ?? widget.initialEpisodeIndex).clamp(
      0,
      source.episodes.length - 1,
    );
    final pos = controller.value.position.inSeconds;
    if (pos == _lastHistorySaveSecond) return;
    _lastHistorySaveSecond = pos;
    widget.onPositionChanged?.call(pos);
    // 避免刚开始播放时 0/1 秒覆盖已有进度
    if (pos <= 2) return;
    unawaited(
      legacy_user.UserStore().addWatchHistory(
        legacy_user.WatchHistoryItem(
          mid: 13,
          videoId: widget.item.id.toString(),
          episodeIndex: ei,
          positionSeconds: pos,
          playFrom: source.code,
          timestamp: DateTime.now(),
          videoTitle: widget.item.name,
          videoCover: widget.item.pic,
        ),
      ),
    );
    // 同步服务端历史（节流）
    if (pos % 15 == 0) {
      unawaited(
        MobileApi.instance
            .addHistory(
              vodId: widget.item.id,
              mid: 13,
              episodeIndex: ei,
              progress: pos,
              duration: controller.value.duration.inSeconds,
              playSource: source.code,
            )
            .catchError((_) {}),
      );
    }
  }

  void _onVideoChanged(VlcVideoController controller) {
    if (!mounted || !identical(controller, _controller)) return;
    if (controller.value.hasError) {
      controller.pause();
      if (_videoError != null && !_videoLoading) return;
      setState(() {
        _videoLoading = false;
        _isPlaying = false;
        _userPaused = false;
        _videoError = '播放失败';
      });
      return;
    }
    final playing = controller.value.isPlaying;
    final pos = controller.value.position.inSeconds;
    if (playing != _isPlaying) {
      setState(() => _isPlaying = playing);
      if (playing && _danmaku && _danmakuOn && !_clearScreen) {
        _danmakuController?.resume();
      } else {
        _danmakuController?.pause();
      }
    }
    _emitDanmakuForSecond(pos);
    if (pos - _lastHistorySaveSecond >= 5 || controller.value.isCompleted) {
      _saveWatchProgress(controller);
    }
    if (controller.value.isCompleted && !_completionOpened) {
      _completionOpened = true;
      _controller?.pause();
      _openDetail();
    }
  }

  Future<void> _restoreStatus() async {
    try {
      final values = await Future.wait<bool>([
        widget.api.isFavorite(widget.item.id, mid: AppConfig.dramaMid),
        widget.api.isLiked(widget.item.id, mid: AppConfig.dramaMid),
      ]);
      if (mounted) {
        setState(() {
          _favorite = values[0];
          _liked = values[1];
        });
      }
    } catch (_) {}
  }

  Future<void> _toggleFavorite() async {
    if (!Session.instance.isLoggedIn) {
      if (!mounted) return;
      LoginPage.open(context);
      return;
    }
    if (_busy) return;
    setState(() {
      _busy = true;
      _favorite = !_favorite;
    });
    try {
      await widget.api.toggleFavorite(
        vodId: widget.item.id,
        favorite: _favorite,
        mid: AppConfig.dramaMid,
      );
    } catch (_) {
      if (mounted) setState(() => _favorite = !_favorite);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleLike() async {
    if (!Session.instance.isLoggedIn) {
      if (!mounted) return;
      LoginPage.open(context);
      return;
    }
    if (_busy) return;
    setState(() {
      _busy = true;
      _liked = !_liked;
    });
    try {
      await widget.api.toggleLike(
        vodId: widget.item.id,
        like: _liked,
        mid: AppConfig.dramaMid,
      );
    } catch (_) {
      if (mounted) setState(() => _liked = !_liked);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  double _feedRate = 1.0;
  bool _clearScreen = false;
  bool _pipBusy = false;
  String? _resolvedPlayUrl;
  Device? _castDevice;

  // Danmaku settings (aligned with video player)
  bool _danmakuOn = true;
  double _danmakuOpacity = 1.0;
  double _danmakuArea = 1.0; // 0,0.25,0.5,0.75,1.0
  double _danmakuFontSize = 18.0;
  double _danmakuStrokeWidth = 1.0;
  double _danmakuDuration = 10.0;
  List<Map<String, dynamic>> _danmakuItems = const [];
  int _lastDanmakuSecond = -1;

  Future<void> _fetchDanmaku() async {
    try {
      final raw = await widget.api.fetchDanmaku(
        widget.item.id,
        episodeIndex: (_episodeIndexOverride ?? widget.initialEpisodeIndex),
        mid: AppConfig.dramaMid,
      );
      final items = <Map<String, dynamic>>[];
      for (final item in raw) {
        final text = (item['content'] ?? item['text'] ?? '').toString();
        if (text.trim().isEmpty) continue;
        final t = item['time'];
        final sec = t is num
            ? t.toInt()
            : int.tryParse(t?.toString() ?? '') ?? 0;
        items.add({
          'time': sec,
          'text': text,
          'color': _parseDanmakuColor(item['color']?.toString()),
          'type': _parseDanmakuType(item['mode'], item['position']),
          'sent': false,
        });
      }
      if (!mounted) return;
      setState(() {
        _danmakuItems = items;
        _lastDanmakuSecond = -1;
      });
    } catch (_) {
      if (!mounted) return;
      _danmakuItems = const [];
    }
  }

  void _emitDanmakuForSecond(int sec) {
    if (!_danmaku || !_danmakuOn || _clearScreen) return;
    final dc = _danmakuController;
    if (dc == null || sec == _lastDanmakuSecond) return;
    _lastDanmakuSecond = sec;
    for (final item in _danmakuItems) {
      if (item['sent'] == true) continue;
      final t = item['time'] as int? ?? 0;
      if (t != sec) continue;
      item['sent'] = true;
      final text = (item['text'] ?? '').toString();
      if (text.isEmpty) continue;
      try {
        dc.addDanmaku(
          DanmakuContentItem(
            text,
            color: (item['color'] as Color?) ?? Colors.white,
            type: (item['type'] as DanmakuItemType?) ?? DanmakuItemType.scroll,
          ),
        );
      } catch (_) {}
    }
  }

  void _syncDanmakuOption() {
    final dc = _danmakuController;
    if (dc == null) return;
    dc.updateOption(
      dc.option.copyWith(
        fontSize: _danmakuFontSize,
        duration: _danmakuDuration,
        strokeWidth: _danmakuStrokeWidth,
        lineHeight: _danmakuArea,
      ),
    );
    final canShow =
        _danmaku &&
        _danmakuOn &&
        !_clearScreen &&
        (_controller?.value.isPlaying ?? false);
    if (canShow) {
      dc.resume();
    } else {
      dc.pause();
    }
  }

  void _showDanmakuSettings() {
    final areaValues = [0.0, 0.25, 0.5, 0.75, 1.0];
    final areaLabels = ['0%', '1/4', '1/2', '3/4', '全屏'];
    final sizeValues = [16.0, 17.0, 18.0, 19.0, 20.0, 21.0];
    final sizeLabels = ['16', '17', '18', '19', '20', '21'];
    final strokeValues = [0.8, 1.0, 1.5];
    final strokeLabels = ['纤细', '适中', '粗体'];
    final speedValues = [18.0, 14.0, 10.0, 7.0, 5.0];
    final speedLabels = ['缓慢', '较慢', '适中', '较快', '极快'];
    int nearestIndex(List<double> values, double v) {
      int idx = 0;
      double minDiff = double.infinity;
      for (int i = 0; i < values.length; i++) {
        final d = (values[i] - v).abs();
        if (d < minDiff) {
          minDiff = d;
          idx = i;
        }
      }
      return idx;
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        double opacity = _danmakuOpacity;
        double areaValue = _danmakuArea;
        double sizeValue = _danmakuFontSize;
        double strokeValue = _danmakuStrokeWidth;
        double speedValue = _danmakuDuration;
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            Widget sliderRow(
              String label,
              double value,
              double min,
              double max,
              ValueChanged<double> onChanged, {
              String? suffix,
            }) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 80,
                      child: Text(
                        label,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(ctx).copyWith(
                          activeTrackColor: const Color(0xFFFF6B2C),
                          inactiveTrackColor: Colors.white24,
                          thumbColor: const Color(0xFFFF6B2C),
                          overlayColor: const Color(0x33FF6B2C),
                        ),
                        child: Slider(
                          value: value,
                          min: min,
                          max: max,
                          onChanged: onChanged,
                        ),
                      ),
                    ),
                    if (suffix != null)
                      Text(suffix, style: const TextStyle(color: Colors.white)),
                  ],
                ),
              );
            }

            Widget stepRow(
              String label,
              List<double> values,
              List<String> labels,
              double current,
              ValueChanged<double> onPick,
            ) {
              final idx = nearestIndex(values, current);
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 80,
                      child: Text(
                        label,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(ctx).copyWith(
                          activeTrackColor: const Color(0xFFFF6B2C),
                          inactiveTrackColor: Colors.white24,
                          thumbColor: const Color(0xFFFF6B2C),
                          overlayColor: const Color(0x33FF6B2C),
                        ),
                        child: Slider(
                          value: idx.toDouble(),
                          min: 0,
                          max: (values.length - 1).toDouble(),
                          divisions: values.length - 1,
                          onChanged: (v) => onPick(values[v.round()]),
                        ),
                      ),
                    ),
                    Text(
                      labels[idx],
                      style: const TextStyle(color: Colors.white),
                    ),
                  ],
                ),
              );
            }

            return Container(
              decoration: const BoxDecoration(
                color: Color(0xF21C1C1E),
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              padding: EdgeInsets.fromLTRB(
                20,
                10,
                20,
                16 + MediaQuery.of(ctx).padding.bottom,
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const Text(
                      '弹幕设置',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    stepRow('显示区域', areaValues, areaLabels, areaValue, (v) {
                      setSheet(() => areaValue = v);
                      setState(() => _danmakuArea = v);
                      _syncDanmakuOption();
                    }),
                    sliderRow('不透明度', opacity, 0.2, 1.0, (v) {
                      setSheet(() => opacity = v);
                      setState(() => _danmakuOpacity = v);
                      _syncDanmakuOption();
                    }, suffix: '${(opacity * 100).toInt()}%'),
                    stepRow('弹幕大小', sizeValues, sizeLabels, sizeValue, (v) {
                      setSheet(() => sizeValue = v);
                      setState(() => _danmakuFontSize = v);
                      _syncDanmakuOption();
                    }),
                    stepRow('弹幕粗细', strokeValues, strokeLabels, strokeValue, (
                      v,
                    ) {
                      setSheet(() => strokeValue = v);
                      setState(() => _danmakuStrokeWidth = v);
                      _syncDanmakuOption();
                    }),
                    stepRow('弹幕速度', speedValues, speedLabels, speedValue, (v) {
                      setSheet(() => speedValue = v);
                      setState(() => _danmakuDuration = v);
                      _syncDanmakuOption();
                    }),
                    const SizedBox(height: 8),
                    Center(
                      child: TextButton(
                        onPressed: () {
                          setSheet(() {
                            opacity = 1.0;
                            areaValue = 1.0;
                            sizeValue = 18.0;
                            strokeValue = 1.0;
                            speedValue = 10.0;
                          });
                          setState(() {
                            _danmakuOpacity = 1.0;
                            _danmakuArea = 1.0;
                            _danmakuFontSize = 18.0;
                            _danmakuStrokeWidth = 1.0;
                            _danmakuDuration = 10.0;
                          });
                          _syncDanmakuOption();
                        },
                        child: const Text(
                          '恢复默认',
                          style: TextStyle(
                            color: Color(0xFF8C9199),
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showSpeedMenu() {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    final options = <double>[0.75, 1.0, 1.25, 1.5, 2.0, 3.0];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        double current = _feedRate;
        bool danmakuOn = _danmakuOn;
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            Widget row({
              required IconData icon,
              required String title,
              Widget? trailing,
              VoidCallback? onTap,
            }) {
              return InkWell(
                onTap: onTap,
                child: SizedBox(
                  height: 52,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 22,
                        child: Icon(
                          icon,
                          color: const Color(0xFF1F2329),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: 16,
                            color: Color(0xFF1F2329),
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ),
                      if (trailing != null) trailing,
                    ],
                  ),
                ),
              );
            }

            Widget arrow() => const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: Color(0xFFB8BDC4),
            );
            Widget rightText(String t, {bool withArrow = false}) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  t,
                  style: const TextStyle(
                    fontSize: 14,
                    color: Color(0xFF8C9199),
                  ),
                ),
                if (withArrow) ...[
                  const SizedBox(width: 2),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: Color(0xFFB8BDC4),
                  ),
                ],
              ],
            );

            Widget switcher(bool value, ValueChanged<bool> onChanged) {
              return GestureDetector(
                onTap: () => onChanged(!value),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 44,
                  height: 24,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: value
                        ? const Color(0xFFFF6B2C)
                        : const Color(0xFFD8DCE1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: AnimatedAlign(
                    duration: const Duration(milliseconds: 180),
                    alignment: value
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.15),
                            blurRadius: 2,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }

            return Container(
              decoration: const BoxDecoration(
                color: Color(0xFFF7F8FA),
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              padding: EdgeInsets.only(
                top: 8,
                left: 12,
                right: 12,
                bottom: 16 + MediaQuery.of(ctx).padding.bottom,
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 36,
                        height: 4,
                        margin: const EdgeInsets.only(top: 4, bottom: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD9DCE1),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          children: [
                            row(
                              icon: Icons.schedule_rounded,
                              title: '当前倍速',
                              trailing: rightText('设置默认倍速', withArrow: true),
                              onTap: () {},
                            ),
                            Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF2F3F5),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                children: options.map((s) {
                                  final selected = (s - current).abs() < 0.01;
                                  final label = s == 1.0
                                      ? '1x'
                                      : (s == 2.0
                                            ? '2x'
                                            : (s == 3.0 ? '3x' : '${s}x'));
                                  return Expanded(
                                    child: GestureDetector(
                                      onTap: () async {
                                        setSheet(() => current = s);
                                        _feedRate = s;
                                        await c.setPlaybackSpeed(s);
                                      },
                                      child: Container(
                                        height: 34,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: selected
                                              ? Colors.white
                                              : Colors.transparent,
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                          boxShadow: selected
                                              ? [
                                                  BoxShadow(
                                                    color: Colors.black
                                                        .withValues(
                                                          alpha: 0.08,
                                                        ),
                                                    blurRadius: 3,
                                                    offset: const Offset(0, 1),
                                                  ),
                                                ]
                                              : null,
                                        ),
                                        child: Text(
                                          label,
                                          style: TextStyle(
                                            fontSize: 14,
                                            color: selected
                                                ? const Color(0xFF111111)
                                                : const Color(0xFF8C9199),
                                            fontWeight: selected
                                                ? FontWeight.w600
                                                : FontWeight.w400,
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                            row(
                              icon: Icons.fullscreen_exit_rounded,
                              title: '清屏播放',
                              onTap: () {
                                Navigator.pop(ctx);
                                setState(() => _clearScreen = !_clearScreen);
                              },
                            ),
                            row(
                              icon: Icons.download_rounded,
                              title: '下载到本地',
                              trailing: arrow(),
                              onTap: () {
                                Navigator.pop(ctx);
                                _downloadCurrent();
                              },
                            ),
                          ],
                        ),
                      ),
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                        child: Column(
                          children: [
                            row(
                              icon: Icons.cast_rounded,
                              title: '投屏',
                              trailing: arrow(),
                              onTap: () {
                                Navigator.pop(ctx);
                                _openCastDialog();
                              },
                            ),
                            row(
                              icon: Icons.subtitles_outlined,
                              title: '弹幕',
                              trailing: switcher(danmakuOn, (v) {
                                setSheet(() => danmakuOn = v);
                                setState(() => _danmakuOn = v);
                                _syncDanmakuOption();
                              }),
                              onTap: () {
                                final nv = !danmakuOn;
                                setSheet(() => danmakuOn = nv);
                                setState(() => _danmakuOn = nv);
                                _syncDanmakuOption();
                              },
                            ),
                            row(
                              icon: Icons.settings_outlined,
                              title: '弹幕设置',
                              trailing: arrow(),
                              onTap: () {
                                Navigator.pop(ctx);
                                _showDanmakuSettings();
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _enterPictureInPicture() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    if (_pipBusy) return;
    _pipBusy = true;
    try {
      final ok = await MediaControlService.supportsPictureInPicture();
      if (!ok) {
        if (mounted) showGlassMessage(context, '当前设备不支持小窗播放');
        return;
      }
      await MediaControlService.enterPictureInPicture(
        aspectRatio: c.value.aspectRatio,
      );
    } catch (e) {
      if (mounted) showGlassMessage(context, '开启小窗失败：$e');
    } finally {
      _pipBusy = false;
    }
  }

  Future<void> _openCastDialog() async {
    final url = _resolvedPlayUrl;
    if (url == null || url.isEmpty) {
      if (mounted) showGlassMessage(context, '当前未获取到播放地址');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return _FeedCastDeviceSheet(
          url: url,
          onCast: (device) async {
            _castDevice = device;
            try {
              await MediaControlService.castToDevice(device, url);
              final name = device.spec.friendlyName.trim().isEmpty
                  ? 'DLNA设备'
                  : device.spec.friendlyName.trim();
              if (mounted) showGlassMessage(context, '已发送投屏：$name');
            } catch (e) {
              if (mounted) showGlassMessage(context, '投屏失败：$e');
            }
          },
        );
      },
    );
  }

  Future<void> _openDownload() async {
    _openDetail();
    if (mounted) showGlassMessage(context, '请在详情/播放页使用离线缓存');
  }

  Future<void> _onDoubleTapLike() async {
    // 双击只点赞，不取消点赞
    _heartAnimTimer?.cancel();
    setState(() => _showHeartAnim = true);
    _heartAnimTimer = Timer(const Duration(milliseconds: 800), () {
      if (mounted) setState(() => _showHeartAnim = false);
    });
    if (_liked || _busy) return;
    setState(() {
      _busy = true;
      _liked = true;
    });
    try {
      await widget.api.toggleLike(
        vodId: widget.item.id,
        like: true,
        mid: AppConfig.dramaMid,
      );
    } catch (_) {
      if (mounted) setState(() => _liked = false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _downloadCurrent() async {
    if (!Session.instance.isLoggedIn) {
      if (!mounted) return;
      LoginPage.open(context);
      return;
    }
    final detail = widget.detail;
    if (detail == null || detail.playSources.isEmpty) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('暂无可下载资源')));
      return;
    }
    final si = (_sourceIndexOverride ?? widget.initialSourceIndex).clamp(
      0,
      detail.playSources.length - 1,
    );
    final source = detail.playSources[si];
    if (source.episodes.isEmpty) return;
    final ei = (_episodeIndexOverride ?? widget.initialEpisodeIndex).clamp(
      0,
      source.episodes.length - 1,
    );
    final ep = source.episodes[ei];
    try {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('开始解析下载地址...'),
            duration: Duration(seconds: 1),
          ),
        );
      final resolvedPlay = await _resolveDramaPlayUrl(
        context,
        api: widget.api,
        rawUrl: ep.url,
        source: source,
      );
      final resolvedUrl = resolvedPlay.url.trim();
      if (resolvedUrl.isEmpty) {
        throw Exception('无法获取下载地址');
      }
      DownloadManager().addAndStartTask(
        vodId: widget.item.id.toString(),
        vodName: widget.item.name,
        vodPic: widget.item.pic,
        url: resolvedUrl,
        referer:
            resolvedPlay.headers['Referer'] ??
            resolvedPlay.headers['referer'] ??
            source.referer,
        episode: ep.name.isNotEmpty ? ep.name : '第${ei + 1}集',
        forceFormat:
            resolvedUrl.toLowerCase().split('?').first.endsWith('.m3u8')
            ? 'hls'
            : 'mp4',
        mid: AppConfig.dramaMid,
        contentType: 'drama',
      );
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('已加入下载队列')));
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('下载失败：$e')));
    }
  }

  String _formatCommentTime(int ts) {
    if (ts <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(ts * 1000);
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
    if (diff.inHours < 24) return '${diff.inHours}小时前';
    if (diff.inDays < 7) return '${diff.inDays}天前';
    String two(int n) => n.toString().padLeft(2, '0');
    if (dt.year == now.year) return '${two(dt.month)}-${two(dt.day)}';
    return '${dt.year}-${two(dt.month)}-${two(dt.day)}';
  }

  Future<void> _openComments() async {
    try {
      final comments = await widget.api.fetchComments(
        widget.item.id,
        mid: AppConfig.dramaMid,
      );
      if (!mounted) return;
      int tabIndex = 0;
      final likedIds = <int>{};
      final likeCounts = <int, int>{
        for (final c in comments.items) c.id: c.likes,
      };
      final reviewItems = <Map<String, dynamic>>[];
      final likedReviewIds = <int>{};
      bool reviewsLoaded = false;
      bool loadingReviews = false;
      int reviewTotal = 0;
      double? reviewScore;
      final reviewController = TextEditingController();

      Future<void> loadReviews(StateSetter setSheet) async {
        if (loadingReviews || reviewsLoaded) return;
        loadingReviews = true;
        setSheet(() {});
        try {
          final page = await widget.api.fetchReviews(
            widget.item.id,
            page: 1,
            limit: 30,
            mid: AppConfig.dramaMid,
          );
          reviewItems
            ..clear()
            ..addAll(page.items.map((e) => Map<String, dynamic>.from(e)));
          reviewTotal = page.total;
          reviewsLoaded = true;
        } catch (_) {}
        loadingReviews = false;
        setSheet(() {});
      }

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) => StatefulBuilder(
          builder: (sheetContext, setSheet) {
            Widget buildCommentList() {
              if (comments.items.isEmpty) {
                return const Center(
                  child: Text(
                    '暂无评论',
                    style: TextStyle(color: Color(0xFF999999), fontSize: 14),
                  ),
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                itemCount: comments.items.length,
                itemBuilder: (context, index) {
                  final comment = comments.items[index];
                  final avatar = widget.api.imageUrl(comment.avatar);
                  final timeText = _formatCommentTime(comment.time);
                  final liked = likedIds.contains(comment.id);
                  final count = likeCounts[comment.id] ?? comment.likes;
                  final likeText = count > 0 ? '$count' : '点赞';
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipOval(
                          child: avatar.isNotEmpty
                              ? Image.network(
                                  avatar,
                                  width: 38,
                                  height: 38,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    width: 38,
                                    height: 38,
                                    color: const Color(0xFFEDEDED),
                                    child: const Icon(
                                      Icons.person,
                                      color: Color(0xFFBDBDBD),
                                      size: 20,
                                    ),
                                  ),
                                )
                              : Container(
                                  width: 38,
                                  height: 38,
                                  color: const Color(0xFFEDEDED),
                                  child: const Icon(
                                    Icons.person,
                                    color: Color(0xFFBDBDBD),
                                    size: 20,
                                  ),
                                ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                comment.name.isNotEmpty ? comment.name : '匿名用户',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Color(0xFF999999),
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                comment.content,
                                style: const TextStyle(
                                  fontSize: 16,
                                  color: Color(0xFF111111),
                                  height: 1.45,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  if (timeText.isNotEmpty)
                                    Text(
                                      timeText,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: Color(0xFF999999),
                                      ),
                                    ),
                                  if (timeText.isNotEmpty)
                                    const SizedBox(width: 10),
                                  const Text(
                                    '回复',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: Color(0xFF999999),
                                    ),
                                  ),
                                  const Spacer(),
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () async {
                                      if (likedIds.contains(comment.id)) return;
                                      setSheet(() {
                                        likedIds.add(comment.id);
                                        likeCounts[comment.id] =
                                            (likeCounts[comment.id] ??
                                                comment.likes) +
                                            1;
                                      });
                                      try {
                                        await widget.api.likeComment(
                                          comment.id,
                                        );
                                      } catch (_) {
                                        if (sheetContext.mounted)
                                          setSheet(() {
                                            likedIds.remove(comment.id);
                                            likeCounts[comment.id] =
                                                ((likeCounts[comment.id] ??
                                                            (comment.likes +
                                                                1)) -
                                                        1)
                                                    .clamp(0, 1 << 30);
                                          });
                                      }
                                    },
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          liked
                                              ? Icons.favorite_rounded
                                              : Icons.favorite_border_rounded,
                                          size: 18,
                                          color: liked
                                              ? const Color(0xFFFF4D6A)
                                              : const Color(0xFF999999),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          likeText,
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: liked
                                                ? const Color(0xFFFF4D6A)
                                                : const Color(0xFF999999),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            }

            Widget buildReviewList() {
              if (loadingReviews && reviewItems.isEmpty)
                return const Center(
                  child: CircularProgressIndicator(strokeWidth: 2),
                );
              if (reviewItems.isEmpty)
                return const Center(
                  child: Text(
                    '暂无剧评，快来写下第一条吧',
                    style: TextStyle(color: Color(0xFF999999), fontSize: 14),
                  ),
                );
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                itemCount: reviewItems.length,
                itemBuilder: (context, index) {
                  final item = reviewItems[index];
                  final reviewId =
                      int.tryParse('${item['review_id'] ?? 0}') ?? 0;
                  final name =
                      (item['user_name'] ??
                              item['comment_name'] ??
                              item['user_nick_name'] ??
                              item['nickname'] ??
                              '匿名用户')
                          .toString()
                          .trim();
                  final content = (item['content'] ?? '').toString();
                  final time = _formatCommentTime(
                    int.tryParse('${item['create_time'] ?? 0}') ?? 0,
                  );
                  final score = int.tryParse('${item['score'] ?? 0}') ?? 0;
                  final up =
                      int.tryParse(
                        '${item['up_count'] ?? item['comment_up'] ?? 0}',
                      ) ??
                      0;
                  final liked =
                      likedReviewIds.contains(reviewId) ||
                      item['liked'] == true;
                  final avatar = widget.api.imageUrl(
                    (item['user_portrait'] ??
                            item['avatar'] ??
                            item['user_avatar'] ??
                            '')
                        .toString(),
                  );
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipOval(
                          child: avatar.isNotEmpty
                              ? Image.network(
                                  avatar,
                                  width: 38,
                                  height: 38,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    width: 38,
                                    height: 38,
                                    color: const Color(0xFFEDEDED),
                                    child: const Icon(
                                      Icons.person,
                                      color: Color(0xFFBDBDBD),
                                      size: 20,
                                    ),
                                  ),
                                )
                              : Container(
                                  width: 38,
                                  height: 38,
                                  color: const Color(0xFFEDEDED),
                                  child: const Icon(
                                    Icons.person,
                                    color: Color(0xFFBDBDBD),
                                    size: 20,
                                  ),
                                ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      name.isEmpty ? '匿名用户' : name,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: Color(0xFF999999),
                                        height: 1.2,
                                      ),
                                    ),
                                  ),
                                  if (score > 0)
                                    Text(
                                      '${score}分',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFFFFA726),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                content,
                                style: const TextStyle(
                                  fontSize: 16,
                                  color: Color(0xFF111111),
                                  height: 1.45,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  if (time.isNotEmpty)
                                    Text(
                                      time,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: Color(0xFF999999),
                                      ),
                                    ),
                                  const Spacer(),
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () async {
                                      if (reviewId <= 0 ||
                                          likedReviewIds.contains(reviewId))
                                        return;
                                      setSheet(() {
                                        likedReviewIds.add(reviewId);
                                        item['up_count'] = up + 1;
                                        item['liked'] = true;
                                      });
                                      try {
                                        await widget.api.likeReview(
                                          reviewId: reviewId,
                                          like: true,
                                        );
                                      } catch (_) {
                                        if (sheetContext.mounted)
                                          setSheet(() {
                                            likedReviewIds.remove(reviewId);
                                            item['up_count'] = up;
                                            item['liked'] = false;
                                          });
                                      }
                                    },
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          liked
                                              ? Icons.favorite_rounded
                                              : Icons.favorite_border_rounded,
                                          size: 18,
                                          color: liked
                                              ? const Color(0xFFFF4D6A)
                                              : const Color(0xFF999999),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          (int.tryParse(
                                                        '${item['up_count'] ?? up}',
                                                      ) ??
                                                      up) >
                                                  0
                                              ? '${int.tryParse('${item['up_count'] ?? up}') ?? up}'
                                              : '点赞',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: liked
                                                ? const Color(0xFFFF4D6A)
                                                : const Color(0xFF999999),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            }

            return Container(
              height: MediaQuery.of(sheetContext).size.height * 0.68,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                children: [
                  SizedBox(
                    height: 52,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned(
                          left: 8,
                          child: IconButton(
                            icon: const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: Color(0xFF111111),
                              size: 26,
                            ),
                            onPressed: () => Navigator.of(sheetContext).pop(),
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GestureDetector(
                              onTap: () => setSheet(() => tabIndex = 0),
                              child: Text(
                                '评论 ${comments.total}',
                                style: TextStyle(
                                  fontSize: 17,
                                  color: tabIndex == 0
                                      ? const Color(0xFF111111)
                                      : const Color(0xFF999999),
                                  fontWeight: tabIndex == 0
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                            const SizedBox(width: 24),
                            GestureDetector(
                              onTap: () {
                                setSheet(() => tabIndex = 1);
                                loadReviews(setSheet);
                              },
                              child: Text(
                                '剧评 ${reviewTotal > 0 ? reviewTotal : ''}'
                                    .trim(),
                                style: TextStyle(
                                  fontSize: 17,
                                  color: tabIndex == 1
                                      ? const Color(0xFF111111)
                                      : const Color(0xFF999999),
                                  fontWeight: tabIndex == 1
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: tabIndex == 0
                        ? buildCommentList()
                        : buildReviewList(),
                  ),
                  Container(
                    padding: EdgeInsets.fromLTRB(
                      14,
                      10,
                      14,
                      10 + MediaQuery.of(sheetContext).padding.bottom,
                    ),
                    decoration: const BoxDecoration(color: Colors.white),
                    child: Row(
                      children: [
                        if (tabIndex == 1)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: GestureDetector(
                              onTap: () async {
                                final v = await showModalBottomSheet<double>(
                                  context: sheetContext,
                                  backgroundColor: Colors.white,
                                  shape: const RoundedRectangleBorder(
                                    borderRadius: BorderRadius.vertical(
                                      top: Radius.circular(16),
                                    ),
                                  ),
                                  builder: (ctx) => SafeArea(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const SizedBox(height: 12),
                                        const Text(
                                          '选择评分',
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        for (final s0 in [
                                          10.0,
                                          8.0,
                                          6.0,
                                          4.0,
                                          2.0,
                                        ])
                                          ListTile(
                                            title: Text('${s0.toInt()} 分'),
                                            onTap: () => Navigator.pop(ctx, s0),
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                                if (v != null) setSheet(() => reviewScore = v);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFF7E6),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Text(
                                  reviewScore == null
                                      ? '评分'
                                      : '${reviewScore!.toInt()}分',
                                  style: const TextStyle(
                                    color: Color(0xFFFFA726),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Expanded(
                          child: Container(
                            height: 40,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF4F5F7),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            alignment: Alignment.centerLeft,
                            child: TextField(
                              controller: tabIndex == 0
                                  ? _commentController
                                  : reviewController,
                              style: const TextStyle(
                                color: Color(0xFF111111),
                                fontSize: 15,
                              ),
                              decoration: InputDecoration(
                                hintText: tabIndex == 0
                                    ? '有趣评论千千万，不如你也来一条？'
                                    : '写下你的剧评...',
                                hintStyle: const TextStyle(
                                  color: Color(0xFF9A9FA8),
                                  fontSize: 15,
                                ),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        GestureDetector(
                          onTap: () async {
                            if (tabIndex == 0) {
                              final text = _commentController.text.trim();
                              if (text.isEmpty) return;
                              try {
                                await widget.api.addComment(
                                  widget.item.id,
                                  text,
                                  mid: AppConfig.dramaMid,
                                );
                                _commentController.clear();
                                if (mounted) showGlassMessage(context, '评论已提交');
                              } catch (e) {
                                if (mounted)
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('评论失败：$e')),
                                  );
                              }
                            } else {
                              final text = reviewController.text.trim();
                              if (text.isEmpty) return;
                              if (reviewScore == null) {
                                if (mounted)
                                  showGlassMessage(context, '请先选择评分');
                                return;
                              }
                              try {
                                await widget.api.submitScoreResult(
                                  vodId: widget.item.id,
                                  score: reviewScore!,
                                  content: text,
                                  mid: AppConfig.dramaMid,
                                );
                                reviewController.clear();
                                reviewScore = null;
                                reviewsLoaded = false;
                                await loadReviews(setSheet);
                                if (mounted) showGlassMessage(context, '剧评已提交');
                              } catch (e) {
                                if (mounted)
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('剧评失败：$e')),
                                  );
                              }
                            }
                          },
                          child: const Icon(
                            Icons.send_rounded,
                            color: Color(0xFF111111),
                            size: 22,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );
      reviewController.dispose();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('加载评论失败：$e')));
      }
    }
  }

  void _openDetail() {
    final c = _controller;
    final pos = c?.value.position.inSeconds ?? 0;
    final detail = widget.detail;
    final si = detail == null || detail.playSources.isEmpty
        ? 0
        : (_sourceIndexOverride ?? widget.initialSourceIndex).clamp(
            0,
            detail.playSources.length - 1,
          );
    final ei =
        detail == null ||
            detail.playSources.isEmpty ||
            detail.playSources[si].episodes.isEmpty
        ? 0
        : (_episodeIndexOverride ?? widget.initialEpisodeIndex).clamp(
            0,
            detail.playSources[si].episodes.length - 1,
          );
    c?.pause();
    widget.onOpen(si, ei, pos);
  }

  Future<void> _switchSource() async {
    final detail = widget.detail;
    if (detail == null || detail.playSources.isEmpty) {
      showGlassMessage(context, '暂无可切换源');
      return;
    }
    final current = (_sourceIndexOverride ?? widget.initialSourceIndex).clamp(
      0,
      detail.playSources.length - 1,
    );
    final selected = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        top: false,
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.7,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Text(
                    '选择播放源',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF999999),
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const Divider(height: 1, color: Color(0xFFF0F0F0)),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: detail.playSources.length,
                    separatorBuilder: (context, index) =>
                        const Divider(height: 1, color: Color(0xFFF0F0F0)),
                    itemBuilder: (_, i) {
                      final source = detail.playSources[i];
                      final active = i == current;
                      final name =
                          (source.show.isNotEmpty && source.show != source.code)
                          ? source.show
                          : (source.note.isNotEmpty
                                ? source.note
                                : '线路${i + 1}');
                      return InkWell(
                        onTap: () => Navigator.of(ctx).pop(i),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 14,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                name,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 16,
                                  color: active
                                      ? const Color(0xFF1677FF)
                                      : const Color(0xFF222222),
                                  fontWeight: active
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '共${source.episodes.length}集',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Color(0xFF888888),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
    if (selected == null || selected == current) return;
    setState(() {
      _sourceIndexOverride = selected;
      _episodeIndexOverride = 0;
    });
    _syncPlayback();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTap: _onDoubleTapLike,
      onLongPress: _showSpeedMenu,
      onTap: () {
        if (_clearScreen) {
          setState(() => _clearScreen = false);
          return;
        }
        final c = _controller;
        if (c == null || !c.value.isInitialized || _videoError != null) return;
        if (c.value.isPlaying) {
          c.pause();
          setState(() => _userPaused = true);
        } else {
          c.play();
          setState(() => _userPaused = false);
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF1A1A1A),
                  Color(0xFF111111),
                  Color(0xFF0A0A0A),
                ],
              ),
            ),
          ),
          if (widget.item.pic.trim().isNotEmpty)
            Positioned.fill(
              child: CachedNetworkImage(
                imageUrl: widget.api.imageUrl(widget.item.pic),
                fit: BoxFit.cover,
                fadeInDuration: Duration.zero,
                fadeOutDuration: Duration.zero,
                placeholder: (_, __) => const SizedBox.shrink(),
                errorWidget: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          if (_controller != null && _controller!.value.isInitialized)
            Positioned.fill(
              child: _controller!.buildView(
                // 竖屏短剧流始终铺满屏幕，避免元数据宽高比异常时被压成横条
                fit: BoxFit.cover,
                aspectRatio: 0,
                showBuffering: false,
              ),
            ),
          if (_danmaku && _danmakuOn && !_clearScreen)
            Positioned.fill(
              child: IgnorePointer(
                child: Opacity(
                  opacity: _danmakuOpacity.clamp(0.2, 1.0),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return DanmakuScreen(
                        createdController: (DanmakuController e) {
                          _danmakuController = e;
                        },
                        option: DanmakuOption(
                          fontSize: _danmakuFontSize,
                          duration: _danmakuDuration,
                          strokeWidth: _danmakuStrokeWidth,
                          lineHeight: _danmakuArea,
                        ),
                        size: constraints.biggest,
                      );
                    },
                  ),
                ),
              ),
            ),
          if (_controller == null ||
              !_controller!.value.isInitialized ||
              _controller!.value.isBuffering ||
              _videoLoading ||
              !_controller!.value.isPlaying)
            Center(
              child:
                  (_videoLoading ||
                      _controller == null ||
                      !_controller!.value.isInitialized ||
                      (_controller?.value.isBuffering ?? false))
                  ? const AppLoadingGif(size: 56)
                  : Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: Colors.black45,
                        borderRadius: BorderRadius.circular(32),
                        border: Border.all(color: Colors.white70),
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 42,
                      ),
                    ),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x99000000),
                  Colors.transparent,
                  Color(0xD9000000),
                ],
                stops: [0, .38, 1],
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: MediaQuery.sizeOf(context).width * .34,
            child: DramaSideSpeedGesture(speed: _speed),
          ),
          if (!_clearScreen)
            Positioned(
              right: 12,
              bottom: 28,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  _action(
                    Icons.swap_horiz_rounded,
                    Colors.white,
                    '换源',
                    _switchSource,
                  ),
                  _action(
                    Icons.star_rounded,
                    _favorite ? Colors.amber : Colors.white,
                    '收藏',
                    _toggleFavorite,
                  ),
                  _action(
                    Icons.chat_bubble_rounded,
                    Colors.white,
                    '评论',
                    _openComments,
                  ),
                  _action(
                    Icons.favorite_rounded,
                    _liked ? Colors.redAccent : Colors.white,
                    '点赞',
                    _toggleLike,
                  ),
                  _action(
                    Icons.download_rounded,
                    Colors.white,
                    '下载',
                    _downloadCurrent,
                  ),
                  _action(
                    Icons.share_rounded,
                    Colors.white,
                    '分享',
                    () => Share.share(
                      '${widget.item.name} ${widget.api.baseUrl}/v1/drama/detail?vod_id=${widget.item.id}',
                    ),
                  ),
                ],
              ),
            ),
          Positioned(
            left: 16,
            right: 86,
            bottom: 60,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  onTap: () => setState(() => _danmaku = !_danmaku),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Icon(
                      _danmaku
                          ? Icons.subtitles_rounded
                          : Icons.subtitles_off_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
                if (!_clearScreen) ...[
                  const SizedBox(height: 10),
                  Text(
                    widget.item.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (!_clearScreen)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: GestureDetector(
                onTap: _openDetail,
                child: Container(
                  color: const Color(0xCC1A1A1A),
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: const BoxDecoration(
                              color: Colors.white24,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '观看完整短剧·全${widget.detail?.playSources.isNotEmpty == true ? widget.detail!.playSources.first.episodes.length : '...'}集',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: Colors.white70,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (_controller != null &&
                          _controller!.value.duration.inMilliseconds > 0)
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 2,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 5,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 10,
                            ),
                            padding: EdgeInsets.zero,
                          ),
                          child: Slider(
                            value: _controller!.value.position.inMilliseconds
                                .clamp(
                                  0,
                                  _controller!.value.duration.inMilliseconds,
                                )
                                .toDouble(),
                            min: 0,
                            max: _controller!.value.duration.inMilliseconds
                                .toDouble(),
                            activeColor: Colors.white,
                            inactiveColor: Colors.white24,
                            onChanged: (v) => _controller!.seekTo(
                              Duration(milliseconds: v.toInt()),
                            ),
                          ),
                        )
                      else
                        Container(height: 2, color: Colors.white24),
                    ],
                  ),
                ),
              ),
            ),
          if (_clearScreen)
            Positioned(
              right: 16,
              bottom: MediaQuery.paddingOf(context).bottom + 24,
              child: GestureDetector(
                onTap: () => setState(() => _clearScreen = false),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.50),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white24),
                  ),
                  child: const Icon(Icons.close, color: Colors.white, size: 20),
                ),
              ),
            ),
          if (_clearScreen)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 12,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    '清屏模式，点按屏幕退出',
                    style: TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              ),
            ),
          if (_showHeartAnim)
            const Center(
              child: Icon(Icons.favorite, color: Colors.redAccent, size: 94),
            ),
          if (_userPaused && !_videoLoading && _videoError == null)
            const Center(
              child: Icon(
                Icons.play_circle_outline_rounded,
                color: Colors.white70,
                size: 68,
              ),
            ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 110,
            left: 0,
            right: 0,
            child: Center(child: DramaSpeedIndicator(speed: _speed)),
          ),
          if (_videoLoading) const Center(child: AppLoadingGif(size: 56)),
          if (_videoError != null)
            Positioned.fill(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: Colors.white70,
                      size: 44,
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      '播放失败',
                      style: TextStyle(color: Colors.white70, fontSize: 14),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _videoError = null;
                              _userPaused = false;
                            });
                            _syncPlayback();
                          },
                          child: const Text(
                            '重试',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: _switchSource,
                          child: const Text(
                            '换源',
                            style: TextStyle(color: Color(0xFF1677FF)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _action(
    IconData icon,
    Color color,
    String label,
    VoidCallback onTap,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: InkWell(
      onTap: onTap,
      child: Column(
        children: [
          Icon(icon, color: color, size: 32),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 11),
          ),
        ],
      ),
    ),
  );
}

class _DrawFeedAdPage extends StatefulWidget {
  const _DrawFeedAdPage({required this.onUnlock, required this.onClose});
  final VoidCallback onUnlock;
  final VoidCallback onClose;

  @override
  State<_DrawFeedAdPage> createState() => _DrawFeedAdPageState();
}

class _DrawFeedAdPageState extends State<_DrawFeedAdPage> {
  static const int _requiredSeconds = 6;
  static const int _skipAfterSeconds = 2; // 无填充兜底
  int _secondsLeft = _requiredSeconds;
  bool _unlocked = false;
  bool _closed = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      final elapsed = _requiredSeconds - (_secondsLeft - 1);
      final next = _secondsLeft - 1;
      if (next <= 0) {
        t.cancel();
        setState(() {
          _secondsLeft = 0;
          _unlocked = true;
        });
        widget.onUnlock();
        _reportAdCallback(reward: true);
      } else {
        final unlock = elapsed >= _skipAfterSeconds;
        setState(() {
          _secondsLeft = next;
          _unlocked = unlock;
        });
        if (unlock) widget.onUnlock();
      }
    });
  }

  bool _reported = false;
  Future<void> _reportAdCallback({bool reward = false}) async {
    if (_reported) return;
    _reported = true;
    final userId = Session.instance.user?.id ?? 0;
    if (userId <= 0) return;
    final transId = 'draw_${userId}_${DateTime.now().millisecondsSinceEpoch}';
    try {
      await MobileApi.instance.reportAdWatchReward(transId: transId);
    } catch (_) {
      // 回调失败不影响广告流程
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: AdsManager.instance.drawAdWidget(
              width: size.width,
              height: size.height,
              onShow: () {
                unawaited(
                  MobileApi.instance.reportAdEvent(
                    event: 'show',
                    adType: 'draw',
                    scene: 'drama_feed',
                  ),
                );
              },
              onClick: () {
                unawaited(
                  MobileApi.instance.reportAdEvent(
                    event: 'click',
                    adType: 'draw',
                    scene: 'drama_feed',
                  ),
                );
              },
              onClose: () {
                unawaited(
                  MobileApi.instance.reportAdEvent(
                    event: 'close',
                    adType: 'draw',
                    scene: 'drama_feed',
                  ),
                );
                if (!mounted || _closed) return;
                widget.onUnlock();
                _close();
              },
              onError: (msg) {
                unawaited(
                  MobileApi.instance.reportAdEvent(
                    event: 'error',
                    adType: 'draw',
                    scene: 'drama_feed',
                    error: msg,
                  ),
                );
                if (!mounted || _closed) return;
                widget.onUnlock();
                _close();
              },
              onFallback: () {
                unawaited(
                  MobileApi.instance.reportAdEvent(
                    event: 'fallback',
                    adType: 'draw',
                    scene: 'drama_feed',
                  ),
                );
                if (!mounted || _closed) return;
                widget.onUnlock();
                _close();
              },
            ),
          ),
          Positioned(
            top: MediaQuery.of(context).padding.top + 12,
            left: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black45,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                '广告',
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
          ),
          Positioned(
            top: MediaQuery.of(context).padding.top + 12,
            right: 12,
            child: GestureDetector(
              onTap: _unlocked ? _close : null,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white24),
                ),
                child: Text(
                  _secondsLeft > 0
                      ? '广告 ${_secondsLeft}s${_unlocked ? ' | 跳过' : ''}'
                      : '继续',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: MediaQuery.of(context).padding.bottom + 28,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _unlocked ? '可上滑继续观看' : '广告播放中，稍后可继续上滑',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                if (_unlocked) ...[
                  const SizedBox(height: 10),
                  GestureDetector(
                    onTap: _close,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        '继续观看',
                        style: TextStyle(color: Colors.white, fontSize: 13),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedCastDeviceSheet extends StatefulWidget {
  const _FeedCastDeviceSheet({required this.url, required this.onCast});
  final String url;
  final ValueChanged<Device> onCast;

  @override
  State<_FeedCastDeviceSheet> createState() => _FeedCastDeviceSheetState();
}

class _FeedCastDeviceSheetState extends State<_FeedCastDeviceSheet> {
  bool _loading = true;
  String? _error;
  List<Device> _devices = const [];
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _discover();
  }

  String _deviceId(Device device) {
    final udn = device.spec.udn.trim();
    return udn.isEmpty ? device.spec.URLBase : udn;
  }

  String _deviceName(Device device) {
    final name = device.spec.friendlyName.trim();
    return name.isEmpty ? 'DLNA 设备' : name;
  }

  Future<void> _discover() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final devices = await MediaControlService.discoverCastDevices();
      if (!mounted) return;
      setState(() {
        _devices = devices;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _cast(Device device) async {
    if (_busyId != null) return;
    setState(() => _busyId = _deviceId(device));
    try {
      await MediaControlService.castToDevice(device, widget.url);
      if (!mounted) return;
      Navigator.pop(context);
      widget.onCast(device);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyId = null;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        decoration: const BoxDecoration(
          color: Color(0xFFF7F8FA),
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.black26,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              '选择投屏设备',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(
                      '搜索/投屏失败：$_error',
                      style: const TextStyle(color: Colors.black54),
                    ),
                    const SizedBox(height: 8),
                    TextButton(onPressed: _discover, child: const Text('重试')),
                  ],
                ),
              )
            else if (_devices.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    const Text(
                      '未发现可投屏设备',
                      style: TextStyle(color: Colors.black54),
                    ),
                    const SizedBox(height: 8),
                    TextButton(onPressed: _discover, child: const Text('重新搜索')),
                  ],
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _devices.length,
                  itemBuilder: (ctx, i) {
                    final d = _devices[i];
                    final busy = _busyId == _deviceId(d);
                    return ListTile(
                      leading: busy
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.cast, color: Colors.black87),
                      title: Text(
                        _deviceName(d),
                        style: const TextStyle(color: Colors.black87),
                      ),
                      subtitle: Text(
                        d.spec.URLBase,
                        style: const TextStyle(
                          color: Colors.black45,
                          fontSize: 12,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: busy ? null : () => _cast(d),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

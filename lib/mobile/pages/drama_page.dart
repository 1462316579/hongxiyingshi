import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import '../core/api/mobile_api.dart';
import '../reference/services/download_manager.dart';
import '../reference/models/user_model.dart' as legacy_user;
import '../core/models/json_utils.dart';
import '../core/models/paged.dart';
import '../core/models/video.dart';
import '../core/navigation.dart';
import '../reference/models/ads_model.dart';
import '../core/app_config.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/poster_card.dart';
import '../widgets/state_views.dart';
import 'detail_page.dart';
import '../utils/sniff_webview.dart';

bool _looksLikeDirectMediaUrl(String url) {
  final lower = url.toLowerCase().split('?').first.split('#').first;
  return lower.endsWith('.m3u8') ||
      lower.endsWith('.mp4') ||
      lower.endsWith('.flv') ||
      lower.endsWith('.mp3') ||
      lower.endsWith('.m4a') ||
      lower.endsWith('.ts') ||
      lower.endsWith('.mkv') ||
      lower.endsWith('.webm');
}

Future<String> _extractPlayableFromPage(String candidate) async {
  final v = candidate.trim();
  if (!isValidPlayUrl(v)) return '';
  if (_looksLikeDirectMediaUrl(v)) return v;
  try {
    final resp = await http
        .get(
          Uri.parse(v),
          headers: const {
            'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/124.0 Mobile Safari/537.36',
            'Range': 'bytes=0-0',
          },
        )
        .timeout(const Duration(seconds: 8));
    final ct = (resp.headers['content-type'] ?? '').toLowerCase();
    final isMedia =
        ct.contains('video') ||
        ct.contains('audio') ||
        ct.contains('mpegurl') ||
        ct.contains('application/vnd.apple') ||
        ct.contains('application/octet-stream');
    if (isMedia) return v;
    if (!ct.contains('html') && !ct.contains('json') && !ct.contains('text')) {
      return v;
    }
    final full = await http
        .get(
          Uri.parse(v),
          headers: const {
            'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/124.0 Mobile Safari/537.36',
          },
        )
        .timeout(const Duration(seconds: 8));
    final body = full.body;
    final m =
        RegExp(r'''(https?:\/\/[^\s"'<>]+?\.m3u8[^\s"'<>]*)''')
            .firstMatch(body) ??
        RegExp(r'''(https?:\/\/[^\s"'<>]+?\.mp4[^\s"'<>]*)''').firstMatch(body);
    final found = (m?.group(1) ?? '').replaceAll(r'\/', '/').trim();
    if (isValidPlayUrl(found)) return found;
  } catch (_) {}
  return v;
}

Future<String> _resolveDramaPlayUrl(
  BuildContext context, {
  required MobileApi api,
  required String rawUrl,
  required PlaySource source,
}) async {
  final raw = rawUrl.trim().replaceAll(r'\/', '/');
  final needsParse = source.needsParse;
  final from = source.code.isNotEmpty ? source.code : source.show;
  final parseUrl = source.parseUrl.trim();

  // 1) 统一走后端解析/嗅探（与剧集一致）
  try {
    final resolved = await resolveWithSniff(
      context,
      api: api,
      rawUrl: raw,
      customParseUrl: parseUrl.isNotEmpty ? parseUrl : null,
      needsParse: needsParse,
      from: from,
      module: 'vod',
    );
    final v = (resolved ?? '').trim();
    if (isValidPlayUrl(v)) {
      final playable = await _extractPlayableFromPage(v);
      if (isValidPlayUrl(playable)) return playable;
      return v;
    }
  } catch (_) {}

  // 2) 解析源兜底：直接调用播放器解析接口（与剧集 legacy fallback 一致）
  if ((needsParse || parseUrl.isNotEmpty) && parseUrl.isNotEmpty) {
    try {
      final apiUrl = parseUrl + Uri.encodeComponent(raw);
      final resp = await http
          .get(
            Uri.parse(apiUrl),
            headers: const {
              'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:138.0) Gecko/20100101 Firefox/138.0',
            },
          )
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode == 200) {
        final data = json.decode(resp.body);
        final u = (data is Map ? data['url'] : null)?.toString().trim() ?? '';
        if (isValidPlayUrl(u)) {
          final playable = await _extractPlayableFromPage(u);
          if (isValidPlayUrl(playable)) return playable;
          return u;
        }
      }
    } catch (_) {}
  }

  // 3) 与剧集一致：解析源再走后端 /v1/parse
  if (needsParse) {
    try {
      final parsed = await api.get('/v1/parse', queryParameters: {'url': raw});
      final u = (parsed is Map ? parsed['url'] : null)?.toString().trim() ?? '';
      if (isValidPlayUrl(u)) {
        final playable = await _extractPlayableFromPage(u);
        if (isValidPlayUrl(playable)) return playable;
        return u;
      }
    } catch (_) {}
  }

  // 4) 直连源兜底：原始地址（必要时从分享页提取真实媒体地址）
  if (isValidPlayUrl(raw)) {
    if (!needsParse) {
      final playable = await _extractPlayableFromPage(raw);
      if (isValidPlayUrl(playable)) return playable;
    }
    // 即使标记为需解析，原始地址若本身是媒体也可尝试
    if (_looksLikeDirectMediaUrl(raw)) return raw;
    return raw;
  }
  return '';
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

class _DramaPageState extends State<DramaPage> {
  final _api = MobileApi.instance;
  final _searchController = TextEditingController();
  final PageController _feedController = PageController();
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

  Map<String, List<String>> _extendOptions = {};
  String _selectedClass = '全部';
  String _selectedSort = 'new';

  bool _initialLoaded = false;

  @override
  void initState() {
    unawaited(AdsManager.instance.showInterstitialAd());
    super.initState();
    _categoriesFuture = _api.fetchTypes(mid: AppConfig.dramaMid);
    if (widget.tabActive || !widget.asTab) {
      _initialLoaded = true;
      _load(refresh: true);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _notifyFeedMode());
  }

  @override
  void didUpdateWidget(covariant DramaPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tabActive && !oldWidget.tabActive) {
      if (!_initialLoaded) {
        _initialLoaded = true;
        _load(refresh: true);
      } else {
        setState(() {});
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => _notifyFeedMode());
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _feedController.dispose();
    super.dispose();
  }

  bool get _hasExtendFilter => _selectedClass != '全部' || _selectedSort != 'new';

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
      late final Paged<Map<String, dynamic>> result;
      if (!_isFeedMode && _hasExtendFilter) {
        result = await _api.fetchVodExtendList(
          typeId: _selectedCategory,
          mid: AppConfig.dramaMid,
          page: page,
          limit: 20,
          className: _selectedClass == '全部' ? '' : _selectedClass,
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
  }

  void _search(String value) {
    _keyword = value.trim();
    _notifyFeedMode();
    _load(refresh: true);
  }

  bool get _isFeedMode => _selectedCategory == 0 && _keyword.isEmpty;

  void _notifyFeedMode() {
    widget.onFeedModeChanged?.call(_isFeedMode);
  }

  @override
  Widget build(BuildContext context) {
    final feedMode = _isFeedMode;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: feedMode
          ? Colors.black
          : (isDark ? const Color(0xFF14122B) : const Color(0xFFF6F7FB)),
      body: feedMode
          ? _buildFeed(context)
          : AuroraBackground(child: _buildCategoryGrid(context)),
    );
  }

  Widget _buildFeed(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: _items.isEmpty && !_loading
              ? const GlassEmpty(message: '暂无短剧')
              : PageView.builder(
                  controller: _feedController,
                  scrollDirection: Axis.vertical,
                  itemCount: _items.length,
                  onPageChanged: (index) {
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
                  itemBuilder: (context, index) {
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
                          index == _activeIndex &&
                          widget.tabActive &&
                          !_detailOpen,
                      detail: _recommendedDetails[index],
                      initialEpisodeIndex: _recommendedEpisodes[index] ?? 0,
                      initialSourceIndex: _recommendedSources[index] ?? 0,
                      initialPositionSeconds: _recommendedPositions[index] ?? 0,
                      onPositionChanged: (pos) =>
                          _recommendedPositions[index] = pos,
                      onNext: () {
                        if (index + 1 < _items.length &&
                            _feedController.hasClients) {
                          _recommendedPositions[index + 1] = 0;
                          _feedController.nextPage(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeOut,
                          );
                        }
                      },
                      onOpen:
                          (sourceIndex, episodeIndex, positionSeconds) async {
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
                            if (_activeIndex == index)
                              _startRandomFeedAt(index);
                          },
                    );
                  },
                ),
        ),
        SafeArea(
          child: Column(
            children: [
              _buildTopBar(dark: true),
              _buildCategoryTabs(dark: true),
              const Spacer(),
              if (_loading && _items.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(bottom: 24),
                  child: Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  ),
                ),
            ],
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
          if (_selectedCategory > 0) _buildExtendSelector(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: AdsManager.instance.bannerAdWidget(),
          ),
          Expanded(
            child: _loading && _items.isEmpty
                ? const GlassLoading()
                : _error != null && _items.isEmpty
                ? GlassErrorView(
                    message: _error!,
                    onRetry: () => _load(refresh: true),
                  )
                : _items.isEmpty
                ? GlassEmpty(message: _keyword.isEmpty ? '暂无短剧' : '没有找到相关短剧')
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
                      child: GridView.builder(
                        cacheExtent: 800,
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              mainAxisSpacing: 12,
                              crossAxisSpacing: 10,
                              childAspectRatio: 0.55,
                            ),
                        itemCount: _items.length + (_loadingMore ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index >= _items.length) {
                            return const Center(
                              child: CircularProgressIndicator(strokeWidth: 2),
                            );
                          }
                          final item = VideoItem.fromJson(_items[index]);
                          return PosterCard(
                            video: item,
                            onTap: () => openGlassPage(
                              context,
                              DramaDetailPage(vodId: item.id),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildExtendSelector() {
    final hasOptions = _extendOptions.values.any((v) => v.isNotEmpty);
    if (!hasOptions) return const SizedBox.shrink();
    Widget chip(String text, bool selected, VoidCallback onTap) {
      final theme = Theme.of(context);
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
      String key,
      String selected,
      List<String> options,
      ValueChanged<String> onChanged,
    ) {
      final all = ['全部', ...options.where((e) => e != '全部')];
      return SingleChildScrollView(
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
          if ((_extendOptions['class'] ?? []).isNotEmpty)
            row('class', _selectedClass, _extendOptions['class']!, (v) {
              setState(() => _selectedClass = v);
              _load(refresh: true);
            }),
        ],
      ),
    );
  }

  Widget _buildTopBar({required bool dark}) {
    final fg = dark ? Colors.white : Theme.of(context).colorScheme.onSurface;
    final fill = dark
        ? Colors.black.withValues(alpha: .35)
        : const Color(0xFFF2F3F5);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: SizedBox(
        height: 40,
        child: TextField(
          controller: _searchController,
          textInputAction: TextInputAction.search,
          onSubmitted: _search,
          style: TextStyle(color: fg, fontSize: 14),
          decoration: InputDecoration(
            hintText: '搜索短剧',
            hintStyle: TextStyle(
              color: fg.withValues(alpha: 0.45),
              fontSize: 14,
            ),
            prefixIcon: Icon(
              Icons.search_rounded,
              size: 20,
              color: fg.withValues(alpha: 0.55),
            ),
            filled: true,
            fillColor: fill,
            contentPadding: const EdgeInsets.symmetric(vertical: 0),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: BorderSide.none,
            ),
            suffixIcon: _searchController.text.isEmpty
                ? null
                : IconButton(
                    onPressed: () {
                      _searchController.clear();
                      _search('');
                    },
                    icon: Icon(
                      Icons.close_rounded,
                      color: fg.withValues(alpha: 0.7),
                    ),
                  ),
          ),
          onChanged: (_) => setState(() {}),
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
    if (_recommendedDetails.containsKey(index)) {
      final detail = _recommendedDetails[index]!;
      if (detail.playSources.any((s) => s.episodes.isNotEmpty)) {
        final pick = _pickDramaStart(detail, playId);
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
      final pick = _pickDramaStart(detail, playId);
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
          _items = const [];
          _resetExtends();
        });
        _notifyFeedMode();
        await _fetchExtends();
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
  VideoPlayerController? _controller;
  int _playGeneration = 0;
  bool _videoLoading = false;
  String? _videoError;
  bool _danmaku = true;
  bool _favorite = false;
  bool _liked = false;
  bool _busy = false;
  int? _sourceIndexOverride;
  int? _episodeIndexOverride;
  int _lastHistorySaveSecond = -1;
  bool _isPlaying = false;
  bool _userPaused = false;
  bool _speedBoosting = false;
  bool _completionOpened = false;
  final _commentController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _restoreStatus();
    _syncPlayback();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.isActive) _syncPlayback();
    });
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
    if (oldWidget.isActive != widget.isActive || contentChanged) {
      _syncPlayback();
    }
  }

  @override
  void dispose() {
    _saveWatchProgress();
    _playGeneration++;
    _controller?.dispose();
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _syncPlayback() async {
    final generation = ++_playGeneration;
    _completionOpened = false;
    final oldController = _controller;
    _controller = null;
    _isPlaying = false;
    if (oldController != null) {
      _saveWatchProgress(oldController);
      await oldController.dispose();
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
      final resolvedUrl = await _resolveDramaPlayUrl(
        context,
        api: widget.api,
        rawUrl: source.episodes[episodeIndex].url,
        source: source,
      );
      if (!mounted || generation != _playGeneration) return;
      if (!isValidPlayUrl(resolvedUrl)) {
        setState(() {
          _videoLoading = false;
          _videoError = '播放失败';
        });
        return;
      }
      final controller = VideoPlayerController.networkUrl(
        Uri.parse(resolvedUrl),
        httpHeaders: {
          if (source.referer.isNotEmpty) 'Referer': source.referer,
          'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/124.0 Mobile Safari/537.36',
        },
      );
      try {
        await controller.initialize();
      } catch (_) {
        await controller.dispose();
        rethrow;
      }
      if (!mounted || generation != _playGeneration) {
        await controller.dispose();
        return;
      }
      controller.setLooping(false);
      controller.addListener(() => _onVideoChanged(controller));
      setState(() {
        _controller = controller;
        _videoLoading = false;
        _isPlaying = true;
        _userPaused = false;
      });
      await controller.play();
      final seekTo = widget.initialPositionSeconds;
      if (seekTo > 0) {
        await controller.seekTo(Duration(seconds: seekTo));
      }
      unawaited(
        legacy_user.UserStore().addWatchHistory(
          legacy_user.WatchHistoryItem(
            mid: 13,
            videoId: widget.item.id.toString(),
            episodeIndex: episodeIndex,
            positionSeconds: seekTo > 0 ? seekTo : 0,
            playFrom: source.code,
            timestamp: DateTime.now(),
            videoTitle: widget.item.name,
            videoCover: widget.item.pic,
          ),
        ),
      );
    } catch (error) {
      final failedController = _controller;
      _controller = null;
      _isPlaying = false;
      await failedController?.dispose();
      if (!mounted || generation != _playGeneration) return;
      setState(() {
        _videoLoading = false;
        _videoError = '播放失败';
      });
    }
  }

  void _saveWatchProgress([VideoPlayerController? c]) {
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
  }

  void _onVideoChanged(VideoPlayerController controller) {
    if (!mounted || !identical(controller, _controller)) return;
    if (controller.value.hasError) {
      setState(() {
        _videoLoading = false;
        _isPlaying = false;
        _videoError = '播放失败';
      });
      return;
    }
    final playing = controller.value.isPlaying;
    final pos = controller.value.position.inSeconds;
    if (playing != _isPlaying) {
      setState(() => _isPlaying = playing);
    }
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

  Future<void> _downloadCurrent() async {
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
      final resolvedUrl = await _resolveDramaPlayUrl(
        context,
        api: widget.api,
        rawUrl: ep.url,
        source: source,
      );
      if (resolvedUrl.isEmpty) {
        throw Exception('无法获取下载地址');
      }
      DownloadManager().addAndStartTask(
        vodId: widget.item.id.toString(),
        vodName: widget.item.name,
        vodPic: widget.item.pic,
        url: resolvedUrl,
        referer: '',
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

  Future<void> _openComments() async {
    final comments = await widget.api.fetchComments(
      widget.item.id,
      mid: AppConfig.dramaMid,
    );
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            18,
            18,
            MediaQuery.viewInsetsOf(sheetContext).bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: Colors.white,
                    ),
                    onPressed: () => Navigator.of(sheetContext).pop(),
                  ),
                  Expanded(
                    child: Text(
                      '评论和剧评 ${comments.total}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 260,
                child: comments.items.isEmpty
                    ? const Center(
                        child: Text(
                          '暂无评论',
                          style: TextStyle(color: Colors.white70),
                        ),
                      )
                    : ListView(
                        children: [
                          for (final comment in comments.items)
                            ListTile(
                              title: Text(
                                comment.name,
                                style: const TextStyle(color: Colors.white70),
                              ),
                              subtitle: Text(
                                comment.content,
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                        ],
                      ),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _commentController,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: '说点什么…',
                        hintStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.45),
                        ),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.08),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () async {
                      final text = _commentController.text.trim();
                      if (text.isEmpty) return;
                      await widget.api.addComment(
                        widget.item.id,
                        text,
                        mid: AppConfig.dramaMid,
                      );
                      _commentController.clear();
                      if (sheetContext.mounted) {
                        Navigator.of(sheetContext).pop();
                      }
                    },
                    icon: const Icon(Icons.send_rounded, color: Colors.white),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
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
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                '切换播放源',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            for (var i = 0; i < detail.playSources.length; i++)
              ListTile(
                title: Text(
                  detail.playSources[i].show,
                  style: TextStyle(
                    color: i == current ? GlassPalette.accent : Colors.white,
                  ),
                ),
                trailing: i == current
                    ? const Icon(Icons.check, color: GlassPalette.accent)
                    : null,
                onTap: () => Navigator.of(ctx).pop(i),
              ),
            const SizedBox(height: 8),
          ],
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
      onDoubleTap: _toggleLike,
      onLongPressStart: (_) {
        final c = _controller;
        if (c == null || !c.value.isInitialized) return;
        c.setPlaybackSpeed(2.0);
        setState(() => _speedBoosting = true);
      },
      onLongPressEnd: (_) {
        final c = _controller;
        if (c == null || !c.value.isInitialized) return;
        c.setPlaybackSpeed(1.0);
        if (mounted) setState(() => _speedBoosting = false);
      },
      onLongPressCancel: () {
        final c = _controller;
        c?.setPlaybackSpeed(1.0);
        if (mounted) setState(() => _speedBoosting = false);
      },
      onTap: () {
        final c = _controller;
        if (c == null || !c.value.isInitialized) {
          _openDetail();
          return;
        }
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
          const ColoredBox(color: Colors.black),
          if (_controller != null && _controller!.value.isInitialized)
            Center(
              child: SizedBox.expand(
                child: FittedBox(
                  fit: _controller!.value.aspectRatio >= 1
                      ? BoxFit.contain
                      : BoxFit.cover,
                  child: SizedBox(
                    width: _controller!.value.size.width,
                    height: _controller!.value.size.height,
                    child: VideoPlayer(_controller!),
                  ),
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
            ),
          ),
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
                    if (_controller != null && _controller!.value.isInitialized)
                      VideoProgressIndicator(
                        _controller!,
                        allowScrubbing: true,
                        padding: EdgeInsets.zero,
                        colors: const VideoProgressColors(
                          playedColor: Colors.white,
                          bufferedColor: Colors.white38,
                          backgroundColor: Colors.white24,
                        ),
                      )
                    else
                      Container(height: 2, color: Colors.white24),
                  ],
                ),
              ),
            ),
          ),
          if (_liked)
            const Center(
              child: Icon(Icons.favorite, color: Colors.white, size: 94),
            ),
          if (_userPaused && !_videoLoading && _videoError == null)
            const Center(
              child: Icon(
                Icons.play_circle_outline_rounded,
                color: Colors.white70,
                size: 68,
              ),
            ),
          if (_speedBoosting)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 110,
              left: 0,
              right: 0,
              child: const Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0x66000000),
                    borderRadius: BorderRadius.all(Radius.circular(16)),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.fast_forward_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                        SizedBox(width: 4),
                        Text(
                          '2x 倍速播放中',
                          style: TextStyle(color: Colors.white, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (_videoLoading)
            const Center(child: CircularProgressIndicator(color: Colors.white)),
          if (_videoError != null)
            const Positioned.fill(
              child: Center(
                child: Text('播放失败', style: TextStyle(color: Colors.white70)),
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

class _DramaSearchPage extends StatefulWidget {
  const _DramaSearchPage();

  @override
  State<_DramaSearchPage> createState() => _DramaSearchPageState();
}

class _DramaSearchPageState extends State<_DramaSearchPage> {
  final _api = MobileApi.instance;
  final _controller = TextEditingController();
  List<VideoItem> _items = const [];
  bool _loading = false;

  Future<void> _search(String value) async {
    final keyword = value.trim();
    if (keyword.isEmpty) return;
    setState(() => _loading = true);
    try {
      final result = await _api.fetchDramaList(
        keyword: keyword,
        page: 1,
        limit: 30,
      );
      if (mounted) {
        setState(() => _items = result.items.map(VideoItem.fromJson).toList());
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GlassScaffold(
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            height: 40,
            child: TextField(
              controller: _controller,
              autofocus: true,
              onSubmitted: _search,
              style: const TextStyle(fontSize: 14),
              decoration: InputDecoration(
                hintText: '搜索短剧',
                hintStyle: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.45),
                  fontSize: 14,
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.55),
                ),
                filled: true,
                fillColor: const Color(0xFFF2F3F5),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        ),
        if (_loading) const LinearProgressIndicator(),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _items.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.55,
            ),
            itemBuilder: (context, index) => PosterCard(
              video: _items[index],
              onTap: () =>
                  openGlassPage(context, DetailPage(vodId: _items[index].id)),
            ),
          ),
        ),
      ],
    ),
  );
}

/// 短剧详情：海报、简介、线路与选集，直接调用短剧专用接口。
class DramaDetailPage extends StatefulWidget {
  const DramaDetailPage({
    super.key,
    required this.vodId,
    this.initialEpisodeIndex,
    this.initialPlayFrom,
    this.initialSourceIndex,
    this.initialPositionSeconds = 0,
    this.initialDetail,
    this.openEpisodePicker = false,
  });

  final int vodId;
  final int? initialEpisodeIndex;
  final String? initialPlayFrom;
  final int? initialSourceIndex;
  final int initialPositionSeconds;
  final VideoDetail? initialDetail;
  final bool openEpisodePicker;

  @override
  State<DramaDetailPage> createState() => _DramaDetailPageState();
}

class _DramaDetailPageState extends State<DramaDetailPage> {
  final _api = MobileApi.instance;
  final PageController _pageController = PageController();
  VideoDetail? _detail;
  bool _loading = true;
  String? _error;
  int _sourceIndex = 0;
  int _activeIndex = 0;
  int _currentPositionSeconds = 0;
  bool _didOpenEpisodePicker = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final initialDetail = widget.initialDetail;
    if (initialDetail != null) {
      _applyDetail(initialDetail);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await _api.fetchDramaVideoDetail(widget.vodId);
      if (!mounted) return;
      _applyDetail(detail);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _applyDetail(VideoDetail detail) {
    var sourceIndex = widget.initialSourceIndex ?? 0;
    if (widget.initialPlayFrom != null) {
      final byCode = detail.playSources.indexWhere(
        (s) => s.code == widget.initialPlayFrom,
      );
      if (byCode >= 0) sourceIndex = byCode;
    }
    if (detail.playSources.isEmpty)
      sourceIndex = 0;
    else
      sourceIndex = sourceIndex.clamp(0, detail.playSources.length - 1);
    final episodes = detail.playSources.isEmpty
        ? const []
        : detail.playSources[sourceIndex].episodes;
    final initial = (widget.initialEpisodeIndex ?? 0).clamp(
      0,
      episodes.isEmpty ? 0 : episodes.length - 1,
    );
    setState(() {
      _detail = detail;
      _sourceIndex = sourceIndex;
      _activeIndex = initial;
      _currentPositionSeconds = widget.initialPositionSeconds;
      _loading = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (initial > 0 && _pageController.hasClients) {
        _pageController.jumpToPage(initial);
      }
    });
    if (widget.openEpisodePicker && !_didOpenEpisodePicker) {
      _didOpenEpisodePicker = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showEpisodePicker();
      });
    }
  }

  Future<void> _switchSource() async {
    final detail = _detail;
    if (detail == null || detail.playSources.isEmpty) return;
    final current = _sourceIndex.clamp(0, detail.playSources.length - 1);
    final selected = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                '切换播放源',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            for (var i = 0; i < detail.playSources.length; i++)
              ListTile(
                title: Text(
                  detail.playSources[i].show,
                  style: TextStyle(
                    color: i == current ? GlassPalette.accent : Colors.white,
                  ),
                ),
                trailing: i == current
                    ? const Icon(Icons.check, color: GlassPalette.accent)
                    : null,
                onTap: () => Navigator.of(ctx).pop(i),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (selected == null || selected == current || !mounted) return;
    final episodes = detail.playSources[selected].episodes;
    final newIndex = _activeIndex.clamp(
      0,
      episodes.isEmpty ? 0 : episodes.length - 1,
    );
    setState(() {
      _sourceIndex = selected;
      _activeIndex = newIndex;
      _currentPositionSeconds = 0;
    });
    if (_pageController.hasClients && newIndex != _activeIndex) {
      _pageController.jumpToPage(newIndex);
    }
  }

  Future<void> _showEpisodePicker() async {
    final detail = _detail;
    if (detail == null || detail.playSources.isEmpty) return;
    final source = detail
        .playSources[_sourceIndex.clamp(0, detail.playSources.length - 1)];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * .5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  '选集 · ${source.episodes.length}集',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 5,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.1,
                  ),
                  itemCount: source.episodes.length,
                  itemBuilder: (context, index) {
                    final selected = index == _activeIndex;
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        _pageController.animateToPage(
                          index,
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOut,
                        );
                      },
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: selected
                              ? GlassPalette.accent.withValues(alpha: 0.2)
                              : Colors.white.withValues(alpha: .08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? GlassPalette.accent
                                : Colors.transparent,
                          ),
                        ),
                        child: Text(
                          '${index + 1}',
                          style: TextStyle(
                            color: selected
                                ? GlassPalette.accent
                                : Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Map<String, dynamic> _result() => {
    'sourceIndex': _sourceIndex,
    'episodeIndex': _activeIndex,
    'positionSeconds': _currentPositionSeconds,
  };

  void _pop() {
    Navigator.of(context).pop(_result());
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _pop();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: _loading
            ? const Center(
                child: CircularProgressIndicator(color: Colors.white),
              )
            : _error != null || _detail == null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _error ?? '短剧不存在',
                        style: const TextStyle(color: Colors.white70),
                      ),
                      const SizedBox(height: 12),
                      TextButton(onPressed: _load, child: const Text('重试')),
                    ],
                  ),
                ),
              )
            : _buildPlayer(),
      ),
    );
  }

  Widget _buildPlayer() {
    final detail = _detail!;
    final sources = detail.playSources;
    final source = sources.isEmpty
        ? null
        : sources[_sourceIndex.clamp(0, sources.length - 1)];
    final episodes = source?.episodes ?? const [];
    if (episodes.isEmpty) {
      return Stack(
        children: [
          const Center(
            child: Text('暂无选集', style: TextStyle(color: Colors.white70)),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            left: 8,
            child: _backButton(),
          ),
        ],
      );
    }
    return Stack(
      children: [
        PageView.builder(
          controller: _pageController,
          scrollDirection: Axis.vertical,
          itemCount: episodes.length,
          onPageChanged: (i) => setState(() => _activeIndex = i),
          itemBuilder: (context, index) {
            return _DramaEpisodeView(
              key: ValueKey('ep-${detail.item.id}-${source?.code}-$index'),
              detail: detail,
              sourceIndex: _sourceIndex,
              episodeIndex: index,
              isActive: index == _activeIndex,
              api: _api,
              initialPositionSeconds: (index == _activeIndex)
                  ? _currentPositionSeconds
                  : 0,
              onPositionChanged: (pos) {
                if (index == _activeIndex) _currentPositionSeconds = pos;
              },
              onNext: () {
                if (index + 1 < episodes.length && _pageController.hasClients) {
                  _pageController.animateToPage(
                    index + 1,
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOut,
                  );
                }
              },
              onOpenEpisodes: _showEpisodePicker,
              onSwitchSource: _switchSource,
            );
          },
        ),
        Positioned(
          top: MediaQuery.paddingOf(context).top + 8,
          left: 8,
          child: _backButton(),
        ),
      ],
    );
  }

  Widget _backButton() {
    return Material(
      color: Colors.black.withValues(alpha: 0.35),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: _pop,
        child: const SizedBox(
          width: 40,
          height: 40,
          child: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
            size: 20,
          ),
        ),
      ),
    );
  }
}

class _DramaEpisodeView extends StatefulWidget {
  const _DramaEpisodeView({
    super.key,
    required this.detail,
    required this.sourceIndex,
    required this.episodeIndex,
    required this.isActive,
    required this.api,
    this.initialPositionSeconds = 0,
    this.onPositionChanged,
    required this.onNext,
    required this.onOpenEpisodes,
    this.onSwitchSource,
  });

  final VideoDetail detail;
  final int sourceIndex;
  final int episodeIndex;
  final bool isActive;
  final MobileApi api;
  final int initialPositionSeconds;
  final ValueChanged<int>? onPositionChanged;
  final VoidCallback onNext;
  final VoidCallback onOpenEpisodes;
  final VoidCallback? onSwitchSource;

  @override
  State<_DramaEpisodeView> createState() => _DramaEpisodeViewState();
}

class _DramaEpisodeViewState extends State<_DramaEpisodeView> {
  VideoPlayerController? _controller;
  int _playGeneration = 0;
  bool _loading = false;
  String? _error;
  bool _danmaku = true;
  int _lastHistorySaveSecond = -1;
  bool _isPlaying = false;
  bool _userPaused = false;
  bool _speedBoosting = false;
  bool _favorite = false;
  bool _liked = false;
  bool _busy = false;
  final _commentController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _restoreStatus();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _DramaEpisodeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive ||
        oldWidget.episodeIndex != widget.episodeIndex ||
        oldWidget.sourceIndex != widget.sourceIndex) {
      _sync();
    }
  }

  @override
  void dispose() {
    _saveWatchProgress();
    _playGeneration++;
    _controller?.dispose();
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _restoreStatus() async {
    try {
      final values = await Future.wait<bool>([
        widget.api.isFavorite(widget.detail.item.id, mid: AppConfig.dramaMid),
        widget.api.isLiked(widget.detail.item.id, mid: AppConfig.dramaMid),
      ]);
      if (mounted)
        setState(() {
          _favorite = values[0];
          _liked = values[1];
        });
    } catch (_) {}
  }

  Future<void> _toggleFavorite() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _favorite = !_favorite;
    });
    try {
      await widget.api.toggleFavorite(
        vodId: widget.detail.item.id,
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
    if (_busy) return;
    setState(() {
      _busy = true;
      _liked = !_liked;
    });
    try {
      await widget.api.toggleLike(
        vodId: widget.detail.item.id,
        like: _liked,
        mid: AppConfig.dramaMid,
      );
    } catch (_) {
      if (mounted) setState(() => _liked = !_liked);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openComments() async {
    final comments = await widget.api.fetchComments(
      widget.detail.item.id,
      mid: AppConfig.dramaMid,
    );
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            18,
            18,
            MediaQuery.viewInsetsOf(sheetContext).bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: Colors.white,
                    ),
                    onPressed: () => Navigator.of(sheetContext).pop(),
                  ),
                  Expanded(
                    child: Text(
                      '评论和剧评 ${comments.total}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
              SizedBox(
                height: 260,
                child: comments.items.isEmpty
                    ? const Center(
                        child: Text(
                          '暂无评论',
                          style: TextStyle(color: Colors.white70),
                        ),
                      )
                    : ListView(
                        children: [
                          for (final comment in comments.items)
                            ListTile(
                              title: Text(
                                comment.name,
                                style: const TextStyle(color: Colors.white70),
                              ),
                              subtitle: Text(
                                comment.content,
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                        ],
                      ),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _commentController,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: '说点什么...',
                        hintStyle: const TextStyle(color: Colors.white54),
                        filled: true,
                        fillColor: Colors.white12,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.send_rounded, color: Colors.white),
                    onPressed: () async {
                      final text = _commentController.text.trim();
                      if (text.isEmpty) return;
                      try {
                        await widget.api.addComment(
                          widget.detail.item.id,
                          text,
                          mid: AppConfig.dramaMid,
                        );
                        _commentController.clear();
                        if (sheetContext.mounted)
                          Navigator.of(sheetContext).pop();
                      } catch (e) {
                        if (mounted)
                          ScaffoldMessenger.of(context)
                              .showSnackBar(SnackBar(content: Text('评论失败：$e')));
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _downloadCurrent() async {
    final sources = widget.detail.playSources;
    if (sources.isEmpty) return;
    final source = sources[widget.sourceIndex.clamp(0, sources.length - 1)];
    if (widget.episodeIndex < 0 ||
        widget.episodeIndex >= source.episodes.length)
      return;
    final ep = source.episodes[widget.episodeIndex];
    try {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('开始解析下载地址...'),
            duration: Duration(seconds: 1),
          ),
        );
      final resolvedUrl = await _resolveDramaPlayUrl(
        context,
        api: widget.api,
        rawUrl: ep.url,
        source: source,
      );
      if (resolvedUrl.isEmpty) throw Exception('无法获取下载地址');
      DownloadManager().addAndStartTask(
        vodId: widget.detail.item.id.toString(),
        vodName: widget.detail.item.name,
        vodPic: widget.detail.item.pic,
        url: resolvedUrl,
        referer: '',
        episode: ep.name.isNotEmpty ? ep.name : '第${widget.episodeIndex + 1}集',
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

  void _shareCurrent() {
    final name = widget.detail.item.name;
    final ep = widget.episodeIndex + 1;
    Share.share(
      '$name 第$ep集 ${widget.api.baseUrl}/v1/drama/detail?vod_id=${widget.detail.item.id}',
    );
  }

  Widget _action(
    IconData icon,
    Color color,
    String label,
    VoidCallback onTap,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 30),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 11),
          ),
        ],
      ),
    ),
  );

  Future<void> _sync() async {
    final generation = ++_playGeneration;
    final old = _controller;
    _controller = null;
    _isPlaying = false;
    if (old != null) {
      _saveWatchProgress(old);
      await old.dispose();
    }
    if (!widget.isActive || !mounted) return;
    final sources = widget.detail.playSources;
    if (sources.isEmpty) return;
    final source = sources[widget.sourceIndex.clamp(0, sources.length - 1)];
    if (widget.episodeIndex < 0 ||
        widget.episodeIndex >= source.episodes.length)
      return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final resolvedUrl = await _resolveDramaPlayUrl(
        context,
        api: widget.api,
        rawUrl: source.episodes[widget.episodeIndex].url,
        source: source,
      );
      if (!mounted || generation != _playGeneration) return;
      if (!isValidPlayUrl(resolvedUrl)) {
        setState(() {
          _loading = false;
          _error = '播放失败';
        });
        return;
      }
      final controller = VideoPlayerController.networkUrl(
        Uri.parse(resolvedUrl),
        httpHeaders: {
          if (source.referer.isNotEmpty) 'Referer': source.referer,
          'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/124.0 Mobile Safari/537.36',
        },
      );
      try {
        await controller.initialize();
      } catch (_) {
        await controller.dispose();
        rethrow;
      }
      if (!mounted || generation != _playGeneration) {
        await controller.dispose();
        return;
      }
      controller.setLooping(false);
      controller.addListener(() => _onChanged(controller));
      setState(() {
        _controller = controller;
        _loading = false;
        _isPlaying = true;
        _userPaused = false;
      });
      await controller.play();
      final seekTo = widget.initialPositionSeconds;
      if (seekTo > 0) {
        await controller.seekTo(Duration(seconds: seekTo));
      }
      unawaited(
        legacy_user.UserStore().addWatchHistory(
          legacy_user.WatchHistoryItem(
            mid: 13,
            videoId: widget.detail.item.id.toString(),
            episodeIndex: widget.episodeIndex,
            positionSeconds: seekTo,
            playFrom: source.code,
            timestamp: DateTime.now(),
            videoTitle: widget.detail.item.name,
            videoCover: widget.detail.item.pic,
          ),
        ),
      );
    } catch (e) {
      final failedController = _controller;
      _controller = null;
      _isPlaying = false;
      await failedController?.dispose();
      if (!mounted || generation != _playGeneration) return;
      setState(() {
        _loading = false;
        _error = '播放失败';
      });
    }
  }

  void _saveWatchProgress([VideoPlayerController? c]) {
    final controller = c ?? _controller;
    if (controller == null) return;
    final sources = widget.detail.playSources;
    if (sources.isEmpty) return;
    final source = sources[widget.sourceIndex.clamp(0, sources.length - 1)];
    final pos = controller.value.position.inSeconds;
    if (pos == _lastHistorySaveSecond) return;
    _lastHistorySaveSecond = pos;
    unawaited(
      legacy_user.UserStore().addWatchHistory(
        legacy_user.WatchHistoryItem(
          mid: 13,
          videoId: widget.detail.item.id.toString(),
          episodeIndex: widget.episodeIndex,
          positionSeconds: pos,
          playFrom: source.code,
          timestamp: DateTime.now(),
          videoTitle: widget.detail.item.name,
          videoCover: widget.detail.item.pic,
        ),
      ),
    );
  }

  void _onChanged(VideoPlayerController c) {
    if (!mounted || !identical(c, _controller)) return;
    if (c.value.hasError) {
      setState(() {
        _loading = false;
        _isPlaying = false;
        _error = '播放失败';
      });
      return;
    }
    final playing = c.value.isPlaying;
    final pos = c.value.position.inSeconds;
    if (playing != _isPlaying) {
      setState(() => _isPlaying = playing);
    }
    widget.onPositionChanged?.call(pos);
    if (pos - _lastHistorySaveSecond >= 5 || c.value.isCompleted) {
      _saveWatchProgress(c);
    }
    if (c.value.isCompleted) widget.onNext();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.detail.playSources.isEmpty
        ? 0
        : widget
              .detail
              .playSources[widget.sourceIndex.clamp(
                0,
                widget.detail.playSources.length - 1,
              )]
              .episodes
              .length;
    final title = widget.detail.item.name;
    final epName = widget.detail.playSources.isEmpty
        ? ''
        : widget
              .detail
              .playSources[widget.sourceIndex.clamp(
                0,
                widget.detail.playSources.length - 1,
              )]
              .episodes[widget.episodeIndex.clamp(0, total - 1)]
              .name;
    return GestureDetector(
      onLongPressStart: (_) {
        final c = _controller;
        if (c == null || !c.value.isInitialized) return;
        c.setPlaybackSpeed(2.0);
        setState(() => _speedBoosting = true);
      },
      onLongPressEnd: (_) {
        final c = _controller;
        if (c == null || !c.value.isInitialized) return;
        c.setPlaybackSpeed(1.0);
        if (mounted) setState(() => _speedBoosting = false);
      },
      onLongPressCancel: () {
        final c = _controller;
        c?.setPlaybackSpeed(1.0);
        if (mounted) setState(() => _speedBoosting = false);
      },
      onTap: () {
        final c = _controller;
        if (c == null || !c.value.isInitialized) return;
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
          if (_controller != null && _controller!.value.isInitialized)
            Center(
              child: SizedBox.expand(
                child: FittedBox(
                  fit: _controller!.value.aspectRatio >= 1
                      ? BoxFit.contain
                      : BoxFit.cover,
                  child: SizedBox(
                    width: _controller!.value.size.width,
                    height: _controller!.value.size.height,
                    child: VideoPlayer(_controller!),
                  ),
                ),
              ),
            )
          else
            CachedNetworkImage(
              imageUrl: widget.api.imageUrl(widget.detail.item.pic),
              fit: BoxFit.cover,
              errorWidget: (_, _, _) => const ColoredBox(color: Colors.black),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x66000000),
                  Colors.transparent,
                  Color(0xCC000000),
                ],
                stops: [0, .4, 1],
              ),
            ),
          ),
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
                  () => widget.onSwitchSource?.call(),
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
                _action(Icons.share_rounded, Colors.white, '分享', _shareCurrent),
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
                const SizedBox(height: 10),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (epName.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      epName,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: GestureDetector(
              onTap: widget.onOpenEpisodes,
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
                            '观看完整短剧·全$total集',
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
                    if (_controller != null && _controller!.value.isInitialized)
                      VideoProgressIndicator(
                        _controller!,
                        allowScrubbing: true,
                        padding: EdgeInsets.zero,
                        colors: const VideoProgressColors(
                          playedColor: Colors.white,
                          bufferedColor: Colors.white38,
                          backgroundColor: Colors.white24,
                        ),
                      )
                    else
                      Container(height: 2, color: Colors.white24),
                  ],
                ),
              ),
            ),
          ),
          if (_loading)
            const Center(child: CircularProgressIndicator(color: Colors.white)),
          if (_error != null)
            const Positioned.fill(
              child: Center(
                child: Text('播放失败', style: TextStyle(color: Colors.white70)),
              ),
            ),
          if (_userPaused && !_loading && _error == null)
            const Center(
              child: Icon(
                Icons.play_circle_outline_rounded,
                color: Colors.white70,
                size: 68,
              ),
            ),
          if (_speedBoosting)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 110,
              left: 0,
              right: 0,
              child: const Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0x66000000),
                    borderRadius: BorderRadius.all(Radius.circular(16)),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.fast_forward_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                        SizedBox(width: 4),
                        Text(
                          '2x 倍速播放中',
                          style: TextStyle(color: Colors.white, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

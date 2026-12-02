import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/app_config.dart';
import '../core/format.dart';
import '../core/models/content_models.dart';
import '../core/navigation.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';
import 'detail_page.dart';
import '../reference/models/user_model.dart' as legacy_user;
import '../reference/utils/history_navigation.dart';
import '../core/session.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  final MobileApi _api = MobileApi.instance;
  final ScrollController _scrollController = ScrollController();

  List<HistoryItem> _items = const [];
  List<legacy_user.WatchHistoryItem> _allHistory = const [];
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
  int _selectedMid = 1;
  int _loadGeneration = 0;
  int _localLoadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _fetch(1);
    _loadAllHistory();
  }

  Future<void> _loadAllHistory() async {
    final generation = ++_localLoadGeneration;
    await legacy_user.UserStore().loadWatchHistory();
    if (!mounted || generation != _localLoadGeneration) return;
    setState(() => _allHistory = legacy_user.UserStore().watchHistory);
    if (!Session.instance.isLoggedIn) return;
    try {
      final mids = _modules
          .map(
            (module) => module.$1 == AppConfig.dramaMid
                ? AppConfig.videoMid
                : module.$1,
          )
          .toSet();
      final groups = await Future.wait(
        mids.map((mid) => _api.fetchHistoryForModule(mid: mid)),
      );
      if (!mounted || generation != _localLoadGeneration) return;
      final merged = <legacy_user.WatchHistoryItem>[..._allHistory];
      for (var i = 0; i < groups.length; i++) {
        final requestedMid = mids.elementAt(i);
        for (final item in groups[i].items) {
          final canonicalMid =
              requestedMid == AppConfig.videoMid &&
                  _modules.any((module) => module.$1 == AppConfig.dramaMid) &&
                  item.mid == AppConfig.dramaMid
              ? AppConfig.dramaMid
              : requestedMid;
          final local = legacy_user.WatchHistoryItem(
            historyId: item.id.toString(),
            mid: canonicalMid,
            videoId: item.vodId.toString(),
            episodeIndex: item.episodeIndex,
            positionSeconds: item.progress,
            durationSeconds: item.duration,
            playFrom: item.playSource,
            timestamp: item.time > 0
                ? DateTime.fromMillisecondsSinceEpoch(item.time * 1000)
                : DateTime.now(),
            videoTitle: item.name,
            videoCover: _api.imageUrl(item.pic),
          );
          final duplicate = merged.indexWhere(
            (row) =>
                row.mid == local.mid &&
                row.videoId == local.videoId &&
                row.episodeIndex == local.episodeIndex,
          );
          if (duplicate < 0) merged.add(local);
        }
      }
      merged.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      await legacy_user.UserStore().saveWatchHistoryList(merged);
      if (mounted && generation == _localLoadGeneration) {
        setState(() => _allHistory = merged);
      }
    } catch (_) {}
  }

  List<legacy_user.WatchHistoryItem> get _selectedHistory =>
      _allHistory.where((item) => item.mid == _selectedMid).toList();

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

  Future<void> _fetch(int page) async {
    final generation = _loadGeneration;
    if (page == 1) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      final result = await _api.fetchHistoryForModule(
        mid: _selectedMid,
        page: page,
        limit: 20,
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

  Future<void> _remove(HistoryItem item) async {
    if (_removingIds.contains(item.id)) return;
    setState(() => _removingIds.add(item.id));
    try {
      if (item.id > 0) await _api.deleteHistory(item.id);
      final localHistory = legacy_user.UserStore().watchHistory
          .where(
            (local) =>
                !(local.mid == item.mid &&
                    local.videoId == item.vodId.toString() &&
                    local.episodeIndex == item.episodeIndex),
          )
          .toList();
      await legacy_user.UserStore().saveWatchHistoryList(localHistory);
      if (!mounted) return;
      setState(() {
        _items = _items.where((it) => it.id != item.id).toList(growable: false);
        _allHistory = localHistory;
        _removingIds.remove(item.id);
      });
      showGlassMessage(context, '已删除记录');
    } catch (error) {
      if (!mounted) return;
      setState(() => _removingIds.remove(item.id));
      showGlassMessage(
        context,
        error.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  Future<void> _clearAll() async {
    if (_selectedHistory.isEmpty && _items.isEmpty && _pages == 0) return;
    final confirmed = await showGlassSheet<bool>(
      context,
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            '清空观看历史',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: GlassPalette.ink,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            '将删除所有观看历史记录。',
            style: TextStyle(fontSize: 12.5, color: GlassPalette.inkFaint),
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            child: GradientButton(
              label: '确认清空',
              icon: Icons.delete_sweep_rounded,
              gradient: GlassPalette.warmGradient,
              onTap: () => Navigator.of(sheetContext).pop(true),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.of(sheetContext).pop(false),
            child: const Text('取消'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final selectedMid = _selectedMid;
    var failed = false;
    try {
      var page = 1;
      var pages = 1;
      while (page <= pages) {
        final all = await _api.fetchHistoryForModule(
          mid: selectedMid,
          page: page,
          limit: 100,
        );
        pages = all.pages;
        for (final record in all.items) {
          try {
            if (record.id > 0) await _api.deleteHistory(record.id);
          } catch (_) {
            failed = true;
          }
        }
        page++;
      }
    } catch (error) {
      if (mounted) showGlassMessage(context, '读取完整历史失败：$error');
      return;
    }
    final remaining = legacy_user.UserStore().watchHistory
        .where((item) => item.mid != selectedMid)
        .where(
          (item) =>
              selectedMid != AppConfig.dramaMid ||
              item.mid != AppConfig.videoMid,
        )
        .toList();
    await legacy_user.UserStore().saveWatchHistoryList(remaining);
    if (!mounted) return;
    if (!failed) {
      setState(() {
        _items = const [];
        _allHistory = remaining;
        _page = 0;
        _pages = 0;
      });
      showGlassMessage(context, '历史记录已清空');
    } else {
      await _fetch(1);
      if (mounted) showGlassMessage(context, '部分历史记录删除失败，请重试');
    }
  }

  void _selectModule(int mid) {
    if (_selectedMid == mid) return;
    _loadGeneration++;
    _localLoadGeneration++;
    setState(() {
      _selectedMid = mid;
      _items = const [];
      _page = 0;
      _pages = 0;
      _error = null;
    });
    _fetch(1);
  }

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      child: Column(
        children: [
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final module in _modules)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(module.$2),
                      selected: _selectedMid == module.$1,
                      onSelected: (_) => _selectModule(module.$1),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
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
                const Expanded(
                  child: Text(
                    '观看历史',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: GlassPalette.ink,
                    ),
                  ),
                ),
                GlassPill(
                  label: '清空',
                  icon: Icons.delete_outline_rounded,
                  compact: true,
                  onTap:
                      _items.isEmpty && _selectedHistory.isEmpty && _pages == 0
                      ? null
                      : _clearAll,
                ),
              ],
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const GlassLoading(label: '正在加载历史');
    if (_error != null && _items.isEmpty && _selectedHistory.isEmpty) {
      return GlassErrorView(message: _error!, onRetry: () => _fetch(1));
    }
    if (_items.isEmpty && _selectedHistory.isNotEmpty) {
      return RefreshIndicator(
        onRefresh: _loadAllHistory,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: _selectedHistory.length,
          itemBuilder: (context, index) {
            final item = _selectedHistory[index];
            final image = MobileApi.instance.imageUrl(item.videoCover);
            return ListTile(
              leading: SizedBox(
                width: 56,
                child: image.isEmpty
                    ? const Icon(Icons.movie_outlined)
                    : CachedNetworkImage(imageUrl: image, fit: BoxFit.cover),
              ),
              title: Text(item.videoTitle),
              subtitle: Text('第 ${item.episodeIndex + 1} 集'),
              onTap: () => openWatchHistoryDetail(context, item),
            );
          },
        ),
      );
    }
    if (_items.isEmpty && _selectedHistory.isEmpty) {
      return const GlassEmpty(message: '还没有观看记录', icon: Icons.history_rounded);
    }

    return RefreshIndicator(
      onRefresh: () => _fetch(1),
      color: GlassPalette.accent,
      backgroundColor: const Color(0xFF0B1224),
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
          return _HistoryCard(
            item: item,
            removing: _removingIds.contains(item.id),
            onTap: () {
              final matches = _selectedHistory.where(
                (row) => row.videoId == item.vodId.toString(),
              );
              final record = matches.isEmpty ? null : matches.first;
              if (record != null) {
                openWatchHistoryDetail(context, record);
              } else {
                openGlassPage(context, DetailPage(vodId: item.vodId));
              }
            },
            onRemove: () => _remove(item),
          );
        },
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.item,
    required this.removing,
    required this.onTap,
    required this.onRemove,
  });

  final HistoryItem item;
  final bool removing;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final image = MobileApi.instance.imageUrl(item.pic);
    final progressText = item.duration > 0
        ? '${formatDuration(Duration(seconds: item.progress))} / ${formatDuration(Duration(seconds: item.duration))}'
        : '已观看 ${formatDuration(Duration(seconds: item.progress))}';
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
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: LinearProgressIndicator(
                        value: item.percent.clamp(0.0, 1.0),
                        minHeight: 3,
                        backgroundColor: Colors.black.withValues(alpha: 0.25),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          GlassPalette.accent,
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
                    '第 ${item.episodeIndex + 1} 集 · $progressText',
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
                  : Icons.delete_outline_rounded,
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

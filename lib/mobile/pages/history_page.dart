import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/app_config.dart';
import '../core/format.dart';
import '../core/models/content_models.dart';
import '../core/models/paged.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';
import '../reference/models/user_model.dart' as legacy_user;
import '../reference/utils/history_navigation.dart';
import '../core/session.dart';

class _HistoryCacheEntry {
  const _HistoryCacheEntry({required this.items, required this.loadedAt});

  final List<dynamic> items;
  final DateTime loadedAt;

  bool isFresh(Duration ttl, DateTime now) {
    final age = now.difference(loadedAt);
    return !age.isNegative && age < ttl;
  }
}

const _historyCacheTtl = Duration(seconds: 30);
final _historyCache = <String, _HistoryCacheEntry>{};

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
  int _selectedMid = 0; // 0=全部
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
      final mids = _modules.map((module) => module.$1).toSet();
      final groups = await Future.wait(
        mids.map((mid) => _api.fetchHistoryForModule(mid: mid)),
      );
      if (!mounted || generation != _localLoadGeneration) return;
      final merged = <legacy_user.WatchHistoryItem>[..._allHistory];
      for (var i = 0; i < groups.length; i++) {
        final requestedMid = mids.elementAt(i);
        for (final item in groups[i].items) {
          if (item.mid > 0 && item.mid != requestedMid) continue;
          final duplicate = merged.indexWhere(
            (row) =>
                row.mid == requestedMid && row.videoId == item.vodId.toString(),
          );
          final fallback = duplicate < 0 ? null : merged[duplicate];
          final local = _historyFromServer(
            item,
            requestedMid,
            fallback: fallback,
          );
          if (duplicate < 0) {
            merged.add(local);
          } else {
            final shouldReplace =
                !local.timestamp.isBefore(fallback!.timestamp) ||
                local.episodeIndex > fallback.episodeIndex;
            if (shouldReplace) merged[duplicate] = local;
          }
        }
      }
      merged.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      await legacy_user.UserStore().saveWatchHistoryList(merged);
      if (mounted && generation == _localLoadGeneration) {
        setState(() => _allHistory = merged);
      }
    } catch (_) {}
  }

  legacy_user.WatchHistoryItem _historyFromServer(
    HistoryItem item,
    int mid, {
    legacy_user.WatchHistoryItem? fallback,
  }) {
    final hasServerName = item.name.trim().isNotEmpty && item.name != '未命名影片';
    final cover = item.pic.trim().isNotEmpty
        ? item.pic
        : fallback?.videoCover ?? '';
    return legacy_user.WatchHistoryItem(
      historyId: item.id.toString(),
      mid: mid,
      videoId: item.vodId.toString(),
      episodeIndex: item.episodeIndex,
      positionSeconds: item.progress,
      durationSeconds: item.duration,
      playFrom: item.playSource,
      timestamp: item.time > 0
          ? DateTime.fromMillisecondsSinceEpoch(item.time * 1000)
          : fallback?.timestamp ?? DateTime.fromMillisecondsSinceEpoch(0),
      videoTitle: hasServerName ? item.name : fallback?.videoTitle ?? item.name,
      videoCover: _api.imageUrl(cover),
    );
  }

  List<legacy_user.WatchHistoryItem> get _selectedHistory => _selectedMid == 0
      ? List<legacy_user.WatchHistoryItem>.from(_allHistory)
      : _allHistory.where((item) => item.mid == _selectedMid).toList();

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

  String _historyCacheKey(int page) {
    final mid = _selectedMid == 0 ? 'all' : _selectedMid;
    return '$mid-$page';
  }

  bool _hasFreshHistoryCache(int page) {
    final cached = _historyCache[_historyCacheKey(page)];
    return cached != null && cached.isFresh(_historyCacheTtl, DateTime.now());
  }

  Future<void> _fetch(int page) async {
    final generation = _loadGeneration;
    if (!_hasFreshHistoryCache(page)) {
      // Cache miss or stale → 设置 loading 并发起请求
      if (page == 1) {
        setState(() {
          _loading = true;
          _error = null;
        });
      } else {
        setState(() => _loadingMore = true);
      }
    } else {
      // Cache hit → 直接用缓存，无需请求
      if (page == 1) {
        final cached = _historyCache[_historyCacheKey(page)]!.items;
        setState(() {
          _items = cached
              .map((e) => HistoryItem.fromMap(e as Map<String, dynamic>))
              .toList();
          _loading = false;
          _loadingMore = false;
        });
        return;
      } else {
        final cached = _historyCache[_historyCacheKey(page)]!.items;
        setState(() {
          _items = [
            ..._items,
            ...cached.map(
              (e) => HistoryItem.fromMap(e as Map<String, dynamic>),
            ),
          ];
          _loadingMore = false;
        });
        return;
      }
    }
    if (page == 1) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      Paged<HistoryItem> result;
      List<HistoryItem> incoming;
      if (_selectedMid == 0) {
        final groups = await Future.wait(
          _modules.map(
            (m) => _api.fetchHistoryForModule(mid: m.$1, page: page, limit: 20),
          ),
        );
        final merged = <HistoryItem>[];
        for (final g in groups) {
          merged.addAll(g.items);
        }
        merged.sort((a, b) => b.time.compareTo(a.time));
        incoming = merged;
        result = Paged<HistoryItem>(
          items: merged,
          page: page,
          limit: 20,
          total: merged.length,
          pages: 1,
        );
      } else {
        result = await _api.fetchHistoryForModule(
          mid: _selectedMid,
          page: page,
          limit: 20,
        );
        incoming = result.items
            .where((i) => i.mid == _selectedMid)
            .toList(growable: false);
      }
      if (generation != _loadGeneration) return;
      if (!mounted) return;
      final base = page == 1 ? <HistoryItem>[] : [..._items];
      final seen = base.map((e) => '${e.mid}-${e.vodId}').toSet();
      final deduped = <HistoryItem>[];
      for (final it in incoming) {
        if (seen.add('${it.mid}-${it.vodId}')) deduped.add(it);
      }
      setState(() {
        _items = [...base, ...deduped];
        _page = result.page;
        _pages = result.pages;
        _loading = false;
        _loadingMore = false;
      });
      // 缓存本次请求结果
      final cachedItems = page == 1
          ? _items.map((e) => e.toMap()).toList()
          : _items.map((e) => e.toMap()).toList();
      _historyCache[_historyCacheKey(page)] = _HistoryCacheEntry(
        items: cachedItems,
        loadedAt: DateTime.now(),
      );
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
                    local.videoId == item.vodId.toString()),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetText = isDark ? Colors.white : GlassPalette.ink;
    final sheetSub = isDark ? Colors.white70 : GlassPalette.inkSoft;
    final confirmed = await showGlassSheet<bool>(
      context,
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '清空观看历史',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: sheetText,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '将删除所有观看历史记录。',
            style: TextStyle(fontSize: 12.5, color: sheetSub),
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
            child: Text('取消', style: TextStyle(color: sheetSub)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final selectedMid = _selectedMid;
    var failed = false;
    try {
      final mids = selectedMid == 0
          ? _modules.map((e) => e.$1).toList()
          : <int>[selectedMid];
      for (final mid in mids) {
        var page = 1;
        var pages = 1;
        while (page <= pages) {
          final all = await _api.fetchHistoryForModule(
            mid: mid,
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
      }
    } catch (error) {
      if (mounted) showGlassMessage(context, '清空历史失败：$error');
      failed = true;
    }

    final remaining = legacy_user.UserStore().watchHistory.where((item) {
      if (selectedMid == 0) return false;
      if (selectedMid == AppConfig.dramaMid) {
        // 短剧记录可能以 mid=13 或 mid=1 存在
        return item.mid != AppConfig.dramaMid && item.mid != AppConfig.videoMid;
      }
      return item.mid != selectedMid;
    }).toList();
    await legacy_user.UserStore().saveWatchHistoryList(remaining);
    // 清空内存缓存，避免后续页面读到旧缓存
    _historyCache.clear();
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
      await _loadAllHistory();
      if (mounted) showGlassMessage(context, '部分历史记录删除失败，请重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = Theme.of(context).colorScheme.onSurface;
    return GlassScaffold(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: SizedBox(
              height: 40,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: GlassIconButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      size: 40,
                      iconSize: 18,
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                  Text(
                    '观看历史',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: GlassPill(
                      label: '清空',
                      icon: Icons.delete_outline_rounded,
                      compact: true,
                      onTap:
                          _items.isEmpty &&
                              _selectedHistory.isEmpty &&
                              _pages == 0
                          ? null
                          : _clearAll,
                    ),
                  ),
                ],
              ),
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
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          itemCount: _selectedHistory.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final local = _selectedHistory[index];
            final item = HistoryItem(
              id: int.tryParse(local.historyId) ?? 0,
              vodId: int.tryParse(local.videoId) ?? 0,
              name: local.videoTitle,
              pic: local.videoCover,
              episodeIndex: local.episodeIndex,
              progress: local.positionSeconds,
              duration: local.durationSeconds,
              time: local.timestamp.millisecondsSinceEpoch ~/ 1000,
              playSource: local.playFrom,
              mid: local.mid,
            );
            return _HistoryCard(
              item: item,
              local: local,
              mid: local.mid,
              removing: _removingIds.contains(item.id),
              onTap: () => openWatchHistoryDetail(context, local),
              onRemove: () => _remove(item),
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
      backgroundColor: Theme.of(context).colorScheme.surface,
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
          final itemMid = _selectedMid == 0 ? item.mid : _selectedMid;
          final matches = _selectedHistory.where(
            (row) => row.mid == itemMid && row.videoId == item.vodId.toString(),
          );
          final localRecord = matches.isEmpty ? null : matches.first;
          final serverRecord = _historyFromServer(
            item,
            itemMid,
            fallback: localRecord,
          );
          final useServerRecord =
              localRecord == null ||
              (item.time > 0 &&
                  item.time * 1000 >=
                      localRecord.timestamp.millisecondsSinceEpoch);
          return _HistoryCard(
            item: item,
            local: localRecord,
            mid: itemMid,
            removing: _removingIds.contains(item.id),
            onTap: () => openWatchHistoryDetail(
              context,
              useServerRecord ? serverRecord : localRecord,
            ),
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
    this.local,
    required this.mid,
    required this.removing,
    required this.onTap,
    required this.onRemove,
  });

  final HistoryItem item;
  final legacy_user.WatchHistoryItem? local;
  final int mid;
  final bool removing;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final localRecord = local;
    final localTime = localRecord == null
        ? 0
        : localRecord.timestamp.millisecondsSinceEpoch ~/ 1000;
    final useLocalRecord = localRecord != null && localTime > item.time;
    var imageSource = item.pic;
    var title = item.name;
    var episodeIndex = item.episodeIndex;
    var progress = item.progress;
    var duration = item.duration;
    var timestamp = item.time;
    if (localRecord != null) {
      if ((useLocalRecord || imageSource.trim().isEmpty) &&
          localRecord.videoCover.trim().isNotEmpty) {
        imageSource = localRecord.videoCover;
      }
      if ((useLocalRecord || title.trim().isEmpty || title == '未命名影片') &&
          localRecord.videoTitle.trim().isNotEmpty) {
        title = localRecord.videoTitle;
      }
      if (useLocalRecord) {
        episodeIndex = localRecord.episodeIndex;
        progress = localRecord.positionSeconds;
        duration = localRecord.durationSeconds;
        timestamp = localTime;
      }
    }
    final image = MobileApi.instance.imageUrl(imageSource);
    final percent = duration > 0 ? (progress / duration).clamp(0.0, 1.0) : 0.0;
    final bool isReadMid = mid == 2 || mid == 12;
    final typeLabel = switch (mid) {
      13 => '短剧',
      2 => '小说',
      12 => '漫画',
      _ => '剧集',
    };
    final String progressText;
    if (isReadMid) {
      progressText = '已读到第 ${episodeIndex + 1} 章';
    } else {
      progressText = duration > 0
          ? '${formatDuration(Duration(seconds: progress))} / ${formatDuration(Duration(seconds: duration))}'
          : '已观看 ${formatDuration(Duration(seconds: progress))}';
    }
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
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.58),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          typeLabel,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: LinearProgressIndicator(
                        value: percent,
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
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '第 ${episodeIndex + 1} ${mid == 2 || mid == 12 ? '章' : '集'} · $progressText',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    formatRelativeTime(timestamp),
                    style: TextStyle(
                      fontSize: 10.5,
                      color: colorScheme.onSurface.withValues(alpha: 0.6),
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

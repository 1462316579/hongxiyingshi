import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/models/video.dart';
import '../core/navigation.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/poster_card.dart';
import '../widgets/state_views.dart';
import 'detail_page.dart';

/// 排行榜:今日榜 + 分类榜。
class RankingPage extends StatefulWidget {
  const RankingPage({super.key});

  @override
  State<RankingPage> createState() => _RankingPageState();
}

class _RankingPageState extends State<RankingPage>
    with TickerProviderStateMixin {
  final _api = MobileApi.instance;

  late TabController _tab;
  List<CategoryItem> _types = const [];
  List<VideoItem> _topDay = const [];
  final Map<int, List<VideoItem>> _typeCache = {};
  final Map<int, bool> _typeLoading = {};
  bool _loadingTop = true;
  bool _loadingTypes = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 1, vsync: this)..addListener(_onTabChanged);
    _loadTop();
    _loadTypes();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _loadTop() async {
    setState(() {
      _loadingTop = true;
      _error = null;
    });
    try {
      final list = await _api.fetchTopDay();
      if (!mounted) return;
      setState(() => _topDay = list);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loadingTop = false);
    }
  }

  Future<void> _loadTypes() async {
    try {
      final types = await _api.fetchTypes();
      if (!mounted) return;
      _tab.removeListener(_onTabChanged);
      final previous = _tab;
      setState(() {
        _types = types;
        _tab = TabController(length: types.length + 1, vsync: this)
          ..addListener(_onTabChanged);
      });
      previous.dispose();
    } catch (_) {
      // 忽略,只有今日榜也可用
    } finally {
      if (mounted) setState(() => _loadingTypes = false);
    }
  }

  void _onTabChanged() {
    if (_tab.indexIsChanging) return;
    if (_tab.index == 0) return;
    final typeId = _types[_tab.index - 1].id;
    _loadTypeTop(typeId);
  }

  Future<void> _loadTypeTop(int typeId) async {
    if (_typeCache.containsKey(typeId)) {
      if (mounted && _tab.index > 0 && _types[_tab.index - 1].id == typeId) {
        setState(() {});
      }
      return;
    }
    if (_typeLoading[typeId] == true) return;
    setState(() => _typeLoading[typeId] = true);
    try {
      final result = await _api.fetchTop(typeId: typeId, limit: 50);
      if (!mounted) return;
      setState(() => _typeCache[typeId] = result.items);
    } catch (_) {
      if (mounted) setState(() => _typeCache[typeId] = const []);
    } finally {
      if (mounted) setState(() => _typeLoading[typeId] = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
            child: Row(
              children: [
                GlassIconButton(
                  icon: Icons.arrow_back_ios_new_rounded,
                  size: 40,
                  iconSize: 18,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: 12),
                const Text(
                  '排行榜',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: GlassPalette.ink,
                  ),
                ),
              ],
            ),
          ),
          TabBar(
            controller: _tab,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            onTap: (index) {
              if (index > 0) _loadTypeTop(_types[index - 1].id);
            },
            padding: const EdgeInsets.symmetric(horizontal: 8),
            labelColor: GlassPalette.accent,
            unselectedLabelColor: GlassPalette.inkSoft,
            indicatorColor: GlassPalette.accent,
            tabs: [
              const Tab(text: '今日榜'),
              for (final t in _types) Tab(text: t.name),
            ],
          ),
          Expanded(
            child: _loadingTypes && _topDay.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(
                    controller: _tab,
                    children: [
                      _buildTopDay(),
                      for (final t in _types) _buildTypeTop(t.id),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopDay() {
    if (_loadingTop) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return GlassErrorView(message: _error!, onRetry: _loadTop);
    }
    if (_topDay.isEmpty) {
      return const GlassEmpty(message: '今日暂无排行数据');
    }
    return RefreshIndicator(
      onRefresh: _loadTop,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 100),
        itemCount: _topDay.length,
        itemBuilder: (context, index) =>
            _RankTile(rank: index + 1, video: _topDay[index]),
      ),
    );
  }

  Widget _buildTypeTop(int typeId) {
    if (_typeLoading[typeId] == true && !_typeCache.containsKey(typeId)) {
      return const Center(child: CircularProgressIndicator());
    }
    final list = _typeCache[typeId];
    if (list == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (list.isEmpty) {
      return const GlassEmpty(message: '该分类暂无数据');
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 100),
      itemCount: list.length,
      itemBuilder: (context, index) =>
          _RankTile(rank: index + 1, video: list[index]),
    );
  }
}

class _RankTile extends StatelessWidget {
  const _RankTile({required this.rank, required this.video});

  final int rank;
  final VideoItem video;

  @override
  Widget build(BuildContext context) {
    final rankColor = switch (rank) {
      1 => GlassPalette.amber,
      2 => GlassPalette.accent,
      3 => GlassPalette.pink,
      _ => GlassPalette.inkSoft,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: LiquidGlass(
        radius: GlassPalette.radiusMd,
        blur: 12,
        padding: const EdgeInsets.all(10),
        child: InkWell(
          onTap: () => openGlassPage(context, DetailPage(vodId: video.id)),
          borderRadius: BorderRadius.circular(GlassPalette.radiusMd),
          child: Row(
            children: [
              SizedBox(
                width: 38,
                child: Center(
                  child: Text(
                    '$rank',
                    style: TextStyle(
                      fontSize: rank <= 3 ? 24 : 18,
                      fontWeight: FontWeight.w900,
                      color: rankColor,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 64,
                child: PosterCard(video: video, showTitle: false),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      video.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: GlassPalette.ink,
                      ),
                    ),
                    if (video.remarks.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        video.remarks,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: GlassPalette.inkFaint,
                        ),
                      ),
                    ],
                    if (video.score > 0) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            size: 13,
                            color: GlassPalette.amber,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            video.score.toStringAsFixed(1),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: GlassPalette.amber,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: GlassPalette.inkFaint,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

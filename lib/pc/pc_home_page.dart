import 'dart:async';

import 'package:flutter/material.dart';

import '../mobile/core/api/mobile_api.dart';
import '../mobile/core/app_config.dart';
import '../mobile/core/models/paged.dart';
import '../mobile/core/models/video.dart';
import 'pc_comic_detail_page.dart';
import 'pc_content_item.dart';
import 'pc_detail_page.dart';
import 'pc_novel_detail_page.dart';
import 'pc_theme.dart';
import 'pc_widgets.dart';
import 'pc_custom_ad.dart';

/// PC 首页：顶部轮播 + 剧集最新更新 + 短剧/小说/漫画最新更新。
class PcHomePage extends StatefulWidget {
  const PcHomePage({super.key});

  @override
  State<PcHomePage> createState() => _PcHomePageState();
}

class _PcHomePageState extends State<PcHomePage> {
  final MobileApi _api = MobileApi.instance;

  bool _loading = true;
  String? _error;

  List<VideoItem> _heroes = const [];
  int _heroIndex = 0;
  Timer? _heroTimer;
  final Map<int, String> _summaryCache = {};
  final Set<int> _summaryLoading = {};

  List<VideoItem> _latest = const [];
  bool _gridLoading = false;
  int _latestPage = 1;

  List<PcContentItem> _dramaLatest = const [];
  List<PcContentItem> _novelLatest = const [];
  List<PcContentItem> _comicLatest = const [];
  bool _sectionLoading = false;

  static const int _latestLimit = 8;
  static const int _sectionLimit = 8;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _heroTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final bannersFuture = _api
        .fetchBanners(limit: 8)
        .catchError((_) => <BannerItem>[]);
    final latestFuture = _api
        .fetchClassify(typeId: 0, page: 1, limit: _latestLimit)
        .catchError(
          (_) => Paged<VideoItem>(items: const [], limit: _latestLimit),
        );

    final banners = await bannersFuture;
    final latest = await latestFuture;

    if (!mounted) return;

    final heroes = <VideoItem>[];
    for (final b in banners) {
      heroes.add(VideoItem(id: b.vodId, name: b.name, pic: b.imageUrl));
    }
    setState(() {
      _heroes = heroes;
      _heroIndex = 0;
      _latest = latest.items;
      _latestPage = 1;
      _loading = false;
    });

    _startHeroTimer();
    final hero = _selectedHero;
    if (hero != null) _ensureSummary(hero.id);

    _loadSections();
  }

  Future<void> _loadSections() async {
    setState(() => _sectionLoading = true);
    final dramaFuture = _api
        .fetchDramaList(typeId: 0, page: 1, limit: _sectionLimit)
        .catchError((_) => Paged<Map<String, dynamic>>(items: const []));
    final novelFuture = _api
        .fetchNovelList(typeId: 0, page: 1, limit: _sectionLimit)
        .catchError((_) => Paged<Map<String, dynamic>>(items: const []));
    final comicFuture = _api
        .fetchComicList(typeId: 0, page: 1, limit: _sectionLimit)
        .catchError((_) => Paged<Map<String, dynamic>>(items: const []));

    final drama = await dramaFuture;
    final novel = await novelFuture;
    final comic = await comicFuture;
    if (!mounted) return;

    setState(() {
      _dramaLatest = drama.items
          .map((m) => PcContentItem.fromDrama(m))
          .where((v) => v.id > 0)
          .toList(growable: false);
      _novelLatest = novel.items
          .map((m) => PcContentItem.fromNovel(m))
          .where((v) => v.id > 0)
          .toList(growable: false);
      _comicLatest = comic.items
          .map((m) => PcContentItem.fromComic(m))
          .where((v) => v.id > 0)
          .toList(growable: false);
      _sectionLoading = false;
    });
  }

  void _startHeroTimer() {
    _heroTimer?.cancel();
    if (_heroes.length <= 1) return;
    _heroTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!mounted) return;
      setState(() => _heroIndex = (_heroIndex + 1) % _heroes.length);
      final hero = _selectedHero;
      if (hero != null) _ensureSummary(hero.id);
    });
  }

  VideoItem? get _selectedHero {
    if (_heroes.isEmpty) return null;
    return _heroes[_heroIndex % _heroes.length];
  }

  Future<void> _ensureSummary(int vodId) async {
    if (vodId <= 0) return;
    if (_summaryCache.containsKey(vodId) || _summaryLoading.contains(vodId)) {
      return;
    }
    _summaryLoading.add(vodId);
    try {
      final detail = await _api.fetchDetail(vodId);
      final text = detail.content.trim();
      if (text.isNotEmpty && mounted) {
        setState(() => _summaryCache[vodId] = text);
      }
    } catch (_) {
      // 摘要非必需，失败时使用 remarks 或占位。
    } finally {
      _summaryLoading.remove(vodId);
    }
  }

  Future<void> _shuffleLatest() async {
    if (_gridLoading) return;
    setState(() => _gridLoading = true);
    try {
      final nextPage = _latestPage + 1;
      var paged = await _api.fetchClassify(
        typeId: 0,
        page: nextPage,
        limit: _latestLimit,
      );
      if (paged.items.isEmpty) {
        paged = await _api.fetchClassify(
          typeId: 0,
          page: 1,
          limit: _latestLimit,
        );
        _latestPage = 1;
      } else {
        _latestPage = nextPage;
      }
      if (!mounted) return;
      setState(() => _latest = paged.items);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('换一换失败，请稍后重试')));
      }
    } finally {
      if (mounted) setState(() => _gridLoading = false);
    }
  }

  void _setHero(int index) {
    _heroTimer?.cancel();
    setState(() => _heroIndex = index);
    final hero = _selectedHero;
    if (hero != null) _ensureSummary(hero.id);
    _startHeroTimer();
  }

  void _open(PcContentItem item, {bool autoPlay = false}) {
    final Widget page = switch (item.kind) {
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

  void _openDetail(VideoItem item, {bool autoPlay = false}) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => PcDetailPage(vodId: item.id, autoPlay: autoPlay),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return PcStatusView(
        message: _error!,
        icon: Icons.cloud_off_rounded,
        onRetry: _load,
      );
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _PcNoticeBar(),
          const PcCustomAd(position: 2, height: 160),
          if (_heroes.isNotEmpty)
            _HeroBanner(
              heroes: _heroes,
              selectedIndex: _heroIndex,
              summaryCache: _summaryCache,
              onSelect: _setHero,
              onPlay: (v) => _openDetail(v, autoPlay: true),
              onDetail: (v) => _openDetail(v),
            ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 32),
            child: PcCustomAd(position: 0, height: 100),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 28, 32, 8),
            child: PcSectionHeader(
              title: '剧集最新更新',
              icon: Icons.schedule_rounded,
              actionLabel: '换一换',
              onAction: _gridLoading ? null : _shuffleLatest,
            ),
          ),
          if (_gridLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_latest.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: Text(
                  '暂无内容',
                  style: TextStyle(color: PcColors.textFaint),
                ),
              ),
            )
          else
            _LatestGrid(items: _latest, onOpen: _openDetail),
          const SizedBox(height: 32),
          _PcHomeSection(
            title: '短剧最新更新',
            icon: Icons.bolt_rounded,
            kind: PcContentKind.drama,
            items: _dramaLatest,
            loading: _sectionLoading,
            onOpen: _open,
          ),
          _PcHomeSection(
            title: '小说最新更新',
            icon: Icons.menu_book_rounded,
            kind: PcContentKind.novel,
            items: _novelLatest,
            loading: _sectionLoading,
            onOpen: _open,
          ),
          _PcHomeSection(
            title: '漫画最新更新',
            icon: Icons.image_rounded,
            kind: PcContentKind.comic,
            items: _comicLatest,
            loading: _sectionLoading,
            onOpen: _open,
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}

class _PcHomeSection extends StatelessWidget {
  const _PcHomeSection({
    required this.title,
    required this.icon,
    required this.kind,
    required this.items,
    required this.loading,
    required this.onOpen,
  });

  final String title;
  final IconData icon;
  final PcContentKind kind;
  final List<PcContentItem> items;
  final bool loading;
  final void Function(PcContentItem item, {bool autoPlay}) onOpen;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 16, 32, 8),
            child: PcSectionHeader(title: title, icon: icon),
          ),
          if (loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32, horizontal: 32),
              child: Text('暂无内容', style: TextStyle(color: PcColors.textFaint)),
            )
          else
            _GenericGrid(items: items, kind: kind, onOpen: onOpen),
        ],
      ),
    );
  }
}

class _GenericGrid extends StatelessWidget {
  const _GenericGrid({
    required this.items,
    required this.kind,
    required this.onOpen,
  });

  final List<PcContentItem> items;
  final PcContentKind kind;
  final void Function(PcContentItem item, {bool autoPlay}) onOpen;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = (constraints.maxWidth / 260).floor().clamp(3, 6);
          const spacing = 20.0;
          final cardWidth =
              (constraints.maxWidth - spacing * (columns - 1)) / columns;
          final aspectRatio = cardWidth / (cardWidth * 1.5 + 56);

          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: spacing,
              crossAxisSpacing: spacing,
              childAspectRatio: aspectRatio,
            ),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              return PcPosterCard(
                item: item.toVideoItem(),
                title: item.title,
                subtitle: item.subtitle.isNotEmpty
                    ? item.subtitle
                    : item.remarks.isNotEmpty
                    ? item.remarks
                    : _kindLabel(item.kind),
                onTap: () => onOpen(item),
                onPlay: () => onOpen(item, autoPlay: true),
              );
            },
          );
        },
      ),
    );
  }

  String _kindLabel(PcContentKind kind) => switch (kind) {
    PcContentKind.video => '剧集',
    PcContentKind.drama => '短剧',
    PcContentKind.novel => '小说',
    PcContentKind.comic => '漫画',
  };
}

class _LatestGrid extends StatelessWidget {
  const _LatestGrid({required this.items, required this.onOpen});

  final List<VideoItem> items;
  final void Function(VideoItem item, {bool autoPlay}) onOpen;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = (constraints.maxWidth / 260).floor().clamp(3, 6);
          const spacing = 20.0;
          final cardWidth =
              (constraints.maxWidth - spacing * (columns - 1)) / columns;
          final aspectRatio = cardWidth / (cardWidth * 1.5 + 56);

          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: spacing,
              crossAxisSpacing: spacing,
              childAspectRatio: aspectRatio,
            ),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              return PcPosterCard(
                item: item,
                onTap: () => onOpen(item, autoPlay: false),
                onPlay: () => onOpen(item, autoPlay: true),
              );
            },
          );
        },
      ),
    );
  }
}

class _HeroBanner extends StatelessWidget {
  const _HeroBanner({
    required this.heroes,
    required this.selectedIndex,
    required this.summaryCache,
    required this.onSelect,
    required this.onPlay,
    required this.onDetail,
  });

  final List<VideoItem> heroes;
  final int selectedIndex;
  final Map<int, String> summaryCache;
  final ValueChanged<int> onSelect;
  final ValueChanged<VideoItem> onPlay;
  final ValueChanged<VideoItem> onDetail;

  @override
  Widget build(BuildContext context) {
    final hero = heroes.isEmpty
        ? VideoItem(id: 0, name: AppConfig.appName, pic: '')
        : heroes[selectedIndex % heroes.length];

    return LayoutBuilder(
      builder: (context, constraints) {
        final height = (constraints.maxWidth * 0.46).clamp(380.0, 560.0);
        final contentWidth = (constraints.maxWidth * 0.52).clamp(320.0, 720.0);

        return Container(
          height: height,
          width: double.infinity,
          margin: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: PcColors.line),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.4),
                blurRadius: 30,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (hero.pic.isNotEmpty)
                PcNetworkImage(url: hero.pic, fit: BoxFit.cover)
              else
                const PcImageFallback(icon: Icons.auto_awesome_rounded),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Colors.black.withValues(alpha: 0.85),
                        Colors.black.withValues(alpha: 0.35),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.45, 0.75],
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: const DecoratedBox(
                  decoration: BoxDecoration(gradient: PcColors.heroFade),
                ),
              ),
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(48, 44, 48, 40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: PcColors.accent.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: PcColors.accent.withValues(alpha: 0.4),
                          ),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.local_fire_department_rounded,
                              size: 14,
                              color: PcColors.accent,
                            ),
                            SizedBox(width: 6),
                            Text(
                              '本周热播',
                              style: TextStyle(
                                color: PcColors.accent,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      SizedBox(
                        width: contentWidth,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              hero.name.isNotEmpty ? hero.name : '推荐',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 42,
                                height: 1.1,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.8,
                                shadows: [
                                  Shadow(color: Colors.black54, blurRadius: 18),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            _HeroMeta(hero: hero),
                            const SizedBox(height: 14),
                            if (_summaryText(
                              hero,
                              summaryCache,
                            ).isNotEmpty) ...[
                              Text(
                                _summaryText(hero, summaryCache),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xD9FFFFFF),
                                  fontSize: 14.5,
                                  height: 1.5,
                                ),
                              ),
                              const SizedBox(height: 18),
                            ],
                            Row(
                              children: [
                                FilledButton.icon(
                                  onPressed: () => onPlay(hero),
                                  icon: const Icon(
                                    Icons.play_arrow_rounded,
                                    size: 22,
                                  ),
                                  label: const Text('立即播放'),
                                ),
                                const SizedBox(width: 12),
                                OutlinedButton.icon(
                                  onPressed: () => onDetail(hero),
                                  icon: const Icon(
                                    Icons.info_outline_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('查看详情'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (heroes.length > 1) ...[
                        const Spacer(),
                        _HeroThumbnails(
                          heroes: heroes,
                          selectedIndex: selectedIndex,
                          onSelect: onSelect,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _summaryText(VideoItem hero, Map<int, String> cache) {
    final cached = cache[hero.id];
    if (cached != null && cached.trim().isNotEmpty) return cached.trim();
    return hero.remarks.trim();
  }
}

class _HeroMeta extends StatelessWidget {
  const _HeroMeta({required this.hero});

  final VideoItem hero;

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[];
    if (hero.score > 0) {
      chips.add(
        _MetaChip(
          text: hero.score.toStringAsFixed(1),
          icon: Icons.star_rounded,
          color: PcColors.amber,
        ),
      );
    }
    if (hero.year.isNotEmpty) chips.add(_MetaChip(text: hero.year));
    if (hero.area.isNotEmpty) chips.add(_MetaChip(text: hero.area));
    if (hero.lang.isNotEmpty) chips.add(_MetaChip(text: hero.lang));
    if (hero.remarks.isNotEmpty && hero.remarks != hero.name) {
      chips.add(_MetaChip(text: hero.remarks));
    }
    if (chips.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 8, runSpacing: 8, children: chips);
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.text, this.icon, this.color});

  final String text;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color ?? PcColors.textSoft),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: TextStyle(
              color: color ?? PcColors.textSoft,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroThumbnails extends StatelessWidget {
  const _HeroThumbnails({
    required this.heroes,
    required this.selectedIndex,
    required this.onSelect,
  });

  final List<VideoItem> heroes;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final count = heroes.length < 5 ? heroes.length : 5;
    return SizedBox(
      height: 74,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: count,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final item = heroes[index];
          final selected = index == selectedIndex % heroes.length;
          return MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => onSelect(index),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 116,
                height: 66,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: selected ? PcColors.accent : Colors.white24,
                    width: selected ? 2 : 1,
                  ),
                  boxShadow: selected
                      ? [
                          BoxShadow(
                            color: PcColors.accent.withValues(alpha: 0.25),
                            blurRadius: 12,
                          ),
                        ]
                      : null,
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PcNetworkImage(url: item.pic),
                    Positioned.fill(
                      child: AnimatedOpacity(
                        opacity: selected ? 0 : 0.45,
                        duration: const Duration(milliseconds: 160),
                        child: const ColoredBox(color: Colors.black),
                      ),
                    ),
                    if (item.name.isNotEmpty)
                      Positioned(
                        left: 4,
                        right: 4,
                        bottom: 3,
                        child: Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            shadows: [
                              Shadow(color: Colors.black, blurRadius: 4),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PcNoticeBar extends StatefulWidget {
  const _PcNoticeBar();
  @override
  State<_PcNoticeBar> createState() => _PcNoticeBarState();
}

class _PcNoticeBarState extends State<_PcNoticeBar> {
  String _text = '';
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await MobileApi.instance.fetchNotices(page: 1, limit: 1);
      if (!mounted) return;
      if (res.items.isNotEmpty) {
        final n = res.items.first;
        final t = (n.title.isNotEmpty ? n.title : n.content).trim();
        if (t.isNotEmpty) setState(() => _text = t);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 12, 32, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: PcColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: PcColors.line),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.campaign_rounded,
              color: PcColors.accent,
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: PcColors.textSoft, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

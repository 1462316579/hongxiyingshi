import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/app_config.dart';
import '../core/api/mobile_api.dart';
import '../core/reader_settings.dart';
import '../core/models/content_chapters.dart';
import '../core/models/json_utils.dart';
import '../core/navigation.dart';
import '../reference/models/user_model.dart' as legacy_user;
import '../reference/services/download_manager.dart';
import '../reference/services/media_share.dart';

import 'dart:async';

import 'module_content_list.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';

/// 漫画列表。
class ComicPage extends StatefulWidget {
  const ComicPage({super.key, this.asTab = false});

  final bool asTab;

  @override
  State<ComicPage> createState() => _ComicPageState();
}

class _ComicPageState extends State<ComicPage> {
  @override
  Widget build(BuildContext context) {
    return ModuleContentList(
      title: '漫画',
      mid: 12,
      asTab: widget.asTab,
      showFeatured: false,
      onItemTap: (item) {
        final id = asInt(item['manga_id'] ?? item['id']);
        if (id <= 0) return;
        openGlassPage(
          context,
          ComicDetailPage(
            mangaId: id,
            title: asString(item['manga_name'] ?? item['name'] ?? '漫画'),
          ),
        );
      },
    );
  }
}

/// 漫画详情(简介 + 线路 + 章节列表)。
class ComicDetailPage extends StatefulWidget {
  const ComicDetailPage({
    super.key,
    required this.mangaId,
    required this.title,
  });

  final int mangaId;
  final String title;

  @override
  State<ComicDetailPage> createState() => _ComicDetailPageState();
}

class _ComicDetailPageState extends State<ComicDetailPage> {
  final _api = MobileApi.instance;
  Map<String, dynamic>? _detail;
  List<ContentChapterSource> _sources = const [];
  int _sourceIndex = 0;
  bool _loading = true;
  String? _error;
  bool _reversed = false;
  int _loadGeneration = 0;

  List<ContentChapter> get _chapters => _sources.isEmpty
      ? const []
      : _sources[_sourceIndex.clamp(0, _sources.length - 1)].chapters;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await _api.fetchComicDetail(widget.mangaId);
      final c = await _api.fetchComicChapters(widget.mangaId);
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _detail = d;
        _sources = parseChapterSources(
          c,
          fallbackUnit: '话',
          baseUrl: _api.baseUrl,
        );
        _sourceIndex = 0;
      });
    } catch (e) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  void _shareComic() {
    showMediaShareSheet(
      context: context,
      title: _name,
      posterUrl: _api.imageUrl(_pic),
      shareUrl: '${_api.baseUrl}/v1/comic/detail?manga_id=${widget.mangaId}',
    );
  }

  Future<void> _downloadComic() async {
    var added = 0;
    for (final chapter in _chapters) {
      final resolved = await _api.resolveReaderUrl(
        _sources[_sourceIndex].from,
        chapter.url,
        mid: AppConfig.comicMid,
      );
      final images = parseChapterImages(resolved)
          .map(_api.imageUrl)
          .toList(growable: false);
      if (images.isEmpty) continue;
      DownloadManager().addAndStartTask(
        vodId: widget.mangaId.toString(),
        vodName: _name,
        vodPic: _pic,
        url: images.first,
        referer: '',
        episode: chapter.name,
        forceFormat: '',
        mid: AppConfig.comicMid,
        contentType: 'comic',
        assetUrls: images,
      );
      added++;
    }
    if (mounted) {
      showGlassMessage(context, added == 0 ? '暂无可下载章节' : '已添加 $added 话到下载');
    }
  }

  String get _name =>
      asString(_detail?['manga_name'] ?? _detail?['name'], widget.title);

  String get _author =>
      asString(_detail?['manga_author'] ?? _detail?['author']);

  String get _blurb => asString(_detail?['manga_blurb'] ?? _detail?['blurb']);

  String get _pic => asString(_detail?['manga_pic'] ?? _detail?['pic']);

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
                Expanded(
                  child: Text(
                    _name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: GlassPalette.ink,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _downloadComic,
                  tooltip: '下载',
                  icon: const Icon(
                    Icons.download_rounded,
                    color: GlassPalette.ink,
                  ),
                ),
                IconButton(
                  onPressed: _shareComic,
                  tooltip: '分享',
                  icon: const Icon(
                    Icons.share_rounded,
                    color: GlassPalette.ink,
                  ),
                ),
                GlassIconButton(
                  icon: Icons.swap_vert_rounded,
                  size: 40,
                  iconSize: 18,
                  onTap: () => setState(() => _reversed = !_reversed),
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
    if (_loading) return const GlassLoading();
    if (_error != null) {
      return GlassErrorView(message: _error!, onRetry: _load);
    }
    final chapters = _reversed ? _chapters.reversed.toList() : _chapters;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 100),
      children: [
        _buildHeader(),
        if (_sources.length > 1) ...[
          const SizedBox(height: 14),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _sources.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) => GlassPill(
                label: _sources[index].label,
                selected: index == _sourceIndex,
                onTap: () => setState(() => _sourceIndex = index),
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          '目录 · ${_chapters.length} 话',
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: GlassPalette.ink,
          ),
        ),
        const SizedBox(height: 10),
        if (chapters.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: GlassEmpty(message: '暂无章节'),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 2.2,
            ),
            itemCount: chapters.length,
            itemBuilder: (context, index) {
              return GlassPill(
                label: chapters[index].name,
                onTap: () => _openReader(
                  _reversed ? _chapters.length - 1 - index : index,
                ),
              );
            },
          ),
      ],
    );
  }

  void _openReader(int index) {
    if (index < 0 || index >= _chapters.length) return;
    unawaited(
      legacy_user.UserStore().addWatchHistory(
        legacy_user.WatchHistoryItem(
          mid: AppConfig.comicMid,
          videoId: widget.mangaId.toString(),
          episodeIndex: index,
          positionSeconds: 0,
          playFrom: _sources[_sourceIndex].from,
          timestamp: DateTime.now(),
          videoTitle: _name,
          videoCover: _pic,
        ),
      ),
    );
    openGlassPage(
      context,
      ComicReaderPage(
        title: _name,
        sources: _sources,
        sourceIndex: _sourceIndex,
        initialIndex: index,
        mangaId: widget.mangaId,
        cover: _pic,
      ),
    );
  }

  Widget _buildHeader() {
    if (_detail == null) return const SizedBox.shrink();
    return LiquidGlass(
      radius: GlassPalette.radiusMd,
      blur: 14,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 82,
              height: 110,
              child: _pic.isEmpty
                  ? const ColoredBox(
                      color: GlassPalette.glassFillStrong,
                      child: Icon(
                        Icons.auto_stories_rounded,
                        color: GlassPalette.inkFaint,
                      ),
                    )
                  : CachedNetworkImage(
                      imageUrl: _api.imageUrl(_pic),
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) =>
                          const ColoredBox(color: GlassPalette.glassFillStrong),
                    ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: GlassPalette.ink,
                  ),
                ),
                if (_author.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    '作者：$_author',
                    style: const TextStyle(
                      fontSize: 12,
                      color: GlassPalette.accent,
                    ),
                  ),
                ],
                if (_blurb.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    _blurb.replaceAll(RegExp(r'<[^>]+>'), ''),
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      color: GlassPalette.inkSoft,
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

/// 漫画阅读页(垂直滚动 + 章节切换)。
class ComicReaderPage extends StatefulWidget {
  const ComicReaderPage({
    super.key,
    required this.title,
    required this.sources,
    required this.sourceIndex,
    required this.initialIndex,
    this.mangaId = 0,
    this.cover = '',
  });

  final String title;
  final List<ContentChapterSource> sources;
  final int sourceIndex;
  final int initialIndex;
  final int mangaId;
  final String cover;

  @override
  State<ComicReaderPage> createState() => _ComicReaderPageState();
}

class _ComicReaderPageState extends State<ComicReaderPage> {
  final _api = MobileApi.instance;
  final _scrollController = ScrollController();
  late final PageController _pageController;
  ReaderSettings _readerSettings = ReaderSettings();
  late int _sourceIndex;
  late int _index;
  List<String> _images = const [];
  bool _loading = true;
  String? _error;
  int _loadGeneration = 0;
  bool _controlsVisible = true;

  List<ContentChapter> get _chapters => widget.sources.isEmpty
      ? const []
      : widget
            .sources[_sourceIndex.clamp(0, widget.sources.length - 1)]
            .chapters;

  ContentChapter? get _chapter => _chapters.isEmpty
      ? null
      : _chapters[_index.clamp(0, _chapters.length - 1)];

  @override
  void initState() {
    super.initState();
    _sourceIndex = widget.sourceIndex;
    _index = widget.initialIndex;
    _pageController = PageController();
    _loadReaderSettings();
    _load();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _loadReaderSettings() async {
    final settings = await ReaderSettings.load();
    if (mounted) setState(() => _readerSettings = settings);
  }

  Future<void> _openReaderSettings() async {
    final settings = ReaderSettings(
      pageTurn: _readerSettings.pageTurn,
      japaneseMode: _readerSettings.japaneseMode,
    );
    await showGlassSheet<void>(
      context,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '翻页设置',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final mode in ReaderPageTurn.values)
                  ChoiceChip(
                    label: Text(switch (mode) {
                      ReaderPageTurn.cover => '覆盖',
                      ReaderPageTurn.vertical => '上下',
                      ReaderPageTurn.simulation => '仿真',
                      ReaderPageTurn.smooth => '平移',
                    }),
                    selected: settings.pageTurn == mode,
                    onSelected: (_) =>
                        setSheetState(() => settings.pageTurn = mode),
                  ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('日漫模式（从左向右滑动）'),
              value: settings.japaneseMode,
              onChanged: (value) =>
                  setSheetState(() => settings.japaneseMode = value),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () async {
                  await settings.save();
                  if (!mounted) return;
                  setState(() => _readerSettings = settings);
                  if (context.mounted) Navigator.of(context).pop();
                },
                child: const Text('完成'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    final chapter = _chapter;
    if (chapter == null) {
      setState(() {
        _loading = false;
        _images = const [];
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    if (widget.mangaId > 0 && _chapters.isNotEmpty) {
      unawaited(
        legacy_user.UserStore().addWatchHistory(
          legacy_user.WatchHistoryItem(
            mid: AppConfig.comicMid,
            videoId: widget.mangaId.toString(),
            episodeIndex: _index,
            positionSeconds: 0,
            playFrom: widget.sources[_sourceIndex].from,
            timestamp: DateTime.now(),
            videoTitle: widget.title,
            videoCover: widget.cover,
          ),
        ),
      );
    }
    try {
      String raw = await _api.resolveReaderUrl(
        widget.sources[_sourceIndex].from,
        chapter.url,
        mid: AppConfig.comicMid,
      );
      if (raw.startsWith('http://') && !_looksLikeImage(raw)) {
        raw = await _api.fetchText(raw);
      }
      final images = parseChapterImages(raw)
          .map((e) => _api.imageUrl(e))
          .toList(growable: false);
      if (!mounted) return;
      if (generation != _loadGeneration) return;
      setState(() {
        _images = images;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      if (generation != _loadGeneration) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
    if (generation == _loadGeneration && _scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  bool _looksLikeImage(String url) {
    final lower = url.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif');
  }

  void _goChapter(int delta) {
    final next = _index + delta;
    if (next < 0 || next >= _chapters.length) {
      showGlassMessage(context, delta < 0 ? '已经是第一话' : '已经是最后一话');
      return;
    }
    setState(() => _index = next);
    _load();
  }

  Future<void> _openCatalog() async {
    final selected = await showGlassSheet<int>(
      context,
      builder: (context) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.82,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '目录 · ${_chapters.length} 话',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: GlassPalette.ink,
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.builder(
                itemCount: _chapters.length,
                itemBuilder: (context, i) => ListTile(
                  dense: true,
                  title: Text(
                    _chapters[i].name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: i == _index
                          ? GlassPalette.accent
                          : GlassPalette.inkSoft,
                    ),
                  ),
                  onTap: () => Navigator.of(context).pop(i),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (selected != null) {
      setState(() {
        _index = selected;
        _pageController.jumpToPage(0);
      });
      _load();
    }
  }

  Future<void> _openSourcePicker() async {
    final selected = await showGlassSheet<int>(
      context,
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < widget.sources.length; i++)
            ListTile(
              title: Text(
                widget.sources[i].label,
                style: TextStyle(
                  color: i == _sourceIndex
                      ? GlassPalette.accent
                      : GlassPalette.inkSoft,
                ),
              ),
              onTap: () => Navigator.of(context).pop(i),
            ),
        ],
      ),
    );
    if (selected == null || selected == _sourceIndex) return;
    setState(() {
      _sourceIndex = selected;
      _index = _index.clamp(0, _chapters.length - 1);
      _pageController.jumpToPage(0);
      _controlsVisible = true;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final hasPrev = _index > 0;
    final hasNext = _index < _chapters.length - 1;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(child: _buildReader()),
            if (_controlsVisible)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: Container(
                  color: Colors.black.withValues(alpha: .58),
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                  child: Row(
                    children: [
                      GlassIconButton(
                        icon: Icons.arrow_back_ios_new_rounded,
                        size: 40,
                        iconSize: 18,
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _chapter?.name ?? widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (_controlsVisible)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(20),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .2),
                        blurRadius: 18,
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          TextButton(
                            onPressed: hasPrev ? () => _goChapter(-1) : null,
                            child: const Text('上一话'),
                          ),
                          Expanded(
                            child: Slider(
                              value: _images.isEmpty
                                  ? 0
                                  : (_currentPage + 1)
                                        .clamp(0, _images.length)
                                        .toDouble(),
                              min: 0,
                              max: _images.length.clamp(1, 99999).toDouble(),
                              onChanged: _images.isEmpty
                                  ? null
                                  : (value) {
                                      if (_pageController.hasClients) {
                                        _pageController.jumpToPage(
                                          value.round().clamp(
                                            0,
                                            _images.length - 1,
                                          ),
                                        );
                                      }
                                    },
                            ),
                          ),
                          TextButton(
                            onPressed: hasNext ? () => _goChapter(1) : null,
                            child: const Text('下一话'),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _readerAction(Icons.list, '目录', _openCatalog),
                          if (widget.sources.length > 1)
                            _readerAction(
                              Icons.alt_route_rounded,
                              '换线路',
                              _openSourcePicker,
                            ),
                          _readerAction(
                            Icons.settings_outlined,
                            '设置',
                            _openReaderSettings,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            if (!_controlsVisible)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () => setState(() => _controlsVisible = true),
                ),
              ),
          ],
        ),
      ),
    );
  }

  int get _currentPage =>
      _pageController.hasClients ? (_pageController.page ?? 0).round() : 0;

  Widget _readerAction(IconData icon, String label, VoidCallback? onTap) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.black87, size: 24),
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(color: Colors.black87, fontSize: 12),
              ),
            ],
          ),
        ),
      );

  Widget _buildReader() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('加载失败：$_error', style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 12),
            FilledButton(onPressed: _load, child: const Text('重试')),
          ],
        ),
      );
    }
    if (_images.isEmpty) {
      return const Center(
        child: Text('本章暂无图片', style: TextStyle(color: GlassPalette.inkSoft)),
      );
    }
    if (_readerSettings.pageTurn == ReaderPageTurn.vertical) {
      return GestureDetector(
        onTap: () => setState(() => _controlsVisible = !_controlsVisible),
        child: ListView.builder(
          controller: _scrollController,
          itemCount: _images.length,
          itemBuilder: (context, index) => _comicImage(_images[index]),
        ),
      );
    }
    return PageView.builder(
      controller: _pageController,
      reverse: _readerSettings.japaneseMode,
      pageSnapping: true,
      itemCount: _images.length,
      itemBuilder: (context, index) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _controlsVisible = !_controlsVisible),
        child: _comicImage(_images[index]),
      ),
    );
  }

  Widget _comicImage(String url) => CachedNetworkImage(
    imageUrl: url,
    fit: BoxFit.contain,
    placeholder: (_, _) => const Center(child: CircularProgressIndicator()),
    errorWidget: (_, _, _) => const Center(
      child: Icon(Icons.broken_image_outlined, color: Colors.white38),
    ),
  );
}

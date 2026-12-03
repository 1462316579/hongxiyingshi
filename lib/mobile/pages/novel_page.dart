import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_config.dart';
import '../core/api/mobile_api.dart';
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

/// 小说列表。
class NovelPage extends StatefulWidget {
  const NovelPage({super.key, this.asTab = false});

  final bool asTab;

  @override
  State<NovelPage> createState() => _NovelPageState();
}

class _NovelPageState extends State<NovelPage> {
  @override
  Widget build(BuildContext context) {
    return ModuleContentList(
      title: '小说',
      mid: 2,
      asTab: widget.asTab,
      grid: false,
      showFeatured: false,
      onItemTap: (item) {
        final id = asInt(item['art_id'] ?? item['id']);
        if (id <= 0) return;
        openGlassPage(
          context,
          NovelReaderPage(
            artId: id,
            title: asString(item['art_name'] ?? item['name'] ?? '小说'),
            pic: asString(item['art_pic'] ?? item['pic'] ?? item['cover']),
          ),
        );
      },
    );
  }
}

/// 小说详情(简介 + 线路 + 章节列表)。
class NovelDetailPage extends StatefulWidget {
  const NovelDetailPage({
    super.key,
    required this.artId,
    required this.title,
    this.pic = '',
  });

  final int artId;
  final String title;
  final String pic;

  @override
  State<NovelDetailPage> createState() => _NovelDetailPageState();
}

class _NovelDetailPageState extends State<NovelDetailPage> {
  final _api = MobileApi.instance;
  Map<String, dynamic>? _detail;
  List<ContentChapterSource> _sources = const [];
  int _sourceIndex = 0;
  bool _loading = true;
  String? _error;
  bool _reversed = false;
  int _detailLoadGeneration = 0;

  List<ContentChapter> get _chapters => _sources.isEmpty
      ? const []
      : _sources[_sourceIndex.clamp(0, _sources.length - 1)].chapters;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_detailLoadGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await _api.fetchNovelDetail(widget.artId);
      final c = await _api.fetchNovelChapters(widget.artId);
      if (!mounted || generation != _detailLoadGeneration) return;
      final sources = parseChapterSources(
        c,
        fallbackUnit: '章',
        baseUrl: _api.baseUrl,
      );
      setState(() {
        _detail = d;
        _sources = sources;
        _sourceIndex = 0;
      });
    } catch (e) {
      if (!mounted || generation != _detailLoadGeneration) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted && generation == _detailLoadGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  void _shareNovel() {
    showMediaShareSheet(
      context: context,
      title: _name,
      posterUrl: _api.imageUrl(_pic),
      shareUrl: '${_api.baseUrl}/v1/novel/detail?art_id=${widget.artId}',
    );
  }

  Future<void> _downloadNovel() async {
    var added = 0;
    for (final chapter in _chapters) {
      if (chapter.url.trim().isEmpty) continue;
      DownloadManager().addAndStartTask(
        vodId: widget.artId.toString(),
        vodName: _name,
        vodPic: _pic,
        url: _api.resolveServerUrl(chapter.url),
        referer: '',
        episode: chapter.name,
        forceFormat: 'txt',
        mid: 2,
        contentType: 'novel',
      );
      added++;
    }
    if (mounted) {
      showGlassMessage(context, added == 0 ? '暂无可下载章节' : '已添加 $added 章到下载');
    }
  }

  String get _name =>
      asString(_detail?['art_name'] ?? _detail?['name'], widget.title);

  String get _author => asString(_detail?['art_author'] ?? _detail?['author']);

  String get _blurb => asString(
    _detail?['art_blurb'] ?? _detail?['blurb'] ?? _detail?['art_content'],
  );

  String get _pic => asString(_detail?['art_pic'] ?? _detail?['pic']);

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
                GlassIconButton(
                  icon: Icons.download_rounded,
                  size: 40,
                  iconSize: 18,
                  tooltip: '下载',
                  onTap: _downloadNovel,
                ),
                GlassIconButton(
                  icon: Icons.share_rounded,
                  size: 40,
                  iconSize: 18,
                  tooltip: '分享',
                  onTap: _shareNovel,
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
                GlassIconButton(
                  icon: Icons.swap_vert_rounded,
                  size: 40,
                  iconSize: 18,
                  tooltip: '倒序',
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
              itemBuilder: (context, index) {
                final source = _sources[index];
                return GlassPill(
                  label: source.label,
                  selected: index == _sourceIndex,
                  onTap: () => setState(() => _sourceIndex = index),
                );
              },
            ),
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Text(
              '目录 · ${_chapters.length} 章',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: GlassPalette.ink,
              ),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: _chapters.isEmpty ? null : () => _openReader(0),
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: const Text('开始阅读'),
            ),
          ],
        ),
        if (chapters.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: GlassEmpty(message: '暂无章节'),
          )
        else
          for (var i = 0; i < chapters.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: LiquidGlass(
                radius: GlassPalette.radiusSm,
                blur: 10,
                padding: EdgeInsets.zero,
                child: ListTile(
                  title: Text(
                    chapters[i].name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      color: GlassPalette.ink,
                    ),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: GlassPalette.inkFaint,
                    size: 18,
                  ),
                  onTap: () => _openReader(_reverseIndex(i)),
                ),
              ),
            ),
      ],
    );
  }

  int _reverseIndex(int displayIndex) =>
      _reversed ? _chapters.length - 1 - displayIndex : displayIndex;

  void _openReader(int index) {
    if (index < 0 || index >= _chapters.length) return;
    final playFrom = _sources[_sourceIndex].from;
    unawaited(
      legacy_user.UserStore().addWatchHistory(
        legacy_user.WatchHistoryItem(
          mid: AppConfig.novelMid,
          videoId: widget.artId.toString(),
          episodeIndex: index,
          positionSeconds: 0,
          playFrom: playFrom,
          timestamp: DateTime.now(),
          videoTitle: _name,
          videoCover: _pic,
        ),
      ),
    );
    openGlassPage(
      context,
      NovelReaderPage(
        title: _name,
        sources: _sources,
        sourceIndex: _sourceIndex,
        initialIndex: index,
        artId: widget.artId,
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
                        Icons.menu_book_rounded,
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


enum _ReaderBgMode { day, night, custom }

class NovelReaderPage extends StatefulWidget {
  const NovelReaderPage({
    super.key,
    required this.artId,
    required this.title,
    this.pic = '',
    this.sources = const [],
    this.sourceIndex = 0,
    this.initialIndex = 0,
  });

  final int artId;
  final String title;
  final String pic;
  final List<ContentChapterSource> sources;
  final int sourceIndex;
  final int initialIndex;

  @override
  State<NovelReaderPage> createState() => _NovelReaderPageState();
}

class _NovelReaderPageState extends State<NovelReaderPage> {
  final _api = MobileApi.instance;
  late final PageController _pageController;

  List<ContentChapterSource> _sources = const [];
  int _sourceIndex = 0;
  int _index = 0;
  bool _loadingDetail = true;
  bool _loadingContent = false;
  String _content = '';
  String _detailPic = '';
  String? _error;
  int _loadGeneration = 0;
  int _detailGeneration = 0;

  bool _overlayVisible = false;
  bool _favorite = false;
  bool _favoriteBusy = false;

  double _fontSize = 18;
  _ReaderBgMode _bgMode = _ReaderBgMode.day;
  Color _customBg = const Color(0xFFF7F4EC);
  String _bgImage = '';
  final Map<int, String> _contentCache = {};

  List<ContentChapter> get _chapters => _sources.isEmpty
      ? const []
      : _sources[_sourceIndex.clamp(0, _sources.length - 1)].chapters;

  ContentChapter? get _chapter => _chapters.isEmpty
      ? null
      : _chapters[_index.clamp(0, _chapters.length - 1)];

  @override
  void initState() {
    super.initState();
    _sources = widget.sources;
    _sourceIndex = widget.sourceIndex;
    _index = widget.initialIndex;
    _detailPic = widget.pic;
    _pageController = PageController(initialPage: _index);
    _enterImmersive();
    _bootstrap();
  }

  @override
  void dispose() {
    _exitImmersive();
    _pageController.dispose();
    super.dispose();
  }

  void _enterImmersive() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  void _exitImmersive() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  Future<void> _bootstrap() async {
    if (_sources.isNotEmpty) {
      setState(() => _loadingDetail = false);
      await _loadChapter(_index);
      _loadFavorite();
      return;
    }
    final generation = ++_detailGeneration;
    setState(() {
      _loadingDetail = true;
      _error = null;
    });
    try {
      final detail = await _api.fetchNovelDetail(widget.artId);
      final chaptersRaw = await _api.fetchNovelChapters(widget.artId);
      if (!mounted || generation != _detailGeneration) return;
      final sources = parseChapterSources(
        chaptersRaw,
        fallbackUnit: '章',
        baseUrl: _api.baseUrl,
      );
      final pic = asString(detail['art_pic'] ?? detail['pic'] ?? widget.pic);
      setState(() {
        _sources = sources;
        _detailPic = pic;
        _loadingDetail = false;
        if (_index >= _chapters.length) _index = 0;
      });
      if (_pageController.hasClients) {
        _pageController.jumpToPage(_index);
      }
      await _loadChapter(_index);
      _loadFavorite();
    } catch (e) {
      if (!mounted || generation != _detailGeneration) return;
      setState(() {
        _error = e.toString();
        _loadingDetail = false;
      });
    }
  }

  Future<void> _loadFavorite() async {
    try {
      final fav = await _api.isFavorite(widget.artId, mid: AppConfig.novelMid);
      if (mounted) setState(() => _favorite = fav);
    } catch (_) {}
  }

  Future<void> _toggleFavorite() async {
    if (_favoriteBusy) return;
    setState(() => _favoriteBusy = true);
    final next = !_favorite;
    try {
      await _api.toggleFavorite(
        vodId: widget.artId,
        favorite: next,
        mid: AppConfig.novelMid,
      );
      if (mounted) setState(() => _favorite = next);
    } catch (e) {
      if (mounted) showGlassMessage(context, '操作失败：$e');
    } finally {
      if (mounted) setState(() => _favoriteBusy = false);
    }
  }

  Future<void> _downloadNovel() async {
    if (_chapters.isEmpty) {
      showGlassMessage(context, '暂无可下载章节');
      return;
    }
    var added = 0;
    for (final chapter in _chapters) {
      if (chapter.url.trim().isEmpty) continue;
      DownloadManager().addAndStartTask(
        vodId: widget.artId.toString(),
        vodName: widget.title,
        vodPic: _detailPic,
        url: _api.resolveServerUrl(chapter.url),
        referer: '',
        episode: chapter.name,
        forceFormat: 'txt',
        mid: 2,
        contentType: 'novel',
      );
      added++;
    }
    if (mounted) {
      showGlassMessage(context, added == 0 ? '暂无可下载章节' : '已添加 $added 章到下载');
    }
  }

  Future<void> _loadChapter(int index, {bool preloadNext = true}) async {
    final generation = ++_loadGeneration;
    if (_sources.isEmpty || index < 0 || index >= _chapters.length) return;
    final chapter = _chapters[index];
    if (_contentCache.containsKey(index)) {
      if (mounted) {
        setState(() {
          _index = index;
          _content = _contentCache[index]!;
          _loadingContent = false;
        });
      }
      _saveHistory(index);
      if (preloadNext && index + 1 < _chapters.length) {
        _preload(index + 1);
      }
      return;
    }
    setState(() {
      _index = index;
      _loadingContent = true;
      _content = '';
    });
    try {
      final raw = await _api.resolveReaderUrl(
        _sources[_sourceIndex].from,
        chapter.url,
        mid: AppConfig.novelMid,
      );
      String text;
      if (raw.startsWith('http://') || raw.startsWith('https://')) {
        final html = await _api.fetchText(raw);
        text = _stripHtml(html);
      } else if (raw.contains('<') || raw.length > 600) {
        text = _stripHtml(raw);
      } else {
        final html = await _api.fetchText(raw);
        text = _stripHtml(html);
      }
      if (!mounted || generation != _loadGeneration) return;
      final cleaned = text.trim();
      _contentCache[index] = cleaned;
      setState(() {
        _content = cleaned;
        _loadingContent = false;
      });
      _saveHistory(index);
      if (preloadNext && index + 1 < _chapters.length) {
        _preload(index + 1);
      }
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _content = '正文加载失败，请检查网络或切换线路。';
        _loadingContent = false;
      });
    }
  }

  Future<void> _preload(int index) async {
    if (_contentCache.containsKey(index) || index < 0 || index >= _chapters.length) return;
    try {
      final chapter = _chapters[index];
      final raw = await _api.resolveReaderUrl(
        _sources[_sourceIndex].from,
        chapter.url,
        mid: AppConfig.novelMid,
      );
      String text;
      if (raw.startsWith('http://') || raw.startsWith('https://')) {
        final html = await _api.fetchText(raw);
        text = _stripHtml(html);
      } else if (raw.contains('<') || raw.length > 600) {
        text = _stripHtml(raw);
      } else {
        final html = await _api.fetchText(raw);
        text = _stripHtml(html);
      }
      _contentCache[index] = text.trim();
    } catch (_) {}
  }

  void _saveHistory(int index) {
    if (widget.artId <= 0 || _sources.isEmpty) return;
    unawaited(
      legacy_user.UserStore().addWatchHistory(
        legacy_user.WatchHistoryItem(
          mid: AppConfig.novelMid,
          videoId: widget.artId.toString(),
          episodeIndex: index,
          positionSeconds: 0,
          playFrom: _sources[_sourceIndex].from,
          timestamp: DateTime.now(),
          videoTitle: widget.title,
          videoCover: _detailPic,
        ),
      ),
    );
  }

  static String _stripHtml(String html) {
    var text = html
        .replaceAll(RegExp(r'<script[\s\S]*?</script>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<style[\s\S]*?</style>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</(p|div|h[1-6]|li)>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), '');
    text = text
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'");
    return text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  Color _bgColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    switch (_bgMode) {
      case _ReaderBgMode.day:
        return isDark ? const Color(0xFF1A1A1A) : const Color(0xFFF7F4EC);
      case _ReaderBgMode.night:
        return const Color(0xFF111318);
      case _ReaderBgMode.custom:
        return _customBg;
    }
  }

  Color _fgColor(BuildContext context) {
    final bg = _bgColor(context);
    return bg.computeLuminance() > 0.5 ? const Color(0xFF1E2430) : const Color(0xFFE9EEF8);
  }

  void _toggleOverlay() {
    setState(() => _overlayVisible = !_overlayVisible);
    if (_overlayVisible) {
      _exitImmersive();
    } else {
      _enterImmersive();
    }
  }

  void _goChapter(int delta) {
    final next = _index + delta;
    if (next < 0 || next >= _chapters.length) {
      showGlassMessage(context, delta < 0 ? '已经是第一章' : '已经是最后一章');
      return;
    }
    _pageController.animateToPage(
      next,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeInOut,
    );
  }

  void _jumpTo(int index) {
    if (index < 0 || index >= _chapters.length) return;
    _pageController.jumpToPage(index);
  }

  Future<void> _openCatalog() async {
    final selected = await showGlassSheet<int>(
      context,
      builder: (context) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.68,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('目录 · ${_chapters.length} 章',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: GlassPalette.ink)),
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
                      color: i == _index ? GlassPalette.accent : GlassPalette.inkSoft,
                      fontWeight: i == _index ? FontWeight.w600 : FontWeight.normal,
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
    if (selected != null) _jumpTo(selected);
  }

  Future<void> _openSourcePicker() async {
    if (_sources.length <= 1) {
      showGlassMessage(context, '暂无可切换线路');
      return;
    }
    final selected = await showGlassSheet<int>(
      context,
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < _sources.length; i++)
            ListTile(
              title: Text(
                _sources[i].label,
                style: TextStyle(color: i == _sourceIndex ? GlassPalette.accent : GlassPalette.inkSoft),
              ),
              onTap: () => Navigator.of(context).pop(i),
            ),
        ],
      ),
    );
    if (selected == null || selected == _sourceIndex) return;
    setState(() {
      _sourceIndex = selected;
      _index = 0;
      _contentCache.clear();
    });
    _pageController.jumpToPage(0);
    _loadChapter(0);
  }

  Future<void> _openSettings() async {
    await showGlassSheet<void>(
      context,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          Widget colorDot(Color color, {bool selected = false, VoidCallback? onTap}) {
            return GestureDetector(
              onTap: onTap,
              child: Container(
                width: 34,
                height: 34,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: selected ? GlassPalette.accent : Colors.black12, width: selected ? 2 : 1),
                ),
              ),
            );
          }

          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('阅读设置', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: GlassPalette.ink)),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Text('字号', style: TextStyle(color: GlassPalette.inkSoft)),
                    Expanded(
                      child: Slider(
                        value: _fontSize,
                        min: 14,
                        max: 28,
                        divisions: 14,
                        label: _fontSize.round().toString(),
                        onChanged: (v) {
                          setSheetState(() => _fontSize = v);
                          setState(() {});
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text('背景颜色', style: TextStyle(color: GlassPalette.inkSoft)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    colorDot(const Color(0xFFF7F4EC), selected: _bgMode == _ReaderBgMode.day, onTap: () {
                      setSheetState(() => _bgMode = _ReaderBgMode.day);
                      setState(() {});
                    }),
                    colorDot(const Color(0xFF111318), selected: _bgMode == _ReaderBgMode.night, onTap: () {
                      setSheetState(() => _bgMode = _ReaderBgMode.night);
                      setState(() {});
                    }),
                    colorDot(const Color(0xFFE9DCC3), selected: _bgMode == _ReaderBgMode.custom && _customBg == const Color(0xFFE9DCC3), onTap: () {
                      setSheetState(() { _bgMode = _ReaderBgMode.custom; _customBg = const Color(0xFFE9DCC3); _bgImage = ''; });
                      setState(() {});
                    }),
                    colorDot(const Color(0xFFDCE8D2), selected: _bgMode == _ReaderBgMode.custom && _customBg == const Color(0xFFDCE8D2), onTap: () {
                      setSheetState(() { _bgMode = _ReaderBgMode.custom; _customBg = const Color(0xFFDCE8D2); _bgImage = ''; });
                      setState(() {});
                    }),
                    colorDot(const Color(0xFFD6E3F3), selected: _bgMode == _ReaderBgMode.custom && _customBg == const Color(0xFFD6E3F3), onTap: () {
                      setSheetState(() { _bgMode = _ReaderBgMode.custom; _customBg = const Color(0xFFD6E3F3); _bgImage = ''; });
                      setState(() {});
                    }),
                  ],
                ),
                const SizedBox(height: 14),
                const Text('背景图片', style: TextStyle(color: GlassPalette.inkSoft)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('无'),
                      selected: _bgImage.isEmpty,
                      onSelected: (_) { setSheetState(() => _bgImage = ''); setState(() {}); },
                    ),
                    for (final entry in const [
                      ('纸张', 'https://images.unsplash.com/photo-1519681393784-d120267933ba?auto=format&fit=crop&w=800&q=60'),
                      ('羊皮', 'https://images.unsplash.com/photo-1524995997946-a1c2e315a42f?auto=format&fit=crop&w=800&q=60'),
                    ])
                      ChoiceChip(
                        label: Text(entry.$1),
                        selected: _bgImage == entry.$2,
                        onSelected: (_) { setSheetState(() { _bgImage = entry.$2; _bgMode = _ReaderBgMode.custom; }); setState(() {}); },
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bg = _bgColor(context);
    final fg = _fgColor(context);
    return Scaffold(
      backgroundColor: bg,
      body: Stack(
        children: [
          if (_bgImage.isNotEmpty)
            Positioned.fill(
              child: CachedNetworkImage(
                imageUrl: _bgImage,
                fit: BoxFit.cover,
                color: bg.withValues(alpha: 0.55),
                colorBlendMode: BlendMode.darken,
                errorWidget: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          SafeArea(
            child: _loadingDetail
                ? Center(child: CircularProgressIndicator(color: fg))
                : _error != null
                    ? GlassErrorView(message: _error!, onRetry: _bootstrap)
                    : _buildReader(fg),
          ),
          if (_overlayVisible) ...[
            Positioned(top: 0, left: 0, right: 0, child: _topOverlay(fg, bg)),
            Positioned(bottom: 0, left: 0, right: 0, child: _bottomOverlay(fg, bg)),
          ] else
            Positioned(
              top: MediaQuery.paddingOf(context).top + 8,
              left: 8,
              child: _circleButton(Icons.arrow_back_ios_new_rounded, () => Navigator.of(context).maybePop(), fg, bg),
            ),
        ],
      ),
    );
  }

  Widget _buildReader(Color fg) {
    if (_chapters.isEmpty) return GlassEmpty(message: '暂无章节');
    return PageView.builder(
      controller: _pageController,
      itemCount: _chapters.length,
      onPageChanged: (i) {
        setState(() => _index = i);
        _loadChapter(i);
      },
      itemBuilder: (context, i) {
        final isCurrent = i == _index;
        final content = isCurrent ? _content : (_contentCache[i] ?? '');
        final loading = isCurrent && _loadingContent;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _toggleOverlay,
          child: loading
              ? Center(child: CircularProgressIndicator(color: fg))
              : NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    if (n is ScrollEndNotification &&
                        n.metrics.extentAfter < 40 &&
                        !_loadingContent &&
                        i == _index &&
                        _index + 1 < _chapters.length) {
                      _pageController.animateToPage(
                        _index + 1,
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeInOut,
                      );
                    }
                    return false;
                  },
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 56, 20, 40),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _chapters[i].name,
                          style: TextStyle(fontSize: _fontSize + 2, fontWeight: FontWeight.w700, color: fg, height: 1.4),
                        ),
                        const SizedBox(height: 18),
                        SelectableText(
                          content.isEmpty ? (isCurrent ? '(本章暂无内容)' : '加载中...') : content,
                          style: TextStyle(fontSize: _fontSize, height: 1.8, color: fg),
                        ),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }

  Widget _circleButton(IconData icon, VoidCallback? onTap, Color fg, Color bg) {
    return Material(
      color: bg.withValues(alpha: 0.75),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 40, height: 40, child: Icon(icon, size: 20, color: fg)),
      ),
    );
  }

  Widget _topOverlay(Color fg, Color bg) {
    return Container(
      color: bg.withValues(alpha: 0.95),
      padding: EdgeInsets.fromLTRB(8, MediaQuery.paddingOf(context).top + 4, 8, 8),
      child: Row(
        children: [
          IconButton(icon: Icon(Icons.arrow_back_ios_new_rounded, color: fg), onPressed: () => Navigator.of(context).maybePop()),
          Expanded(
            child: Text(
              _chapter?.name ?? widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: fg, fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            tooltip: '加入书架',
            onPressed: _favoriteBusy ? null : _toggleFavorite,
            icon: Icon(_favorite ? Icons.bookmark_rounded : Icons.bookmark_border_rounded, color: _favorite ? GlassPalette.accent : fg),
          ),
          IconButton(tooltip: '下载', onPressed: _downloadNovel, icon: Icon(Icons.download_rounded, color: fg)),
        ],
      ),
    );
  }

  Widget _bottomOverlay(Color fg, Color bg) {
    final total = _chapters.isEmpty ? 1 : _chapters.length;
    final value = (_index.clamp(0, total - 1)).toDouble();
    return Container(
      color: bg.withValues(alpha: 0.95),
      padding: EdgeInsets.fromLTRB(12, 8, 12, MediaQuery.paddingOf(context).bottom + 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              TextButton(onPressed: _index > 0 ? () => _goChapter(-1) : null, child: Text('上一章', style: TextStyle(color: fg))),
              Expanded(
                child: Slider(
                  value: value,
                  min: 0,
                  max: (total - 1).toDouble().clamp(0, double.infinity),
                  divisions: total > 1 ? total - 1 : null,
                  onChanged: total <= 1 ? null : (v) => _jumpTo(v.round()),
                ),
              ),
              TextButton(onPressed: _index < total - 1 ? () => _goChapter(1) : null, child: Text('下一章', style: TextStyle(color: fg))),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _bottomAction(Icons.menu_book_rounded, '目录', _openCatalog, fg),
              _bottomAction(Icons.alt_route_rounded, '换源', _openSourcePicker, fg),
              _bottomAction(Icons.settings_rounded, '设置', _openSettings, fg),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bottomAction(IconData icon, String label, VoidCallback onTap, Color fg) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: fg, size: 22),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(color: fg, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

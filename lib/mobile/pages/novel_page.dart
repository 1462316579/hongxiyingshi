import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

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
      onItemTap: (item) {
        final id = asInt(item['art_id'] ?? item['id']);
        if (id <= 0) return;
        openGlassPage(
          context,
          NovelDetailPage(
            artId: id,
            title: asString(item['art_name'] ?? item['name'] ?? '小说'),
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

enum _ReaderTheme { dark, light, sepia }

/// 小说阅读页。
class NovelReaderPage extends StatefulWidget {
  const NovelReaderPage({
    super.key,
    required this.title,
    required this.sources,
    required this.sourceIndex,
    required this.initialIndex,
    this.artId = 0,
  });

  final String title;
  final List<ContentChapterSource> sources;
  final int sourceIndex;
  final int initialIndex;
  final int artId;

  @override
  State<NovelReaderPage> createState() => _NovelReaderPageState();
}

class _NovelReaderPageState extends State<NovelReaderPage> {
  final _api = MobileApi.instance;
  final _scrollController = ScrollController();

  late int _sourceIndex;
  late int _index;
  String _content = '';
  bool _loading = true;
  double _fontSize = 17;
  double _lineHeight = 1.8;
  _ReaderTheme _theme = _ReaderTheme.dark;
  int _loadGeneration = 0;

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
    _load();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    final chapter = _chapter;
    if (chapter == null) {
      setState(() {
        _loading = false;
        _content = '';
      });
      return;
    }
    setState(() {
      _loading = true;
      _content = '';
    });
    if (widget.artId > 0 && _chapters.isNotEmpty) {
      unawaited(
        legacy_user.UserStore().addWatchHistory(
          legacy_user.WatchHistoryItem(
            mid: AppConfig.novelMid,
            videoId: widget.artId.toString(),
            episodeIndex: _index,
            positionSeconds: 0,
            playFrom: widget.sources[_sourceIndex].from,
            timestamp: DateTime.now(),
            videoTitle: widget.title,
            videoCover: '',
          ),
        ),
      );
    }
    try {
      final raw = await _api.resolveReaderUrl(
        widget.sources[_sourceIndex].from,
        chapter.url,
        mid: AppConfig.novelMid,
      );
      String text;
      if (raw.startsWith('http://') || raw.startsWith('https://')) {
        final html = await _api.fetchText(raw);
        text = _stripHtml(html);
      } else if (raw.contains('<') || raw.length > 600) {
        // 部分源直接把正文写在 url 字段里。
        text = _stripHtml(raw);
      } else {
        final html = await _api.fetchText(raw);
        text = _stripHtml(html);
      }
      if (!mounted) return;
      if (generation != _loadGeneration) return;
      setState(() {
        _content = text.trim();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      if (generation != _loadGeneration) return;
      setState(() {
        _content = '正文加载失败，请检查网络或切换线路。';
        _loading = false;
      });
    }
    if (generation == _loadGeneration && _scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  static String _stripHtml(String html) {
    var text = html
        .replaceAll(
          RegExp(r'<script[\s\S]*?</script>', caseSensitive: false),
          '',
        )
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

  Color get _background => switch (_theme) {
    _ReaderTheme.dark => const Color(0xFF0B1224),
    _ReaderTheme.light => const Color(0xFFF7F4EC),
    _ReaderTheme.sepia => const Color(0xFFE9DCC3),
  };

  Color get _textColor => switch (_theme) {
    _ReaderTheme.dark => const Color(0xFFE9EEF8),
    _ReaderTheme.light => const Color(0xFF1E2430),
    _ReaderTheme.sepia => const Color(0xFF3B3125),
  };

  void _goChapter(int delta) {
    final next = _index + delta;
    if (next < 0 || next >= _chapters.length) {
      showGlassMessage(context, delta < 0 ? '已经是第一章' : '已经是最后一章');
      return;
    }
    setState(() => _index = next);
    _load();
  }

  void _jumpTo(int index) {
    setState(() => _index = index);
    _load();
  }

  Future<void> _openCatalog() async {
    final selected = await showGlassSheet<int>(
      context,
      builder: (context) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.62,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '目录 · ${_chapters.length} 章',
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
    if (selected != null) _jumpTo(selected);
  }

  Future<void> _openSettings() async {
    await showGlassSheet<void>(
      context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '阅读设置',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: GlassPalette.ink,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Text(
                      '字号',
                      style: TextStyle(color: GlassPalette.inkSoft),
                    ),
                    Expanded(
                      child: Slider(
                        value: _fontSize,
                        min: 13,
                        max: 26,
                        divisions: 13,
                        label: _fontSize.round().toString(),
                        onChanged: (value) {
                          setSheetState(() => _fontSize = value);
                          setState(() {});
                        },
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    const Text(
                      '行距',
                      style: TextStyle(color: GlassPalette.inkSoft),
                    ),
                    Expanded(
                      child: Slider(
                        value: _lineHeight,
                        min: 1.4,
                        max: 2.4,
                        divisions: 10,
                        label: _lineHeight.toStringAsFixed(1),
                        onChanged: (value) {
                          setSheetState(() => _lineHeight = value);
                          setState(() {});
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text('背景', style: TextStyle(color: GlassPalette.inkSoft)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _themeChip(setSheetState, _ReaderTheme.dark, '夜间'),
                    const SizedBox(width: 10),
                    _themeChip(setSheetState, _ReaderTheme.light, '日间'),
                    const SizedBox(width: 10),
                    _themeChip(setSheetState, _ReaderTheme.sepia, '护眼'),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _themeChip(
    StateSetter setSheetState,
    _ReaderTheme theme,
    String label,
  ) {
    final color = switch (theme) {
      _ReaderTheme.dark => const Color(0xFF0B1224),
      _ReaderTheme.light => const Color(0xFFF7F4EC),
      _ReaderTheme.sepia => const Color(0xFFE9DCC3),
    };
    return GestureDetector(
      onTap: () {
        setSheetState(() => _theme = theme);
        setState(() {});
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: _theme == theme ? GlassPalette.accent : Colors.white24,
            width: _theme == theme ? 2 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: theme == _ReaderTheme.dark ? Colors.white : Colors.black87,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chapter = _chapter;
    final hasPrev = _index > 0;
    final hasNext = _index < _chapters.length - 1;
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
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
                      chapter?.name ?? widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _textColor,
                      ),
                    ),
                  ),
                  if (widget.sources.length > 1)
                    GlassIconButton(
                      icon: Icons.alt_route_rounded,
                      size: 40,
                      iconSize: 18,
                      tooltip: '换线路',
                      onTap: _openSourcePicker,
                    ),
                  GlassIconButton(
                    icon: Icons.list_alt_rounded,
                    size: 40,
                    iconSize: 18,
                    tooltip: '目录',
                    onTap: _chapters.isEmpty ? null : _openCatalog,
                  ),
                  GlassIconButton(
                    icon: Icons.settings_rounded,
                    size: 40,
                    iconSize: 18,
                    tooltip: '阅读设置',
                    onTap: _openSettings,
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? Center(child: CircularProgressIndicator(color: _textColor))
                  : SingleChildScrollView(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(22, 12, 22, 40),
                      child: SelectableText(
                        _content.isEmpty ? '(本章暂无内容)' : _content,
                        style: TextStyle(
                          fontSize: _fontSize,
                          height: _lineHeight,
                          color: _textColor,
                        ),
                      ),
                    ),
            ),
            Container(
              color: _background,
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: hasPrev ? () => _goChapter(-1) : null,
                      child: Text('上一章', style: TextStyle(color: _textColor)),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '${_index + 1} / ${_chapters.length}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: _textColor.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                  Expanded(
                    child: TextButton(
                      onPressed: hasNext ? () => _goChapter(1) : null,
                      child: Text('下一章', style: TextStyle(color: _textColor)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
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
      _index = 0;
    });
    _load();
  }
}

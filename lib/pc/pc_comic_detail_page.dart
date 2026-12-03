import 'package:flutter/material.dart';

import '../mobile/core/api/mobile_api.dart';
import '../mobile/core/app_config.dart';
import '../mobile/core/models/content_chapters.dart';
import '../mobile/core/models/json_utils.dart';
import 'pc_theme.dart';
import 'pc_widgets.dart';

/// PC 漫画详情：对接 `/v1/comic/detail` + `/v1/comic/chapters`。
class PcComicDetailPage extends StatefulWidget {
  const PcComicDetailPage({
    super.key,
    required this.mangaId,
    required this.title,
    this.pic = '',
  });

  final int mangaId;
  final String title;
  final String pic;

  @override
  State<PcComicDetailPage> createState() => _PcComicDetailPageState();
}

class _PcComicDetailPageState extends State<PcComicDetailPage> {
  final MobileApi _api = MobileApi.instance;

  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _detail;
  List<ContentChapterSource> _sources = const [];
  int _sourceIndex = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await _api.fetchComicDetail(widget.mangaId);
      final chapters = await _api.fetchComicChapters(widget.mangaId);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _sources = parseChapterSources(
          chapters,
          fallbackUnit: '话',
          baseUrl: _api.baseUrl,
        );
        _sourceIndex = 0;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  ContentChapterSource? get _source {
    if (_sources.isEmpty) return null;
    return _sources[_sourceIndex.clamp(0, _sources.length - 1)];
  }

  String get _title =>
      asString(_detail?['manga_name'] ?? _detail?['name'], widget.title);

  String get _pic =>
      asString(_detail?['manga_pic'] ?? _detail?['pic'], widget.pic);

  String get _author =>
      asString(_detail?['manga_author'] ?? _detail?['author']);
  String get _remarks =>
      asString(_detail?['manga_remarks'] ?? _detail?['remarks']);
  String get _content =>
      _stripHtml(asString(_detail?['manga_content'] ?? _detail?['content']));

  void _openChapter(ContentChapter chapter) {
    final source = _source;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PcComicReaderPage(
          title: _title,
          chapterName: chapter.name,
          rawUrl: chapter.url,
          sourceCode: source?.from ?? 'direct',
          mid: AppConfig.comicMid,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: PcColors.bg,
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Scaffold(
        backgroundColor: PcColors.bg,
        body: PcStatusView(
          message: _error!,
          icon: Icons.cloud_off_rounded,
          onRetry: _load,
        ),
      );
    }

    final source = _source;
    final chapters = source?.chapters ?? const <ContentChapter>[];

    return Scaffold(
      backgroundColor: PcColors.bg,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconButton(
                        tooltip: '返回',
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: 92,
                          height: 124,
                          child: PcNetworkImage(url: _pic),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _title,
                              style: const TextStyle(
                                color: PcColors.text,
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (_author.isNotEmpty)
                                  _MiniTag(text: '作者 $_author'),
                                if (_remarks.isNotEmpty)
                                  _MiniTag(text: _remarks),
                              ],
                            ),
                            if (_content.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Text(
                                _content,
                                maxLines: 4,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: PcColors.textFaint,
                                  fontSize: 13,
                                  height: 1.5,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (_sources.isNotEmpty) ...[
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (int i = 0; i < _sources.length; i++)
                          _MiniTag(
                            text: _sources[i].label,
                            selected: i == _sourceIndex,
                            onTap: () => setState(() => _sourceIndex = i),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                  Text(
                    '选集 ${chapters.length} · ${source?.label ?? ''}',
                    style: const TextStyle(
                      color: PcColors.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 180,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 2.4,
              ),
              delegate: SliverChildBuilderDelegate((context, index) {
                final chapter = chapters[index];
                return GestureDetector(
                  onTap: () => _openChapter(chapter),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: PcColors.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: PcColors.line),
                    ),
                    child: Center(
                      child: Text(
                        chapter.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: PcColors.textSoft,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                );
              }, childCount: chapters.length),
            ),
          ),
        ],
      ),
    );
  }
}

class PcComicReaderPage extends StatefulWidget {
  const PcComicReaderPage({
    super.key,
    required this.title,
    required this.chapterName,
    required this.rawUrl,
    required this.sourceCode,
    required this.mid,
  });

  final String title;
  final String chapterName;
  final String rawUrl;
  final String sourceCode;
  final int mid;

  @override
  State<PcComicReaderPage> createState() => _PcComicReaderPageState();
}

class _PcComicReaderPageState extends State<PcComicReaderPage> {
  final MobileApi _api = MobileApi.instance;
  bool _loading = true;
  String? _error;
  List<String> _images = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final url = await _api.resolveComicChapterUrl(
        widget.sourceCode,
        widget.rawUrl,
      );
      final raw = await _api.fetchText(url);
      if (!mounted) return;
      setState(() {
        _images = _resolveImages(parseChapterImages(raw));
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  List<String> _resolveImages(List<String> images) {
    return images.map(_api.resolveServerUrl).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PcColors.bg,
      appBar: AppBar(title: Text('${widget.title} · ${widget.chapterName}')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? PcStatusView(message: _error!, onRetry: _load)
          : _images.isEmpty
          ? const PcStatusView(message: '暂无漫画图片')
          : ListView.builder(
              padding: const EdgeInsets.all(24),
              itemCount: _images.length,
              itemBuilder: (context, index) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: PcNetworkImage(
                      url: _images[index],
                      height: null,
                      fit: BoxFit.fitWidth,
                      fallbackIcon: Icons.broken_image_rounded,
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.text, this.selected = false, this.onTap});

  final String text;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? PcColors.accent.withValues(alpha: 0.16)
              : PcColors.surface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: selected ? PcColors.accent : PcColors.line),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: selected ? PcColors.accent : PcColors.textSoft,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}

String _stripHtml(String value) {
  return value
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .trim();
}

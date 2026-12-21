import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/app_storage.dart';
import '../core/models/json_utils.dart';
import '../core/models/video.dart';
import '../core/navigation.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/poster_card.dart';
import '../widgets/search_result_card.dart';
import 'comic_page.dart';
import 'drama_page.dart';
import 'novel_page.dart';

class ModuleSearchPage extends StatefulWidget {
  const ModuleSearchPage({super.key, required this.title, required this.mid});

  final String title;
  final int mid;

  @override
  State<ModuleSearchPage> createState() => _ModuleSearchPageState();
}

class _ModuleSearchPageState extends State<ModuleSearchPage> {
  final _api = MobileApi.instance;
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  List<Map<String, dynamic>> _items = const [];
  List<Map<String, dynamic>> _hotItems = const [];
  List<String> _history = const [];
  bool _loading = false;
  bool _loadingMore = false;
  bool _loadingHot = false;
  String _keyword = '';
  int _page = 1;
  int _total = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _history = AppStorage.instance.searchHistory(scope: 'mid${widget.mid}');
    _loadHot();
  }

  String get _historyScope => 'mid${widget.mid}';

  Future<void> _loadHot() async {
    setState(() => _loadingHot = true);
    try {
      final items = await _api.fetchSearchHotItems(mid: widget.mid);
      if (!mounted) return;
      setState(() => _hotItems = items);
    } catch (_) {
      // ignore
    } finally {
      if (mounted) setState(() => _loadingHot = false);
    }
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients || _loadingMore || _loading) return;
    if (_items.length >= _total && _total > 0) return;
    final p = _scrollController.position;
    if (p.pixels >= p.maxScrollExtent - 320) _search(_keyword, loadMore: true);
  }

  Future<void> _search(String value, {bool loadMore = false}) async {
    final keyword = value.trim();
    if (keyword.isEmpty) return;
    final nextPage = loadMore ? _page + 1 : 1;
    if (!loadMore) {
      await AppStorage.instance.addSearchHistory(keyword, scope: _historyScope);
      _history = AppStorage.instance.searchHistory(scope: _historyScope);
    }
    setState(() {
      _loading = !loadMore;
      _loadingMore = loadMore;
      _keyword = keyword;
      if (!loadMore) {
        _items = const [];
        _total = 0;
      }
    });
    try {
      final result = switch (widget.mid) {
        2 => await _api.fetchNovelList(
          keyword: keyword,
          page: nextPage,
          limit: 30,
        ),
        12 => await _api.fetchComicList(
          keyword: keyword,
          page: nextPage,
          limit: 30,
        ),
        _ => await _api.fetchDramaList(
          keyword: keyword,
          page: nextPage,
          limit: 30,
        ),
      };
      if (!mounted) return;
      setState(() {
        _page = nextPage;
        _total = result.total;
        _items = loadMore ? [..._items, ...result.items] : result.items;
      });
    } catch (e) {
      if (mounted) {
        showGlassMessage(context, '搜索失败：$e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  Widget _buildHistory(Color fg) {
    if (_history.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '搜索历史',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: fg),
              ),
              const Spacer(),
              TextButton(
                onPressed: () async {
                  await AppStorage.instance.clearSearchHistory(scope: _historyScope);
                  if (!mounted) return;
                  setState(() => _history = const []);
                },
                child: const Text('清空', style: TextStyle(fontSize: 13)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _history
                .map(
                  (word) => GestureDetector(
                    onTap: () {
                      _controller.text = word;
                      _search(word);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: fg.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(word, style: TextStyle(fontSize: 13, color: fg)),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildHot(Color fg) {
    if (_loadingHot) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_hotItems.isEmpty) {
      return Center(
        child: Text(
          '输入关键词搜索${widget.title}',
          style: TextStyle(color: fg.withValues(alpha: 0.55)),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 16,
                decoration: BoxDecoration(
                  color: const Color(0xFF3B82F6),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '全站热搜',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _hotItems.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.62,
            ),
            itemBuilder: (context, index) {
              final item = _hotItems[index];
              final name = asString(
                item['vod_name'] ??
                    item['art_name'] ??
                    item['manga_name'] ??
                    item['name'] ??
                    item['title'],
              );
              final id = asInt(
                item['vod_id'] ??
                    item['art_id'] ??
                    item['manga_id'] ??
                    item['id'],
              );
              final video = VideoItem.fromJson({
                ...item,
                'vod_id': id,
                'vod_name': name,
                'vod_pic': asString(
                  item['vod_pic'] ??
                      item['art_pic'] ??
                      item['manga_pic'] ??
                      item['pic'] ??
                      item['cover'],
                ),
              });
              return PosterCard(
                video: video,
                onTap: () {
                  if (id > 0) {
                    _openItem(item);
                  } else if (name.isNotEmpty) {
                    _controller.text = name;
                    _search(name);
                  }
                },
              );
            },
          ),
        ),
      ],
    );
  }

  void _openItem(Map<String, dynamic> item) {
    switch (widget.mid) {
      case 2:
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
        return;
      case 12:
        final id = asInt(item['manga_id'] ?? item['id']);
        if (id <= 0) return;
        openGlassPage(
          context,
          ComicReaderPage(
            mangaId: id,
            title: asString(item['manga_name'] ?? item['name'] ?? '漫画'),
            cover: asString(item['manga_pic'] ?? item['pic'] ?? item['cover']),
          ),
        );
        return;
      default:
        final id = asInt(item['vod_id'] ?? item['id']);
        if (id <= 0) return;
        openGlassPage(context, DramaDetailPage(vodId: id));
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final fg = Theme.of(context).colorScheme.onSurface;
    return GlassScaffold(
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(Icons.arrow_back_ios_new_rounded, color: fg),
                  ),
                  Expanded(
                    child: SizedBox(
                      height: 40,
                      child: TextField(
                        controller: _controller,
                        autofocus: true,
                        textInputAction: TextInputAction.search,
                        onSubmitted: _search,
                        style: TextStyle(color: fg, fontSize: 14),
                        decoration: InputDecoration(
                          hintText: '搜索${widget.title}',
                          hintStyle: TextStyle(
                            color: fg.withValues(alpha: 0.45),
                            fontSize: 14,
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            size: 20,
                            color: fg.withValues(alpha: 0.55),
                          ),
                          suffixIcon: ListenableBuilder(
                            listenable: _controller,
                            builder: (context, _) => _controller.text.isEmpty
                                ? const SizedBox.shrink()
                                : IconButton(
                                    onPressed: () {
                                      _controller.clear();
                                      setState(() {
                                        _keyword = '';
                                        _items = const [];
                                        _total = 0;
                                      });
                                    },
                                    icon: Icon(
                                      Icons.close_rounded,
                                      color: fg.withValues(alpha: 0.7),
                                    ),
                                  ),
                          ),
                          filled: true,
                          fillColor: const Color(0xFFF2F3F5),
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 0,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(20),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _keyword.isEmpty && _items.isEmpty && !_loading
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildHistory(fg),
                        Expanded(child: _buildHot(fg)),
                      ],
                    )
                  : _items.isEmpty && !_loading
                  ? Center(
                      child: Text(
                        '没有找到相关内容',
                        style: TextStyle(color: fg.withValues(alpha: 0.55)),
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(0, 4, 0, 120),
                      itemCount: _items.length + (_loadingMore ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index >= _items.length) {
                          return const Center(
                            child: Padding(
                              padding: EdgeInsets.all(16),
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          );
                        }
                        final item = _items[index];
                        final title = asString(
                          item['vod_name'] ??
                              item['art_name'] ??
                              item['manga_name'] ??
                              item['name'] ??
                              item['title'],
                          '未命名',
                        );
                        final pic = _api.imageUrl(
                          asString(
                            item['vod_pic'] ??
                                item['art_pic'] ??
                                item['manga_pic'] ??
                                item['pic'] ??
                                item['cover'],
                          ),
                        );
                        final remarks = asString(
                          item['vod_remarks'] ??
                              item['art_remarks'] ??
                              item['manga_remarks'] ??
                              item['remarks'] ??
                              item['note'],
                        );
                        final area = asString(
                          item['vod_area'] ?? item['area'] ?? item['type_name'],
                        );
                        final year = asString(item['vod_year'] ?? item['year']);
                        final typeName = asString(item['type_name']);
                        final director = asString(
                          item['vod_director'] ??
                              item['director'] ??
                              item['art_author'] ??
                              item['manga_author'] ??
                              item['author'],
                        );
                        final actor = asString(
                          item['vod_actor'] ?? item['actor'],
                        );
                        return SearchResultCard(
                          title: title,
                          imageUrl: pic,
                          keyword: _keyword,
                          remarks: remarks,
                          area: area,
                          year: year,
                          typeName: (widget.mid == 1 || widget.mid == 13)
                              ? typeName
                              : '',
                          director: director,
                          actor: actor,
                          actionLabel: widget.mid == 2
                              ? '立即阅读'
                              : (widget.mid == 12 ? '立即阅读' : '立即播放'),
                          onTap: () => _openItem(item),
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

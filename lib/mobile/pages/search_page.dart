import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/app_storage.dart';
import '../core/models/video.dart';
import '../core/navigation.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/poster_card.dart';
import '../widgets/search_result_card.dart';
import '../widgets/state_views.dart';
import 'detail_page.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, this.standalone = false, this.pickMode = false});

  final bool standalone;

  /// 选片模式：点击结果返回 VideoItem，不进入详情页（用于一起看选视频等场景）。
  final bool pickMode;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final MobileApi _api = MobileApi.instance;
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<VideoItem> _results = const [];
  List<Map<String, dynamic>> _hotItems = const [];
  List<String> _history = const [];
  String _query = '';
  int _page = 0;
  int _pages = 0;
  int _total = 0;
  bool _loading = false;
  bool _loadingMore = false;
  bool _loadingHot = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _history = AppStorage.instance.searchHistory(scope: 'vod');
    _loadHot();
  }

  Future<void> _loadHot() async {
    setState(() => _loadingHot = true);
    try {
      final items = await _api.fetchSearchHotItems(mid: 1);
      if (!mounted) return;
      setState(() => _hotItems = items);
    } catch (_) {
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
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 320) {
      _loadMore();
    }
  }

  Future<void> _submit([String? value]) async {
    final keyword = (value ?? _controller.text).trim();
    if (keyword.isEmpty) {
      showGlassMessage(context, '请输入搜索关键词');
      return;
    }
    _controller.text = keyword;
    _query = keyword;
    await AppStorage.instance.addSearchHistory(keyword, scope: 'vod');
    setState(() => _history = AppStorage.instance.searchHistory(scope: 'vod'));
    _page = 0;
    _pages = 0;
    _results = const [];
    _error = null;
    await _search(page: 1);
  }

  Future<void> _search({required int page}) async {
    if (page == 1) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      final result = await _api.search(_query, page: page, limit: 18);
      if (!mounted) return;
      setState(() {
        _results = page == 1 ? result.items : [..._results, ...result.items];
        _page = result.page;
        _pages = result.pages;
        _total = result.total;
        _loading = false;
        _loadingMore = false;
      });
    } catch (error) {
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
    if (_query.isEmpty) return;
    if (_pages > 0 && _page >= _pages) return;
    await _search(page: _page + 1);
  }

  void _openDetail(VideoItem video) {
    if (widget.pickMode) {
      Navigator.of(context).pop(video);
      return;
    }
    FocusScope.of(context).unfocus();
    openGlassPage(context, DetailPage(vodId: video.id));
  }

  @override
  Widget build(BuildContext context) {
    final fg = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF121212) : const Color(0xFFF5F6F8);
    final body = ColoredBox(
      color: pageBg,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => Navigator.of(context).maybePop(),
                  behavior: HitTestBehavior.opaque,
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: fg,
                      size: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    height: 36,
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : const Color(0xFFECEEF1),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        Icon(
                          Icons.search_rounded,
                          size: 18,
                          color: isDark
                              ? Colors.white54
                              : const Color(0xFF8A8F99),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _controller,
                            autofocus: true,
                            textInputAction: TextInputAction.search,
                            onSubmitted: _submit,
                            style: TextStyle(color: fg, fontSize: 16),
                            decoration: InputDecoration(
                              hintText: '搜索你想看的影片',
                              hintStyle: TextStyle(
                                color: fg.withValues(alpha: 0.45),
                                fontSize: 16,
                              ),
                              isDense: true,
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ),
                        ListenableBuilder(
                          listenable: _controller,
                          builder: (context, _) => _controller.text.isEmpty
                              ? const SizedBox(width: 0)
                              : GestureDetector(
                                  onTap: () {
                                    _controller.clear();
                                    setState(() {
                                      _query = '';
                                      _results = const [];
                                      _total = 0;
                                      _error = null;
                                      _page = 0;
                                      _pages = 0;
                                    });
                                  },
                                  child: Container(
                                    width: 18,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.white38
                                          : const Color(0xFF9A9FA8),
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: const Icon(
                                      Icons.close,
                                      size: 12,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: () => _submit(),
                  behavior: HitTestBehavior.opaque,
                  child: const Text(
                    '搜索',
                    style: TextStyle(
                      color: Color(0xFF2E76F5),
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
    if (!widget.standalone) return body;
    return GlassScaffold(child: SafeArea(child: body));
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
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: fg),
              ),
              const Spacer(),
              TextButton(
                onPressed: () async {
                  await AppStorage.instance.clearSearchHistory(scope: 'vod');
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
                      _submit(word);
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

  Widget _buildBody() {
    final fg = Theme.of(context).colorScheme.onSurface;
    if (_loading && _results.isEmpty) return const SizedBox.shrink();

    if (_query.isEmpty) {
      final history = _buildHistory(fg);
      if (_loadingHot) {
        return Column(
          children: [history, const Expanded(child: Center(child: CircularProgressIndicator()))],
        );
      }
      if (_hotItems.isEmpty) {
        return Column(
          children: [
            history,
            Expanded(
              child: Center(
                child: Text(
                  '输入关键词搜索视频',
                  style: TextStyle(color: fg.withValues(alpha: 0.55)),
                ),
              ),
            ),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          history,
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
                final name =
                    (item['vod_name'] ?? item['name'] ?? item['title'] ?? '')
                        .toString();
                final id =
                    int.tryParse(
                      (item['vod_id'] ?? item['id'] ?? '0').toString(),
                    ) ??
                    0;
                final video = VideoItem.fromJson({
                  ...item,
                  'vod_id': id,
                  'vod_name': name,
                  'vod_pic':
                      (item['vod_pic'] ?? item['pic'] ?? item['cover'] ?? '')
                          .toString(),
                });
                return PosterCard(
                  video: video,
                  onTap: () {
                    if (id > 0) {
                      if (widget.pickMode) {
                        Navigator.of(context).pop(video);
                      } else {
                        openGlassPage(context, DetailPage(vodId: id));
                      }
                    } else if (name.isNotEmpty) {
                      _controller.text = name;
                      _submit(name);
                    }
                  },
                );
              },
            ),
          ),
        ],
      );
    }

    if (_error != null && _results.isEmpty) {
      return GlassErrorView(message: _error!, onRetry: () => _search(page: 1));
    }

    if (_results.isEmpty) {
      return GlassEmpty(
        message: '没有找到「$_query」相关的影片\n换个关键词试试',
        icon: Icons.search_off_rounded,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(0, 0, 0, 120),
            itemCount: _results.length + (_loadingMore ? 1 : 0),
            itemBuilder: (context, index) {
              if (index >= _results.length) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                );
              }
              final video = _results[index];
              return SearchResultCard(
                title: video.name,
                imageUrl: _api.imageUrl(video.pic),
                keyword: _query,
                remarks: video.remarks,
                area: video.area,
                year: video.year,
                onTap: () => _openDetail(video),
              );
            },
          ),
        ),
      ],
    );
  }
}

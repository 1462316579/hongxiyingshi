import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/models/video.dart';
import '../core/navigation.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/poster_card.dart';
import '../widgets/state_views.dart';
import 'detail_page.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, this.standalone = false});

  final bool standalone;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final MobileApi _api = MobileApi.instance;
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<VideoItem> _results = const [];
  List<String> _suggestions = const [];
  String _query = '';
  int _page = 0;
  int _pages = 0;
  int _total = 0;
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadSuggestions();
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

  Future<void> _loadSuggestions() async {
    try {
      final hot = await _api.fetchSearchHotWords();
      if (!mounted) return;
      setState(() => _suggestions = hot.take(12).toList(growable: false));
    } catch (_) {
      // 推荐词不是关键路径，静默失败。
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
      final result = await _api.search(
        _query,
        page: page,
        limit: 18,
      );
      if (!mounted) return;
      setState(() {
        _results = page == 1
            ? result.items
            : [..._results, ...result.items];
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
    FocusScope.of(context).unfocus();
    openGlassPage(context, DetailPage(vodId: video.id));
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      children: [
        _buildHeader(),
        Expanded(child: _buildBody()),
      ],
    );
    if (!widget.standalone) return content;
    return GlassScaffold(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Row(
              children: [
                GlassIconButton(
                  icon: Icons.arrow_back_ios_new_rounded,
                  size: 40,
                  iconSize: 18,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: 10),
                const Text(
                  '搜索',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: GlassPalette.ink,
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: content),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: EdgeInsets.fromLTRB(18, widget.standalone ? 14 : 16, 18, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.standalone) ...[
            const Text(
              '搜索',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: GlassPalette.ink,
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              '输入片名、演员或关键词',
              style: TextStyle(fontSize: 12, color: GlassPalette.inkFaint),
            ),
            const SizedBox(height: 16),
          ],
          Row(
            children: [
              Expanded(
                child: GlassTextField(
                  controller: _controller,
                  hintText: '搜索你想看的影片',
                  icon: Icons.search_rounded,
                  textInputAction: TextInputAction.search,
                  onSubmitted: _submit,
                  suffix: IconButton(
                    icon: const Icon(
                      Icons.arrow_forward_rounded,
                      color: GlassPalette.accent,
                    ),
                    onPressed: _submit,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const GlassLoading(label: '正在搜索');

    if (_query.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 120),
        children: [
          if (_suggestions.isNotEmpty) ...[
            const SectionHeader(title: '大家都在看', subtitle: '点击快速搜索'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _suggestions
                  .map(
                    (word) => GlassPill(
                      label: word,
                      icon: Icons.local_fire_department_rounded,
                      onTap: () => _submit(word),
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
          const SizedBox(height: 40),
          Center(
            child: Column(
              children: [
                Icon(
                  Icons.travel_explore_rounded,
                  size: 56,
                  color: Colors.white.withValues(alpha: 0.18),
                ),
                const SizedBox(height: 14),
                const Text(
                  '搜索整个片库',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: GlassPalette.inkSoft,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  '支持影片名称模糊匹配',
                  style: TextStyle(
                    fontSize: 12,
                    color: GlassPalette.inkFaint,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (_error != null && _results.isEmpty) {
      return GlassErrorView(
        message: _error!,
        onRetry: () => _search(page: 1),
      );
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
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
          child: Text(
            '「$_query」共 $_total 个结果',
            style: const TextStyle(
              fontSize: 11.5,
              color: GlassPalette.inkFaint,
            ),
          ),
        ),
        Expanded(
          child: GridView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 120),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 12,
              mainAxisSpacing: 16,
              childAspectRatio: 0.55,
            ),
            itemCount: _results.length + (_loadingMore ? 3 : 0),
            itemBuilder: (context, index) {
              if (index >= _results.length) {
                return const Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                );
              }
              final video = _results[index];
              return PosterCard(
                video: video,
                onTap: () => _openDetail(video),
              );
            },
          ),
        ),
      ],
    );
  }
}

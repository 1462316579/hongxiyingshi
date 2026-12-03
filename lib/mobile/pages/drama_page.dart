import 'dart:math';

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import '../core/api/mobile_api.dart';
import '../core/models/json_utils.dart';
import '../core/models/video.dart';
import '../core/navigation.dart';
import '../core/app_config.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/poster_card.dart';
import '../widgets/state_views.dart';
import 'drama_player_page.dart';

/// 短剧模块：分类、搜索、分页列表与短剧详情。
class DramaPage extends StatefulWidget {
  const DramaPage({super.key, this.asTab = false});

  final bool asTab;

  @override
  State<DramaPage> createState() => _DramaPageState();
}

class _DramaPageState extends State<DramaPage> {
  final _api = MobileApi.instance;
  final _searchController = TextEditingController();
  final PageController _feedController = PageController();
  late Future<List<dynamic>> _categoriesFuture;
  List<Map<String, dynamic>> _items = const [];
  int _selectedCategory = 0;
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  String _keyword = '';
  int _generation = 0;
  final _random = Random();
  int _activeIndex = 0;
  int _recommendationGeneration = 0;
  final Map<int, VideoDetail> _recommendedDetails = {};
  final Map<int, int> _recommendedEpisodes = {};
  final Map<int, int> _recommendedSources = {};

  @override
  void initState() {
    super.initState();
    _categoriesFuture = _api.fetchTypes(mid: AppConfig.dramaMid);
    _load(refresh: true);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _feedController.dispose();
    super.dispose();
  }

  Future<void> _load({bool refresh = false}) async {
    if (refresh) _page = 1;
    if (_loadingMore && !refresh) return;
    final generation = ++_generation;
    final page = _page;
    setState(() {
      _loading = page == 1;
      _loadingMore = page > 1;
    });
    try {
      final result = await _api.fetchDramaList(
        typeId: _selectedCategory,
        keyword: _keyword,
        page: page,
        limit: 20,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        final pageItems = [...result.items];
        if (page == 1 && _keyword.isEmpty) pageItems.shuffle(_random);
        _items = page == 1 ? pageItems : [..._items, ...pageItems];
        _loading = false;
        _loadingMore = false;
      });
      if (page == 1 && result.items.isNotEmpty) {
        _activeIndex = 0;
        _recommendationGeneration++;
        _startRandomFeedAt(_activeIndex);
      }
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
      });
      showGlassMessage(context, '加载短剧失败：$error');
    }
  }

  void _search(String value) {
    _keyword = value.trim();
    _load(refresh: true);
  }

  bool get _isFeedMode => _selectedCategory == 0 && _keyword.isEmpty;

  @override
  Widget build(BuildContext context) {
    final feedMode = _isFeedMode;
    return Scaffold(
      backgroundColor: feedMode ? Colors.black : Theme.of(context).scaffoldBackgroundColor,
      body: feedMode ? _buildFeed(context) : _buildCategoryGrid(context),
    );
  }

  Widget _buildFeed(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: _items.isEmpty && !_loading
              ? const GlassEmpty(message: '暂无短剧')
              : PageView.builder(
                  controller: _feedController,
                  scrollDirection: Axis.vertical,
                  itemCount: _items.length,
                  onPageChanged: (index) {
                    setState(() {
                      _activeIndex = index;
                      _recommendationGeneration++;
                    });
                    _startRandomFeedAt(index);
                    if (index >= _items.length - 2 && !_loadingMore) {
                      _page++;
                      _load();
                    }
                  },
                  itemBuilder: (context, index) {
                    if (index >= _items.length) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final item = _items[index];
                    final id = asInt(
                      item['vod_id'] ?? item['drama_id'] ?? item['id'],
                    );
                    return _DramaFeedCard(
                      key: ValueKey('${item['vod_id'] ?? item['id']}:$index'),
                      item: VideoItem.fromJson(item),
                      api: _api,
                      isActive: index == _activeIndex,
                      detail: _recommendedDetails[index],
                      initialEpisodeIndex: _recommendedEpisodes[index] ?? 0,
                      initialSourceIndex: _recommendedSources[index] ?? 0,
                      onNext: () {
                        if (index + 1 < _items.length &&
                            _feedController.hasClients) {
                          _feedController.nextPage(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeOut,
                          );
                        }
                      },
                      onOpen: () {
                        if (id > 0) {
                          openGlassPage(
                            context,
                            DramaDetailPage(vodId: id),
                          );
                        }
                      },
                    );
                  },
                ),
        ),
        SafeArea(
          child: Column(
            children: [
              _buildTopBar(dark: true),
              _buildCategoryTabs(dark: true),
              const Spacer(),
              if (_loading && _items.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(bottom: 24),
                  child: Center(child: CircularProgressIndicator(color: Colors.white)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryGrid(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          _buildTopBar(dark: false),
          _buildCategoryTabs(dark: false),
          Expanded(
            child: _loading && _items.isEmpty
                ? const GlassLoading()
                : _items.isEmpty
                    ? GlassEmpty(message: _keyword.isEmpty ? '暂无短剧' : '没有找到相关短剧')
                    : RefreshIndicator(
                        onRefresh: () => _load(refresh: true),
                        child: NotificationListener<ScrollNotification>(
                          onNotification: (notification) {
                            if (notification.metrics.extentAfter < 220 &&
                                !_loadingMore) {
                              _page++;
                              _load();
                            }
                            return false;
                          },
                          child: GridView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              mainAxisSpacing: 12,
                              crossAxisSpacing: 10,
                              childAspectRatio: 0.55,
                            ),
                            itemCount: _items.length + (_loadingMore ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (index >= _items.length) {
                                return const Center(
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                );
                              }
                              final item = VideoItem.fromJson(_items[index]);
                              return PosterCard(
                                video: item,
                                onTap: () => openGlassPage(
                                  context,
                                  DramaDetailPage(vodId: item.id),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar({required bool dark}) {
    final fg = dark ? Colors.white : Theme.of(context).colorScheme.onSurface;
    final fill = dark ? Colors.black.withValues(alpha: .35) : const Color(0xFFF2F3F5);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: TextField(
        controller: _searchController,
        textInputAction: TextInputAction.search,
        onSubmitted: _search,
        style: TextStyle(color: fg),
        decoration: InputDecoration(
          hintText: '搜索短剧',
          hintStyle: TextStyle(color: fg.withValues(alpha: 0.6)),
          prefixIcon: Icon(Icons.search_rounded, color: fg.withValues(alpha: 0.7)),
          filled: true,
          fillColor: fill,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          suffixIcon: _searchController.text.isEmpty
              ? null
              : IconButton(
                  onPressed: () {
                    _searchController.clear();
                    _search('');
                  },
                  icon: Icon(Icons.close_rounded, color: fg.withValues(alpha: 0.7)),
                ),
        ),
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  Widget _buildCategoryTabs({required bool dark}) {
    final fg = dark ? Colors.white : Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      height: 44,
      child: FutureBuilder<List<dynamic>>(
        future: _categoriesFuture,
        builder: (context, snapshot) {
          final categories = snapshot.data ?? const [];
          return ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _feedCategory(0, '推荐', dark: dark, fg: fg),
              for (final category in categories)
                _feedCategory(category.id, category.name, dark: dark, fg: fg),
            ],
          );
        },
      ),
    );
  }

  Future<void> _startRandomFeedAt(int index) async {
    if (!_isFeedMode) return;
    if (index < 0 || index >= _items.length) return;
    final generation = _recommendationGeneration;
    final playId = asInt(_items[index]['vod_id'] ?? _items[index]['id']);
    if (playId <= 0) return;
    if (_recommendedDetails.containsKey(index)) {
      final detail = _recommendedDetails[index]!;
      final playableSources = detail.playSources
          .where((source) => source.episodes.isNotEmpty)
          .toList(growable: false);
      if (playableSources.isNotEmpty) {
        final source = playableSources[_random.nextInt(playableSources.length)];
        final sourceIndex = detail.playSources.indexOf(source);
        final episodeIndex = _random.nextInt(source.episodes.length);
        setState(() {
          _recommendedSources[index] = sourceIndex;
          _recommendedEpisodes[index] = episodeIndex;
        });
        return;
      }
    }
    try {
      final detail = await _api.fetchDramaVideoDetail(playId);
      if (!mounted || generation != _recommendationGeneration) return;
      final playableSources = detail.playSources
          .where((source) => source.episodes.isNotEmpty)
          .toList(growable: false);
      if (playableSources.isEmpty) return;
      final randomSource =
          playableSources[_random.nextInt(playableSources.length)];
      final randomEpisode = _random.nextInt(randomSource.episodes.length);
      if (mounted && generation == _recommendationGeneration) {
        final selectedSourceIndex = detail.playSources.indexOf(randomSource);
        setState(() {
          _recommendedDetails[index] = detail;
          _recommendedEpisodes[index] = randomEpisode;
          _recommendedSources[index] = selectedSourceIndex;
        });
      }
    } catch (_) {
      // Keep the poster visible if random recommendation playback cannot load.
    }
  }

  Widget _feedCategory(int id, String label, {required bool dark, required Color fg}) => Padding(
    padding: const EdgeInsets.only(right: 16),
    child: InkWell(
      onTap: () {
        if (_selectedCategory == id) return;
        setState(() {
          _selectedCategory = id;
          _page = 1;
          _activeIndex = 0;
        });
        _load(refresh: true);
      },
      child: Center(
        child: Text(
          label,
          style: TextStyle(
            color: _selectedCategory == id ? fg : fg.withValues(alpha: 0.65),
            fontSize: 16,
            fontWeight: _selectedCategory == id
                ? FontWeight.bold
                : FontWeight.normal,
          ),
        ),
      ),
    ),
  );
}

class _DramaFeedCard extends StatefulWidget {
  const _DramaFeedCard({
    super.key,
    required this.item,
    required this.api,
    required this.onOpen,
    required this.isActive,
    required this.detail,
    required this.initialEpisodeIndex,
    required this.initialSourceIndex,
    required this.onNext,
  });
  final VideoItem item;
  final MobileApi api;
  final VoidCallback onOpen;
  final bool isActive;
  final VideoDetail? detail;
  final int initialEpisodeIndex;
  final int initialSourceIndex;
  final VoidCallback onNext;

  @override
  State<_DramaFeedCard> createState() => _DramaFeedCardState();
}

class _DramaFeedCardState extends State<_DramaFeedCard> {
  VideoPlayerController? _controller;
  int _playGeneration = 0;
  bool _videoLoading = false;
  String? _videoError;
  bool _danmaku = true;
  bool _favorite = false;
  bool _liked = false;
  bool _busy = false;
  final _commentController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _restoreStatus();
    _syncPlayback();
  }

  @override
  void didUpdateWidget(covariant _DramaFeedCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive ||
        oldWidget.detail != widget.detail ||
        oldWidget.initialEpisodeIndex != widget.initialEpisodeIndex ||
        oldWidget.initialSourceIndex != widget.initialSourceIndex) {
      _syncPlayback();
    }
  }

  @override
  void dispose() {
    _playGeneration++;
    _controller?.dispose();
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _syncPlayback() async {
    final generation = ++_playGeneration;
    final oldController = _controller;
    _controller = null;
    await oldController?.dispose();
    if (!widget.isActive || !mounted) return;
    final detail = widget.detail;
    if (detail == null || detail.playSources.isEmpty) return;
    final sourceIndex = widget.initialSourceIndex.clamp(
      0,
      detail.playSources.length - 1,
    );
    final source = detail.playSources[sourceIndex];
    if (source.episodes.isEmpty) return;
    final episodeIndex = widget.initialEpisodeIndex.clamp(
      0,
      source.episodes.length - 1,
    );
    setState(() {
      _videoLoading = true;
      _videoError = null;
    });
    try {
      final resolved = await widget.api.resolvePlayUrl(
        source.episodes[episodeIndex].url,
        customParseUrl: source.needsParse ? source.parseUrl : null,
      );
      if (!mounted ||
          generation != _playGeneration ||
          resolved == null ||
          resolved.isEmpty) {
        return;
      }
      final controller = VideoPlayerController.networkUrl(
        Uri.parse(resolved),
        httpHeaders: {
          if (source.referer.isNotEmpty) 'Referer': source.referer,
          'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/124.0 Mobile Safari/537.36',
        },
      );
      await controller.initialize();
      if (!mounted || generation != _playGeneration) {
        await controller.dispose();
        return;
      }
      controller.setLooping(false);
      controller.addListener(() => _onVideoChanged(controller));
      setState(() {
        _controller = controller;
        _videoLoading = false;
      });
      await controller.play();
    } catch (error) {
      if (!mounted || generation != _playGeneration) return;
      setState(() {
        _videoLoading = false;
        _videoError = error.toString();
      });
    }
  }

  void _onVideoChanged(VideoPlayerController controller) {
    if (!mounted || !identical(controller, _controller)) return;
    if (controller.value.isCompleted) widget.onNext();
  }

  Future<void> _restoreStatus() async {
    try {
      final values = await Future.wait<bool>([
        widget.api.isFavorite(widget.item.id, mid: AppConfig.dramaMid),
        widget.api.isLiked(widget.item.id, mid: AppConfig.dramaMid),
      ]);
      if (mounted) {
        setState(() {
          _favorite = values[0];
          _liked = values[1];
        });
      }
    } catch (_) {}
  }

  Future<void> _toggleFavorite() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _favorite = !_favorite;
    });
    try {
      await widget.api.toggleFavorite(
        vodId: widget.item.id,
        favorite: _favorite,
        mid: AppConfig.dramaMid,
      );
    } catch (_) {
      if (mounted) setState(() => _favorite = !_favorite);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleLike() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _liked = !_liked;
    });
    try {
      await widget.api.toggleLike(
        vodId: widget.item.id,
        like: _liked,
        mid: AppConfig.dramaMid,
      );
    } catch (_) {
      if (mounted) setState(() => _liked = !_liked);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openComments() async {
    final comments = await widget.api.fetchComments(
      widget.item.id,
      mid: AppConfig.dramaMid,
    );
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF17191D),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            18,
            18,
            MediaQuery.viewInsetsOf(sheetContext).bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '评论 · ${comments.total}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 260,
                child: comments.items.isEmpty
                    ? const Center(
                        child: Text(
                          '暂无评论',
                          style: TextStyle(color: Colors.white70),
                        ),
                      )
                    : ListView(
                        children: [
                          for (final comment in comments.items)
                            ListTile(
                              title: Text(
                                comment.name,
                                style: const TextStyle(color: Colors.white70),
                              ),
                              subtitle: Text(
                                comment.content,
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                        ],
                      ),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _commentController,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(hintText: '说点什么…'),
                    ),
                  ),
                  IconButton(
                    onPressed: () async {
                      final text = _commentController.text.trim();
                      if (text.isEmpty) return;
                      await widget.api.addComment(
                        widget.item.id,
                        text,
                        mid: AppConfig.dramaMid,
                      );
                      _commentController.clear();
                      if (sheetContext.mounted) {
                        Navigator.of(sheetContext).pop();
                      }
                    },
                    icon: const Icon(Icons.send_rounded, color: Colors.white),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final image = widget.api.imageUrl(widget.item.pic);
    return GestureDetector(
      onDoubleTap: _toggleLike,
      onTap: () {
        final c = _controller;
        if (c == null || !c.value.isInitialized) {
          widget.onOpen();
          return;
        }
        if (c.value.isPlaying) {
          c.pause();
        } else {
          c.play();
        }
        setState(() {});
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (image.isNotEmpty)
            CachedNetworkImage(imageUrl: image, fit: BoxFit.cover),
          if (_controller != null && _controller!.value.isInitialized)
            Center(
              child: SizedBox.expand(
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: _controller!.value.size.width,
                    height: _controller!.value.size.height,
                    child: VideoPlayer(_controller!),
                  ),
                ),
              ),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x99000000),
                  Colors.transparent,
                  Color(0xD9000000),
                ],
                stops: [0, .38, 1],
              ),
            ),
          ),
          Positioned(
            right: 12,
            bottom: 28,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _action(
                  Icons.star_rounded,
                  _favorite ? Colors.amber : Colors.white,
                  '收藏',
                  _toggleFavorite,
                ),
                _action(
                  Icons.chat_bubble_rounded,
                  Colors.white,
                  '评论',
                  _openComments,
                ),
                _action(
                  Icons.favorite_rounded,
                  _liked ? Colors.redAccent : Colors.white,
                  '点赞',
                  _toggleLike,
                ),
                _action(
                  Icons.share_rounded,
                  Colors.white,
                  '分享',
                  () => Share.share(
                    '${widget.item.name} ${widget.api.baseUrl}/v1/drama/detail?vod_id=${widget.item.id}',
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 16,
            right: 86,
            bottom: 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    InkWell(
                      onTap: () => setState(() => _danmaku = !_danmaku),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Icon(
                          _danmaku ? Icons.subtitles_rounded : Icons.subtitles_off_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    TextButton(
                      onPressed: widget.onOpen,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        backgroundColor: Colors.black.withValues(alpha: 0.35),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('选集', style: TextStyle(fontSize: 13)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  widget.item.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          if (_controller != null && _controller!.value.isInitialized)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: VideoProgressIndicator(
                _controller!,
                allowScrubbing: true,
                padding: EdgeInsets.zero,
                colors: const VideoProgressColors(
                  playedColor: Colors.white,
                  bufferedColor: Colors.white38,
                  backgroundColor: Colors.white24,
                ),
              ),
            ),
          if (_liked)
            const Center(
              child: Icon(Icons.favorite, color: Colors.white, size: 94),
            ),
          if (_controller == null || !_controller!.value.isPlaying)
            if (!_videoLoading && _videoError == null)
              const Center(
                child: Icon(
                  Icons.play_circle_outline_rounded,
                  color: Colors.white70,
                  size: 68,
                ),
              ),
          if (_videoLoading)
            const Center(child: CircularProgressIndicator(color: Colors.white)),
          if (_videoError != null)
            Positioned(
              left: 20,
              bottom: 80,
              child: Text('自动播放失败', style: TextStyle(color: Colors.white70)),
            ),
        ],
      ),
    );
  }

  Widget _action(
    IconData icon,
    Color color,
    String label,
    VoidCallback onTap,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: InkWell(
      onTap: onTap,
      child: Column(
        children: [
          Icon(icon, color: color, size: 32),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 11),
          ),
        ],
      ),
    ),
  );
}

class _DramaSearchPage extends StatefulWidget {
  const _DramaSearchPage();

  @override
  State<_DramaSearchPage> createState() => _DramaSearchPageState();
}

class _DramaSearchPageState extends State<_DramaSearchPage> {
  final _api = MobileApi.instance;
  final _controller = TextEditingController();
  List<VideoItem> _items = const [];
  bool _loading = false;

  Future<void> _search(String value) async {
    final keyword = value.trim();
    if (keyword.isEmpty) return;
    setState(() => _loading = true);
    try {
      final result = await _api.fetchDramaList(
        keyword: keyword,
        page: 1,
        limit: 30,
      );
      if (mounted) {
        setState(() => _items = result.items.map(VideoItem.fromJson).toList());
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GlassScaffold(
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: _controller,
            autofocus: true,
            onSubmitted: _search,
            decoration: const InputDecoration(
              hintText: '搜索短剧',
              prefixIcon: Icon(Icons.search),
            ),
          ),
        ),
        if (_loading) const LinearProgressIndicator(),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _items.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.55,
            ),
            itemBuilder: (context, index) => PosterCard(
              video: _items[index],
              onTap: () => openGlassPage(
                context,
                DramaDetailPage(vodId: _items[index].id),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// 短剧详情：海报、简介、线路与选集，直接调用短剧专用接口。
class DramaDetailPage extends StatefulWidget {
  const DramaDetailPage({
    super.key,
    required this.vodId,
    this.initialEpisodeIndex,
    this.initialPlayFrom,
    this.openEpisodePicker = false,
  });

  final int vodId;
  final int? initialEpisodeIndex;
  final String? initialPlayFrom;
  final bool openEpisodePicker;

  @override
  State<DramaDetailPage> createState() => _DramaDetailPageState();
}

class _DramaDetailPageState extends State<DramaDetailPage> {
  final _api = MobileApi.instance;
  VideoDetail? _detail;
  bool _loading = true;
  String? _error;
  int _sourceIndex = 0;
  bool _didOpenEpisodePicker = false;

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
      final detail = await _api.fetchDramaVideoDetail(widget.vodId);
      if (!mounted) return;
      final source = detail.playSources.indexWhere(
        (source) => source.code == widget.initialPlayFrom,
      );
      setState(() {
        _detail = detail;
        _sourceIndex = source < 0 ? 0 : source;
      });
      if (widget.openEpisodePicker && !_didOpenEpisodePicker) {
        _didOpenEpisodePicker = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showEpisodePicker();
        });
      }
      final episode = widget.initialEpisodeIndex;
      if (episode != null &&
          detail.playSources.isNotEmpty &&
          episode >= 0 &&
          episode < detail.playSources[_sourceIndex].episodes.length) {
        _play(episode);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _play(int episodeIndex) {
    final detail = _detail;
    if (detail == null || detail.playSources.isEmpty) return;
    openGlassPage(
      context,
      DramaPlayerPage(
        detail: detail,
        initialSourceIndex: _sourceIndex,
        initialEpisodeIndex: episodeIndex,
      ),
    );
  }

  Future<void> _showEpisodePicker() async {
    final detail = _detail;
    if (detail == null || detail.playSources.isEmpty) return;
    final source = detail
        .playSources[_sourceIndex.clamp(0, detail.playSources.length - 1)];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF17191D),
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * .45,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  '选集 · ${source.episodes.length}集',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 6,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1,
                  ),
                  itemCount: source.episodes.length,
                  itemBuilder: (context, index) => InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _play(index);
                    },
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .08),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        '${index + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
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
                Expanded(
                  child: Text(
                    '短剧详情',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: GlassPalette.ink,
                    ),
                  ),
                ),
                if (_detail != null)
                  IconButton(
                    tooltip: '选集',
                    onPressed: _showEpisodePicker,
                    icon: const Icon(
                      Icons.playlist_play_rounded,
                      color: GlassPalette.ink,
                    ),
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
    final detail = _detail;
    if (_error != null || detail == null) {
      return GlassErrorView(message: _error ?? '短剧不存在', onRetry: _load);
    }
    final sources = detail.playSources;
    final source = sources.isEmpty
        ? null
        : sources[_sourceIndex.clamp(0, sources.length - 1)];
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 100),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 110,
                height: 150,
                child: detail.item.pic.isEmpty
                    ? const ColoredBox(
                        color: GlassPalette.glassFillStrong,
                        child: Icon(
                          Icons.movie_rounded,
                          color: GlassPalette.inkFaint,
                        ),
                      )
                    : CachedNetworkImage(
                        imageUrl: _api.imageUrl(detail.item.pic),
                        fit: BoxFit.cover,
                        errorWidget: (_, _, _) => const ColoredBox(
                          color: GlassPalette.glassFillStrong,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    detail.item.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: GlassPalette.ink,
                    ),
                  ),
                  if (detail.item.remarks.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      detail.item.remarks,
                      style: const TextStyle(
                        fontSize: 12,
                        color: GlassPalette.accent,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (detail.year.isNotEmpty) _metaChip(detail.year),
                      if (detail.area.isNotEmpty) _metaChip(detail.area),
                      if (detail.item.score > 0)
                        _metaChip(detail.item.score.toStringAsFixed(1)),
                      if (source != null)
                        _metaChip('${source.episodes.length} 集'),
                    ],
                  ),
                  const SizedBox(height: 10),
                  GradientButton(
                    label: source == null ? '暂无播放源' : '立即播放',
                    icon: Icons.play_arrow_rounded,
                    onTap: source == null ? null : () => _play(0),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (detail.blurb.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(
            detail.blurb,
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.6,
              color: GlassPalette.inkSoft,
            ),
          ),
        ],
        if (sources.length > 1) ...[
          const SizedBox(height: 18),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: sources.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) => GlassPill(
                label: sources[index].show,
                selected: index == _sourceIndex,
                onTap: () => setState(() => _sourceIndex = index),
              ),
            ),
          ),
        ],
        const SizedBox(height: 18),
        if (source != null)
          GradientButton(
            label: '选集 · ${source.episodes.length}集',
            icon: Icons.playlist_play_rounded,
            onTap: _showEpisodePicker,
          ),
        const SizedBox(height: 10),
        if (source == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 30),
            child: GlassEmpty(message: '暂无选集'),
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
            itemCount: source.episodes.length,
            itemBuilder: (context, index) => GlassPill(
              label: source.episodes[index].name,
              onTap: () => _play(index),
            ),
          ),
      ],
    );
  }

  Widget _metaChip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: GlassPalette.glassFillStrong,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 11, color: GlassPalette.inkSoft),
      ),
    );
  }
}

part of 'drama_page.dart';

class DramaDetailPage extends StatefulWidget {
  const DramaDetailPage({
    super.key,
    required this.vodId,
    this.initialEpisodeIndex,
    this.initialPlayFrom,
    this.initialSourceIndex,
    this.initialPositionSeconds = 0,
    this.initialDetail,
    this.openEpisodePicker = false,
  });

  final int vodId;
  final int? initialEpisodeIndex;
  final String? initialPlayFrom;
  final int? initialSourceIndex;
  final int initialPositionSeconds;
  final VideoDetail? initialDetail;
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
  int _episodeIndex = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final initial = widget.initialDetail;
    if (initial != null) {
      _applyDetail(initial);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await _api.fetchDramaVideoDetail(widget.vodId);
      if (!mounted) return;
      _applyDetail(detail);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _applyDetail(VideoDetail detail) {
    var sourceIndex = widget.initialSourceIndex ?? 0;
    if (widget.initialPlayFrom != null) {
      final byCode = detail.playSources.indexWhere(
        (s) => s.code == widget.initialPlayFrom,
      );
      if (byCode >= 0) sourceIndex = byCode;
    }
    if (detail.playSources.isEmpty) {
      sourceIndex = 0;
    } else {
      sourceIndex = sourceIndex.clamp(0, detail.playSources.length - 1);
    }
    final episodes = detail.playSources.isEmpty
        ? const <PlayEpisode>[]
        : detail.playSources[sourceIndex].episodes;
    final episodeIndex = (widget.initialEpisodeIndex ?? 0).clamp(
      0,
      episodes.isEmpty ? 0 : episodes.length - 1,
    );

    setState(() {
      _detail = detail;
      _sourceIndex = sourceIndex;
      _episodeIndex = episodeIndex;
      _loading = false;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    return Scaffold(
      backgroundColor: const Color(0xFF0F1020),
      body: AuroraBackground(
        child: SafeArea(
          child: _loading
              ? const GlassLoading()
              : _error != null || detail == null
              ? GlassErrorView(message: _error ?? '加载失败', onRetry: _load)
              : _DramaPlayerView(
                  detail: detail,
                  api: _api,
                  sourceIndex: _sourceIndex,
                  episodeIndex: _episodeIndex,
                  initialPositionSeconds: widget.initialPositionSeconds,
                  onSourceChanged: (i) => setState(() {
                    _sourceIndex = i;
                    _episodeIndex = 0;
                  }),
                  onEpisodeChanged: (i) => setState(() => _episodeIndex = i),
                ),
        ),
      ),
    );
  }
}

class _DramaPlayerView extends StatefulWidget {
  const _DramaPlayerView({
    required this.detail,
    required this.api,
    required this.sourceIndex,
    required this.episodeIndex,
    required this.initialPositionSeconds,
    required this.onSourceChanged,
    required this.onEpisodeChanged,
  });

  final VideoDetail detail;
  final MobileApi api;
  final int sourceIndex;
  final int episodeIndex;
  final int initialPositionSeconds;
  final ValueChanged<int> onSourceChanged;
  final ValueChanged<int> onEpisodeChanged;

  @override
  State<_DramaPlayerView> createState() => _DramaPlayerViewState();
}

class _DramaPlayerViewState extends State<_DramaPlayerView> {
  bool _favorite = false;
  bool _liked = false;
  bool _busy = false;

  PlaySource? get _source {
    final sources = widget.detail.playSources;
    if (sources.isEmpty) return null;
    return sources[widget.sourceIndex.clamp(0, sources.length - 1)];
  }

  PlayEpisode? get _episode {
    final source = _source;
    if (source == null || source.episodes.isEmpty) return null;
    return source.episodes[widget.episodeIndex.clamp(
      0,
      source.episodes.length - 1,
    )];
  }

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  Future<void> _loadStatus() async {
    try {
      final results = await Future.wait<bool>([
        widget.api.isFavorite(widget.detail.item.id, mid: AppConfig.dramaMid),
        widget.api.isLiked(widget.detail.item.id, mid: AppConfig.dramaMid),
      ]);
      if (!mounted) return;
      setState(() {
        _favorite = results[0];
        _liked = results[1];
      });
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
        vodId: widget.detail.item.id,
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
        vodId: widget.detail.item.id,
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
    try {
      final comments = await widget.api.fetchComments(
        widget.detail.item.id,
        mid: AppConfig.dramaMid,
      );
      if (!mounted) return;
      final controller = TextEditingController();
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: const Color(0xFF1A1830),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
        builder: (ctx) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.viewInsetsOf(ctx).bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '评论 ${comments.total}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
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
                    : ListView.builder(
                        itemCount: comments.items.length,
                        itemBuilder: (_, i) {
                          final c = comments.items[i];
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              c.name,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                            subtitle: Text(
                              c.content,
                              style: const TextStyle(color: Colors.white),
                            ),
                          );
                        },
                      ),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        hintText: '说点什么...',
                        hintStyle: TextStyle(color: Colors.white54),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.send_rounded, color: Colors.white),
                    onPressed: () async {
                      final text = controller.text.trim();
                      if (text.isEmpty) return;
                      await widget.api.addComment(
                        widget.detail.item.id,
                        text,
                        mid: AppConfig.dramaMid,
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      );
      controller.dispose();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('加载评论失败：$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = widget.detail;
    final source = _source;
    final episode = _episode;
    final sources = detail.playSources;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: Colors.white,
                ),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              Expanded(
                child: Text(
                  detail.item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                icon: Icon(
                  _liked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: _liked ? Colors.redAccent : Colors.white,
                ),
                onPressed: _toggleLike,
              ),
              IconButton(
                icon: Icon(
                  _favorite ? Icons.star_rounded : Icons.star_border_rounded,
                  color: _favorite ? Colors.amber : Colors.white,
                ),
                onPressed: _toggleFavorite,
              ),
              IconButton(
                icon: const Icon(
                  Icons.chat_bubble_outline_rounded,
                  color: Colors.white,
                ),
                onPressed: _openComments,
              ),
            ],
          ),
        ),
        AspectRatio(
          aspectRatio: 16 / 9,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: const Color(0xFF1A1630),
              borderRadius: BorderRadius.circular(14),
            ),
            child: episode == null
                ? const Center(
                    child: Text(
                      '暂无可播放剧集',
                      style: TextStyle(color: Colors.white70),
                    ),
                  )
                : _DramaInlinePlayer(
                    key: ValueKey(
                      '${detail.item.id}-${source?.code}-${widget.episodeIndex}-${episode.url}',
                    ),
                    api: widget.api,
                    detail: detail,
                    source: source!,
                    episode: episode,
                    episodeIndex: widget.episodeIndex,
                    initialPositionSeconds: widget.initialPositionSeconds,
                  ),
          ),
        ),
        const SizedBox(height: 10),
        if (sources.length > 1)
          SizedBox(
            height: 40,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              scrollDirection: Axis.horizontal,
              itemBuilder: (_, i) {
                final selected = i == widget.sourceIndex;
                return ChoiceChip(
                  label: Text(sources[i].show),
                  selected: selected,
                  onSelected: (_) => widget.onSourceChanged(i),
                );
              },
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemCount: sources.length,
            ),
          ),
        Expanded(
          child: source == null || source.episodes.isEmpty
              ? const Center(
                  child: Text('暂无剧集', style: TextStyle(color: Colors.white70)),
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 5,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.8,
                  ),
                  itemCount: source.episodes.length,
                  itemBuilder: (_, i) {
                    final selected = i == widget.episodeIndex;
                    return InkWell(
                      onTap: () => widget.onEpisodeChanged(i),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: selected
                              ? GlassPalette.accent
                              : Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          source.episodes[i].name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _DramaInlinePlayer extends StatefulWidget {
  const _DramaInlinePlayer({
    super.key,
    required this.api,
    required this.detail,
    required this.source,
    required this.episode,
    required this.episodeIndex,
    required this.initialPositionSeconds,
  });

  final MobileApi api;
  final VideoDetail detail;
  final PlaySource source;
  final PlayEpisode episode;
  final int episodeIndex;
  final int initialPositionSeconds;

  @override
  State<_DramaInlinePlayer> createState() => _DramaInlinePlayerState();
}

class _DramaInlinePlayerState extends State<_DramaInlinePlayer> {
  VideoPlayerController? _controller;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final raw = widget.episode.url.trim();
      String resolved = raw;
      try {
        final sniffed = await widget.api.resolvePlayDetailed(
          raw,
          from: widget.source.code,
          mid: AppConfig.dramaMid,
          customParseUrl: widget.source.parseUrl,
          needsParse: widget.source.needsParse,
        );
        final url = sniffed.url.trim();
        if (url.isNotEmpty) resolved = url;
      } catch (_) {
        // 直连兜底
      }
      final uri = Uri.tryParse(resolved);
      if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
        throw Exception('播放地址无效');
      }
      final controller = VideoPlayerController.networkUrl(
        uri,
        httpHeaders: {
          if (widget.source.referer.isNotEmpty)
            'Referer': widget.source.referer,
          'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/124.0 Mobile Safari/537.36',
        },
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      controller.addListener(() {
        if (mounted) setState(() {});
      });
      setState(() {
        _controller = controller;
        _loading = false;
      });
      if (widget.initialPositionSeconds > 0) {
        await controller.seekTo(
          Duration(seconds: widget.initialPositionSeconds),
        );
      }
      await controller.play();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1A1630), Color(0xFF0D0D14), Color(0xFF141A2A)],
          ),
        ),
        child: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    }
    if (_error != null ||
        _controller == null ||
        !_controller!.value.isInitialized) {
      return DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1A1630), Color(0xFF0D0D14), Color(0xFF141A2A)],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: Colors.white70,
                size: 36,
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  _error ?? '播放失败',
                  style: const TextStyle(color: Colors.white70),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                ),
              ),
              const SizedBox(height: 8),
              TextButton(onPressed: _start, child: const Text('重试')),
            ],
          ),
        ),
      );
    }
    final c = _controller!;
    return GestureDetector(
      onTap: () {
        if (c.value.isPlaying) {
          c.pause();
        } else {
          c.play();
        }
        setState(() {});
      },
      child: Stack(
        alignment: Alignment.center,
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF1A1630),
                    Color(0xFF0D0D14),
                    Color(0xFF141A2A),
                  ],
                ),
              ),
            ),
          ),
          Center(
            child: AspectRatio(
              aspectRatio: c.value.aspectRatio == 0
                  ? 16 / 9
                  : c.value.aspectRatio,
              child: VideoPlayer(c),
            ),
          ),
          if (!c.value.isPlaying)
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.black45,
                borderRadius: BorderRadius.circular(26),
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 34,
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: VideoProgressIndicator(
              c,
              allowScrubbing: true,
              padding: const EdgeInsets.only(top: 8),
            ),
          ),
        ],
      ),
    );
  }
}

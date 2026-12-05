import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:share_plus/share_plus.dart';

import '../mobile/core/api/mobile_api.dart';
import '../mobile/core/models/content_models.dart';
import '../mobile/core/models/video.dart';
import '../mobile/core/session.dart';
import '../mobile/reference/page/models/mediakit_video_controller.dart';
import '../mobile/widgets/player_danmaku.dart';
import 'pc_play_resolver.dart';
import 'pc_theme.dart';
import 'pc_window_controls.dart';

class PcDetailPage extends StatefulWidget {
  const PcDetailPage({
    super.key,
    required this.vodId,
    this.autoPlay = false,
    this.drama = false,
  });

  final int vodId;
  final bool autoPlay;
  final bool drama;

  @override
  State<PcDetailPage> createState() => _PcDetailPageState();
}

class _PcDetailPageState extends State<PcDetailPage> {
  final _api = MobileApi.instance;
  late final PcPlayResolver _resolver = PcPlayResolver(_api);
  final MediaKitVideoController _player = MediaKitVideoController();
  late final VideoController _videoController = VideoController(_player.player);
  final TextEditingController _commentCtrl = TextEditingController();
  final TextEditingController _danmakuCtrl = TextEditingController();
  final GlobalKey<PlayerDanmakuState> _danmakuKey =
      GlobalKey<PlayerDanmakuState>();

  VideoDetail? _detail;
  bool _loading = true;
  String? _error;

  int _sourceIndex = 0;
  int _episodeIndex = 0;
  bool _resolving = false;
  bool _playerError = false;
  String? _playerErrorMessage;
  bool _playing = false;
  bool _buffering = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double _volume = 100;
  bool _danmakuEnabled = true;
  bool _fullscreen = false;

  bool _favorite = false;
  bool _favoriteBusy = false;
  List<CommentItem> _comments = const [];
  bool _commentsLoading = false;
  bool _commentSending = false;
  int _rightTab = 0; // 0 detail, 1 discussion

  StreamSubscription<bool>? _playingSub;
  StreamSubscription<bool>? _bufferingSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;
  StreamSubscription<bool>? _completedSub;

  PlaySource? get _source {
    final d = _detail;
    if (d == null || d.playSources.isEmpty) return null;
    return d.playSources[_sourceIndex.clamp(0, d.playSources.length - 1)];
  }

  PlayEpisode? get _episode {
    final s = _source;
    if (s == null || s.episodes.isEmpty) return null;
    return s.episodes[_episodeIndex.clamp(0, s.episodes.length - 1)];
  }

  @override
  void initState() {
    super.initState();
    _bindPlayer();
    _load();
  }

  void _bindPlayer() {
    final p = _player.player;
    _playingSub = p.stream.playing.listen((v) {
      if (mounted) setState(() => _playing = v);
    });
    _bufferingSub = p.stream.buffering.listen((v) {
      if (mounted) setState(() => _buffering = v);
    });
    _posSub = p.stream.position.listen((v) {
      if (mounted) setState(() => _position = v);
    });
    _durSub = p.stream.duration.listen((v) {
      if (mounted) setState(() => _duration = v);
    });
    _completedSub = p.stream.completed.listen((done) {
      if (done && mounted) _playNext();
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await _api.fetchDetail(widget.vodId);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
        _sourceIndex = 0;
        _episodeIndex = 0;
      });
      _loadFavorite();
      _loadComments();
      await _openCurrent(autoPlay: true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _openCurrent({bool autoPlay = true}) async {
    final source = _source;
    final ep = _episode;
    setState(() {
      _resolving = true;
      _playerError = false;
      _playerErrorMessage = null;
      _position = Duration.zero;
      _duration = Duration.zero;
    });
    if (source == null || ep == null) {
      setState(() {
        _resolving = false;
        _playerError = true;
        _playerErrorMessage = '没有可用的播放地址';
      });
      return;
    }
    try {
      final resolved = await _resolver.resolve(
        rawUrl: ep.url,
        playFromCode: source.code,
        sourceNeedsParse:
            source.needsParse ||
            ep.url.toLowerCase().contains('player-code-') ||
            ep.url.toLowerCase().startsWith('section:') ||
            ep.url.toLowerCase().startsWith('cycani_section:'),
        customParseUrl: source.parseUrl,
        referer: source.referer,
      );
      if (!mounted) return;
      final url = resolved.url.trim();
      if (url.isEmpty) {
        throw Exception('解析失败，没有可用的播放地址');
      }
      final uri = Uri.tryParse(url);
      if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
        throw Exception('播放地址无效或未解析成功');
      }
      await _player.open(
        url,
        headers: resolved.headers.isEmpty ? null : resolved.headers,
        play: autoPlay,
      );
      await _player.setVolume(_volume);
      if (!mounted) return;
      setState(() {
        _resolving = false;
        _playerError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _resolving = false;
        _playerError = true;
        _playerErrorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _loadFavorite() async {
    final user = Session.instance.user;
    if (user == null) {
      if (mounted) setState(() => _favorite = false);
      return;
    }
    try {
      final fav = await _api.isFavorite(widget.vodId);
      if (mounted) setState(() => _favorite = fav);
    } catch (_) {}
  }

  Future<void> _toggleFavorite() async {
    final user = Session.instance.user;
    if (user == null) {
      _toast('请先登录后再收藏');
      return;
    }
    if (_favoriteBusy) return;
    setState(() => _favoriteBusy = true);
    try {
      await _api.toggleFavorite(vodId: widget.vodId, favorite: !_favorite);
      if (mounted) setState(() => _favorite = !_favorite);
    } catch (e) {
      _toast('$e');
    } finally {
      if (mounted) setState(() => _favoriteBusy = false);
    }
  }

  Future<void> _loadComments() async {
    setState(() => _commentsLoading = true);
    try {
      final page = await _api.fetchComments(widget.vodId, page: 1, limit: 30);
      if (!mounted) return;
      setState(() {
        _comments = page.items;
        _commentsLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _commentsLoading = false);
    }
  }

  Future<void> _sendComment() async {
    final user = Session.instance.user;
    if (user == null) {
      _toast('请先登录后再评论');
      return;
    }
    final text = _commentCtrl.text.trim();
    if (text.isEmpty || _commentSending) return;
    setState(() => _commentSending = true);
    try {
      await _api.addComment(widget.vodId, text);
      _commentCtrl.clear();
      await _loadComments();
    } catch (e) {
      _toast('$e');
    } finally {
      if (mounted) setState(() => _commentSending = false);
    }
  }

  Future<void> _sendDanmaku() async {
    final text = _danmakuCtrl.text.trim();
    if (text.isEmpty) return;
    _danmakuCtrl.clear();
    await _danmakuKey.currentState?.sendLocal(text);
  }

  void _playNext() {
    final s = _source;
    if (s == null) return;
    if (_episodeIndex + 1 >= s.episodes.length) return;
    setState(() => _episodeIndex += 1);
    _openCurrent(autoPlay: true);
  }

  void _selectSource(int index) {
    if (index == _sourceIndex) return;
    setState(() {
      _sourceIndex = index;
      _episodeIndex = 0;
    });
    _openCurrent(autoPlay: true);
  }

  void _selectEpisode(int index) {
    if (index == _episodeIndex) return;
    setState(() => _episodeIndex = index);
    _openCurrent(autoPlay: true);
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String _fmt(Duration d) {
    final total = d.inSeconds;
    if (total <= 0) return '00:00';
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _playingSub?.cancel();
    _bufferingSub?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _completedSub?.cancel();
    _player.dispose();
    _commentCtrl.dispose();
    _danmakuCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final body = _loading
        ? const Center(child: CircularProgressIndicator())
        : (_error != null || _detail == null)
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _error ?? '加载失败',
                  style: const TextStyle(color: PcColors.textSoft),
                ),
                const SizedBox(height: 12),
                FilledButton(onPressed: _load, child: const Text('重试')),
              ],
            ),
          )
        : _buildContent(_detail!);

    if (_fullscreen && _detail != null) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(child: _buildVideoSurface(showBack: true)),
              _buildControlBar(compact: false),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: PcColors.bg,
      body: Column(
        children: [
          _buildTopBar(),
          Expanded(child: body),
        ],
      ),
    );
  }

  Widget _buildTopBar() {
    final title = _detail?.item.name ?? '视频详情';
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: PcColors.surface,
        border: Border(bottom: BorderSide(color: PcColors.line)),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_rounded, color: PcColors.text),
            tooltip: '返回',
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: PcColors.text,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          IconButton(
            onPressed: _toggleFavorite,
            icon: Icon(
              _favorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              color: _favorite ? Colors.redAccent : PcColors.textSoft,
            ),
            tooltip: _favorite ? '取消收藏' : '收藏',
          ),
          IconButton(
            onPressed: () {
              final name = _detail?.item.name ?? '';
              if (name.isNotEmpty) Share.share('我在宏曦影视看《$name》');
            },
            icon: const Icon(Icons.share_outlined, color: PcColors.textSoft),
            tooltip: '分享',
          ),
          const SizedBox(width: 8),
          const PcWindowControls(),
        ],
      ),
    );
  }

  Widget _buildContent(VideoDetail detail) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 2, child: _buildLeftPlayer()),
          const SizedBox(width: 16),
          Expanded(flex: 1, child: _buildRightPanel(detail)),
        ],
      ),
    );
  }

  Widget _buildLeftPlayer() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PcColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(height: 28, color: Colors.black), // 顶部黑色留白
          Expanded(child: _buildVideoSurface()),
          _buildControlBar(compact: false),
        ],
      ),
    );
  }

  Widget _buildVideoSurface({bool showBack = false}) {
    return Container(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _player.playOrPause,
            onDoubleTap: () => setState(() => _fullscreen = !_fullscreen),
            child: Video(
              controller: _videoController,
              controls: NoVideoControls,
              fill: Colors.black,
            ),
          ),
          if (_danmakuEnabled)
            Positioned.fill(
              child: IgnorePointer(
                child: PlayerDanmaku(
                  key: _danmakuKey,
                  vodId: widget.vodId,
                  episodeIndex: _episodeIndex,
                  position: _position,
                  isPlaying: _playing,
                  enabled: _danmakuEnabled,
                ),
              ),
            ),
          if (_resolving || _buffering)
            const Center(child: CircularProgressIndicator(color: Colors.white)),
          if (_playerError)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: Colors.redAccent,
                      size: 42,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _playerErrorMessage ?? '播放失败',
                      style: const TextStyle(color: Colors.white),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => _openCurrent(autoPlay: true),
                      child: const Text('重试'),
                    ),
                  ],
                ),
              ),
            ),
          if (showBack)
            Positioned(
              top: 12,
              left: 12,
              child: IconButton(
                onPressed: () => setState(() => _fullscreen = false),
                icon: const Icon(
                  Icons.fullscreen_exit_rounded,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildControlBar({required bool compact}) {
    final maxMs = (_duration.inMilliseconds <= 0 ? 1 : _duration.inMilliseconds)
        .toDouble();
    final value = _position.inMilliseconds
        .toDouble()
        .clamp(0, maxMs)
        .toDouble();
    return Container(
      color: const Color(0xFF111318),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: _player.playOrPause,
                icon: Icon(
                  _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: Colors.white,
                ),
              ),
              Text(
                _fmt(_position),
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              Expanded(
                child: Slider(
                  value: value,
                  max: maxMs,
                  onChanged: (v) =>
                      _player.seekTo(Duration(milliseconds: v.toInt())),
                ),
              ),
              Text(
                _fmt(_duration),
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.volume_up_rounded,
                color: Colors.white70,
                size: 20,
              ),
              SizedBox(
                width: 110,
                child: Slider(
                  value: _volume.clamp(0, 100).toDouble(),
                  min: 0,
                  max: 100,
                  onChanged: (v) {
                    setState(() => _volume = v);
                    _player.setVolume(v);
                  },
                ),
              ),
              IconButton(
                tooltip: _fullscreen ? '退出全屏' : '全屏',
                onPressed: () => setState(() => _fullscreen = !_fullscreen),
                icon: Icon(
                  _fullscreen
                      ? Icons.fullscreen_exit_rounded
                      : Icons.fullscreen_rounded,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              IconButton(
                tooltip: _danmakuEnabled ? '关闭弹幕' : '开启弹幕',
                onPressed: () =>
                    setState(() => _danmakuEnabled = !_danmakuEnabled),
                icon: Icon(
                  _danmakuEnabled
                      ? Icons.subtitles_rounded
                      : Icons.subtitles_off_rounded,
                  color: _danmakuEnabled ? PcColors.accent : Colors.white54,
                ),
              ),
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: TextField(
                    controller: _danmakuCtrl,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: '发送弹幕...',
                      hintStyle: const TextStyle(
                        color: Colors.white38,
                        fontSize: 13,
                      ),
                      filled: true,
                      fillColor: const Color(0xFF1A1D24),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 0,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onSubmitted: (_) => _sendDanmaku(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _sendDanmaku, child: const Text('发送')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRightPanel(VideoDetail detail) {
    final item = detail.item;
    final cover = item.pic;
    final typeName = (detail.raw['type_name'] ?? '').toString();
    final intro = detail.blurb.isNotEmpty ? detail.blurb : detail.content;
    final source = _source;
    final ep = _episode;
    final total = source?.episodes.length ?? 0;
    final updateText = item.remarks.isNotEmpty
        ? item.remarks
        : (total > 0 ? '更新至$total集' : '');

    return Container(
      decoration: BoxDecoration(
        color: PcColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PcColors.line),
      ),
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 96,
                  height: 136,
                  child: cover.isNotEmpty
                      ? Image.network(
                          _api.imageUrl(cover),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _coverFallback(),
                        )
                      : _coverFallback(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: PcColors.text,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if ((detail.year.isNotEmpty ? detail.year : item.year)
                            .isNotEmpty)
                          _tag(
                            detail.year.isNotEmpty ? detail.year : item.year,
                          ),
                        if ((detail.area.isNotEmpty ? detail.area : item.area)
                            .isNotEmpty)
                          _tag(
                            detail.area.isNotEmpty ? detail.area : item.area,
                          ),
                        if (typeName.isNotEmpty) _tag(typeName),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      updateText,
                      style: const TextStyle(
                        color: PcColors.textSoft,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            intro.isNotEmpty ? intro : '暂无简介',
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: PcColors.textSoft,
              fontSize: 13,
              height: 1.6,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: PcColors.surfaceHover,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              ep != null
                  ? '当前播放：${ep.name} · ${source?.show ?? ""}'
                  : '当前播放：暂无',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: PcColors.accent,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _tabBtn('详情', 0),
              const SizedBox(width: 8),
              _tabBtn('讨论', 1),
            ],
          ),
          const SizedBox(height: 12),
          if (_rightTab == 0)
            _buildEpisodePanel(detail)
          else
            _buildDiscussionPanel(),
        ],
      ),
    );
  }

  Widget _coverFallback() {
    return Container(
      color: PcColors.surfaceHover,
      alignment: Alignment.center,
      child: const Icon(
        Icons.movie_rounded,
        color: PcColors.textSoft,
        size: 28,
      ),
    );
  }

  Widget _tabBtn(String label, int index) {
    final selected = _rightTab == index;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _rightTab = index),
    );
  }

  Widget _buildEpisodePanel(VideoDetail detail) {
    final sources = detail.playSources;
    final source = _source;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              '选集',
              style: TextStyle(
                color: PcColors.text,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            Text(
              source == null ? '' : '更新至${source.episodes.length}集',
              style: const TextStyle(color: PcColors.textSoft, fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (sources.isEmpty)
          const Text('暂无播放源', style: TextStyle(color: PcColors.textSoft))
        else ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (int i = 0; i < sources.length; i++)
                ChoiceChip(
                  label: Text(
                    sources[i].show.isEmpty ? '播放源${i + 1}' : sources[i].show,
                  ),
                  selected: i == _sourceIndex,
                  onSelected: (_) => _selectSource(i),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (source == null || source.episodes.isEmpty)
            const Text('暂无剧集', style: TextStyle(color: PcColors.textSoft))
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (int i = 0; i < source.episodes.length; i++)
                  ChoiceChip(
                    label: Text(
                      source.episodes[i].name.isEmpty
                          ? '第${i + 1}集'
                          : source.episodes[i].name,
                    ),
                    selected: i == _episodeIndex,
                    onSelected: (_) => _selectEpisode(i),
                  ),
              ],
            ),
        ],
      ],
    );
  }

  Widget _buildDiscussionPanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 40,
                child: TextField(
                  controller: _commentCtrl,
                  style: const TextStyle(color: PcColors.text, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: '说点什么...',
                    hintStyle: const TextStyle(color: PcColors.textSoft),
                    filled: true,
                    fillColor: PcColors.surfaceHover,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: PcColors.line),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: PcColors.line),
                    ),
                  ),
                  onSubmitted: (_) => _sendComment(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _commentSending ? null : _sendComment,
              child: _commentSending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('发送'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_commentsLoading)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_comments.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text('还没有评论', style: TextStyle(color: PcColors.textSoft)),
          )
        else
          ..._comments.map(
            (c) => Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: PcColors.line)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        c.name.isNotEmpty ? c.name : '用户',
                        style: const TextStyle(
                          color: PcColors.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        c.time > 0
                            ? DateTime.fromMillisecondsSinceEpoch(c.time * 1000)
                                  .toString()
                                  .substring(0, 16)
                            : '',
                        style: const TextStyle(
                          color: PcColors.textSoft,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    c.content,
                    style: const TextStyle(
                      color: PcColors.textSoft,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _tag(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: PcColors.surfaceHover,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: PcColors.line),
      ),
      child: Text(
        text,
        style: const TextStyle(color: PcColors.textSoft, fontSize: 12),
      ),
    );
  }
}

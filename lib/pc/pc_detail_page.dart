import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:share_plus/share_plus.dart';

import '../mobile/core/api/mobile_api.dart';
import '../mobile/core/models/content_models.dart';
import '../mobile/core/models/video.dart';
import '../mobile/core/session.dart';
import '../mobile/reference/page/models/mediakit_video_controller.dart';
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
  final MediaKitVideoController _player = MediaKitVideoController();
  late final VideoController _videoController =
      VideoController(_player.player);
  final TextEditingController _commentCtrl = TextEditingController();
  final FocusNode _keyboardFocus = FocusNode();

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

  bool _favorite = false;
  bool _favoriteBusy = false;
  List<CommentItem> _comments = const [];
  bool _commentsLoading = false;
  bool _commentSending = false;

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
      final raw = ep.url;
      final lower = raw.toLowerCase();
      final needsParse = source.needsParse ||
          lower.contains('player-code-') ||
          lower.startsWith('section:') ||
          lower.startsWith('cycani_section:');
      final url = await _api.resolvePlayUrl(
        raw,
        customParseUrl: source.needsParse ? source.parseUrl : null,
        needsParse: needsParse,
      );
      if (!mounted) return;
      if (url == null || url.trim().isEmpty) {
        throw Exception('解析失败，没有可用的播放地址');
      }
      final uri = Uri.tryParse(url.trim());
      if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
        throw Exception('播放地址无效或未解析成功');
      }
      final headers = <String, String>{
        if (source.referer.isNotEmpty) 'Referer': source.referer,
      };
      await _player.open(
        url.trim(),
        headers: headers.isEmpty ? null : headers,
        play: autoPlay,
      );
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

  void _playNext() {
    final s = _source;
    if (s == null) return;
    if (_episodeIndex + 1 >= s.episodes.length) return;
    setState(() => _episodeIndex += 1);
    _openCurrent(autoPlay: true);
  }

  void _playPrev() {
    if (_episodeIndex <= 0) return;
    setState(() => _episodeIndex -= 1);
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
    _keyboardFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PcColors.bg,
      body: Column(
        children: [
          _buildTopBar(),
          Expanded(child: _buildBody()),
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
              _favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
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
  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null || _detail == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error ?? '加载失败', style: const TextStyle(color: PcColors.textSoft)),
            const SizedBox(height: 12),
            FilledButton(onPressed: _load, child: const Text('重试')),
          ],
        ),
      );
    }
    final detail = _detail!;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 7,
            child: _buildPlayer(detail),
          ),
          const SizedBox(width: 16),
          Expanded(
            flex: 4,
            child: ListView(
              children: [
                _buildInfoPanel(detail),
                const SizedBox(height: 14),
                _buildEpisodeSection(detail),
                const SizedBox(height: 14),
                _buildCommentSection(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayer(VideoDetail detail) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PcColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Expanded(
            child: Container(
              color: Colors.black,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _player.playOrPause,
                    child: Video(
                      controller: _videoController,
                      controls: NoVideoControls,
                      fill: Colors.black,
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
                            const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 42),
                            const SizedBox(height: 12),
                            Text(
                              _playerErrorMessage ?? '播放失败',
                              style: const TextStyle(color: Colors.white),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            FilledButton(onPressed: () => _openCurrent(autoPlay: true), child: const Text('重试')),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Container(
            color: const Color(0xFF111318),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: _player.playOrPause,
                      icon: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white),
                    ),
                    IconButton(
                      onPressed: _episodeIndex > 0 ? _playPrev : null,
                      icon: const Icon(Icons.skip_previous_rounded, color: Colors.white70),
                    ),
                    IconButton(
                      onPressed: (_source != null && _episodeIndex + 1 < (_source!.episodes.length)) ? _playNext : null,
                      icon: const Icon(Icons.skip_next_rounded, color: Colors.white70),
                    ),
                    const SizedBox(width: 8),
                    Text(_fmt(_position), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    Expanded(
                      child: Slider(
                        value: _position.inMilliseconds.toDouble().clamp(
                          0,
                          (_duration.inMilliseconds <= 0 ? 1 : _duration.inMilliseconds).toDouble(),
                        ),
                        max: (_duration.inMilliseconds <= 0 ? 1 : _duration.inMilliseconds).toDouble(),
                        onChanged: (v) => _player.seekTo(Duration(milliseconds: v.toInt())),
                      ),
                    ),
                    Text(_fmt(_duration), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _episode?.name ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
  Widget _buildEpisodeSection(VideoDetail detail) {
    final sources = detail.playSources;
    final source = _source;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PcColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PcColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('选集', style: TextStyle(color: PcColors.text, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          if (sources.isEmpty)
            const Text('暂无播放源', style: TextStyle(color: PcColors.textSoft))
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (int i = 0; i < sources.length; i++)
                  ChoiceChip(
                    label: Text(sources[i].show.isEmpty ? '线路${i + 1}' : sources[i].show),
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
                      label: Text(source.episodes[i].name.isEmpty ? '第${i + 1}集' : source.episodes[i].name),
                      selected: i == _episodeIndex,
                      onSelected: (_) => _selectEpisode(i),
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildInfoPanel(VideoDetail detail) {
    final item = detail.item;
    final cover = item.pic;
    final typeName = (detail.raw['type_name'] ?? '').toString();
    final intro = detail.blurb.isNotEmpty ? detail.blurb : detail.content;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PcColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PcColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (cover.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 96,
                    height: 136,
                    child: Image.network(
                      _api.imageUrl(cover),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        color: PcColors.surfaceHover,
                        alignment: Alignment.center,
                        child: const Icon(Icons.movie_rounded, color: PcColors.textSoft, size: 28),
                      ),
                    ),
                  ),
                ),
              if (cover.isNotEmpty) const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: PcColors.text, fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _tag(item.remarks.isNotEmpty ? item.remarks : (item.year.isNotEmpty ? item.year : 'HD')),
                        if ((detail.area.isNotEmpty ? detail.area : item.area).isNotEmpty)
                          _tag(detail.area.isNotEmpty ? detail.area : item.area),
                        if (typeName.isNotEmpty) _tag(typeName),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _meta('导演', detail.director),
          _meta('主演', detail.actor),
          _meta('年份', detail.year.isNotEmpty ? detail.year : item.year),
          _meta('语言', detail.lang.isNotEmpty ? detail.lang : item.lang),
          _meta('简介', intro),
        ],
      ),
    );
  }

  Widget _meta(String label, String value) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(color: PcColors.textSoft, fontSize: 13, height: 1.6),
          children: [
            TextSpan(text: '$label：', style: const TextStyle(color: PcColors.text, fontWeight: FontWeight.w600)),
            TextSpan(text: value),
          ],
        ),
      ),
    );
  }

  Widget _tag(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: PcColors.surfaceHover,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: PcColors.line),
      ),
      child: Text(text, style: const TextStyle(color: PcColors.textSoft, fontSize: 12)),
    );
  }

  Widget _buildCommentSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PcColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PcColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('评论', style: TextStyle(color: PcColors.text, fontSize: 16, fontWeight: FontWeight.w700)),
              const Spacer(),
              Text('${_comments.length}', style: const TextStyle(color: PcColors.textSoft)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _commentCtrl,
                  style: const TextStyle(color: PcColors.text),
                  decoration: InputDecoration(
                    hintText: '说点什么...',
                    hintStyle: const TextStyle(color: PcColors.textSoft),
                    filled: true,
                    fillColor: PcColors.surfaceHover,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: PcColors.line)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: PcColors.line)),
                  ),
                  onSubmitted: (_) => _sendComment(),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: _commentSending ? null : _sendComment,
                child: _commentSending
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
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
            ..._comments.map((c) => Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: PcColors.line))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(c.name.isNotEmpty ? c.name : '用户', style: const TextStyle(color: PcColors.text, fontWeight: FontWeight.w600)),
                          const SizedBox(width: 8),
                          Text(
                            c.time > 0
                                ? DateTime.fromMillisecondsSinceEpoch(c.time * 1000).toString().substring(0, 16)
                                : '',
                            style: const TextStyle(color: PcColors.textSoft, fontSize: 12),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(c.content, style: const TextStyle(color: PcColors.textSoft, height: 1.5)),
                    ],
                  ),
                )),
        ],
      ),
    );
  }
}

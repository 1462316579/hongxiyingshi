import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:window_manager/legacy.dart';

import '../mobile/core/api/mobile_api.dart';
import '../mobile/core/models/content_models.dart';
import '../mobile/core/models/video.dart';
import '../mobile/core/session.dart';
import '../mobile/reference/page/models/mediakit_video_controller.dart';
import '../mobile/widgets/player_danmaku.dart';
import 'pc_play_resolver.dart';
import 'pc_theme.dart';
import 'pc_window_controls.dart';
import 'pc_login_dialog.dart';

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
  final TextEditingController _commentCtrl = TextEditingController();
  final TextEditingController _danmakuCtrl = TextEditingController();
  final GlobalKey<PlayerDanmakuState> _danmakuKey =
      GlobalKey<PlayerDanmakuState>();
  final FocusNode _playerFocusNode = FocusNode(debugLabel: 'pc_detail_player');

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
  double _speed = 1.0;
  bool _danmakuEnabled = true;
  bool _fullscreen = false;

  bool _favorite = false;
  bool _favoriteBusy = false;
  List<CommentItem> _comments = const [];
  bool _commentsLoading = false;
  bool _commentSending = false;
  int _rightTab = 0; // 0 detail, 1 discussion, 2 reviews

  // Reviews (影评)
  List<Map<String, dynamic>> _reviews = const [];
  bool _reviewsLoading = false;
  bool _reviewSending = false;
  double _reviewAvg = 0;
  int _reviewCount = 0;
  Map<int, int> _reviewDist = const {5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
  int _myReviewScore = 0;
  final TextEditingController _reviewCtrl = TextEditingController();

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
      _loadReviews();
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
        // 按后端播放器解析状态对接：开启用解析接口，关闭直连。
        sourceNeedsParse: source.needsParse,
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
      // 同步播放历史（PC/移动端共用后端记录）
      unawaited(
        _api
            .addHistory(
              vodId: widget.vodId,
              mid: 1,
              episodeIndex: _episodeIndex,
              playSource: source.code,
            )
            .catchError((_) {}),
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

  Future<void> _loadReviews() async {
    setState(() => _reviewsLoading = true);
    try {
      final detail = await _api.fetchScoreDetails(widget.vodId);
      final page = await _api.fetchReviews(widget.vodId, page: 1, limit: 30);
      if (!mounted) return;
      final dist = <int, int>{5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
      final rawDist = detail['distribution'];
      if (rawDist is List) {
        for (final item in rawDist) {
          if (item is! Map) continue;
          final star = int.tryParse(item['star']?.toString() ?? '') ?? 0;
          final count = int.tryParse(item['count']?.toString() ?? '') ?? 0;
          if (dist.containsKey(star)) dist[star] = count;
        }
      }
      var count = int.tryParse(detail['score_num']?.toString() ?? '') ?? 0;
      final distSum = dist.values.fold<int>(0, (a, b) => a + b);
      var avg =
          double.tryParse(
            (detail['score'] ?? detail['vod_score'] ?? '0').toString(),
          ) ??
          0.0;
      if (distSum <= 0) {
        count = 0;
        avg = 0.0;
      } else if (count <= 0) {
        count = distSum;
      }
      setState(() {
        _reviewDist = dist;
        _reviewCount = count;
        _reviewAvg = avg;
        _reviews = page.items;
        _reviewsLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _reviewsLoading = false);
    }
  }

  Future<void> _submitReview() async {
    final user = Session.instance.user;
    if (user == null) {
      _toast('请先登录后再评分/写影评');
      return;
    }
    if (_myReviewScore <= 0 && _reviewCtrl.text.trim().isEmpty) {
      _toast('请选择评分或填写影评内容');
      return;
    }
    if (_reviewSending) return;
    setState(() => _reviewSending = true);
    try {
      await _api.submitScore(
        vodId: widget.vodId,
        score: _myReviewScore > 0 ? _myReviewScore.toDouble() : 8.0,
        content: _reviewCtrl.text.trim(),
      );
      _reviewCtrl.clear();
      _myReviewScore = 0;
      await _loadReviews();
      _toast('提交成功');
    } catch (e) {
      _toast('$e');
    } finally {
      if (mounted) setState(() => _reviewSending = false);
    }
  }

  Future<void> _likeReview(Map<String, dynamic> item, int index) async {
    final reviewId = int.tryParse(item['review_id']?.toString() ?? '') ?? 0;
    if (reviewId <= 0 || item['liked'] == true) return;
    if (Session.instance.user == null) {
      _toast('请先登录');
      return;
    }
    try {
      await _api.likeReview(reviewId: reviewId, like: true);
      if (!mounted) return;
      final updated = Map<String, dynamic>.from(item);
      updated['liked'] = true;
      updated['up_count'] =
          (int.tryParse(updated['up_count']?.toString() ?? '') ?? 0) + 1;
      final list = List<Map<String, dynamic>>.from(_reviews);
      list[index] = updated;
      setState(() => _reviews = list);
    } catch (e) {
      _toast('$e');
    }
  }

  Future<void> _reportReview(Map<String, dynamic> item, int index) async {
    final reviewId = int.tryParse(item['review_id']?.toString() ?? '') ?? 0;
    if (reviewId <= 0 || item['reported'] == true) return;
    if (Session.instance.user == null) {
      _toast('请先登录');
      return;
    }
    try {
      await _api.reportReview(reviewId);
      if (!mounted) return;
      final updated = Map<String, dynamic>.from(item);
      updated['reported'] = true;
      final list = List<Map<String, dynamic>>.from(_reviews);
      list[index] = updated;
      setState(() => _reviews = list);
      _toast('已举报');
    } catch (e) {
      _toast('$e');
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

  Future<void> _setFullscreen(bool value) async {
    if (_fullscreen == value &&
        !(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      return;
    }
    if (mounted) setState(() => _fullscreen = value);
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      try {
        await windowManager.setFullScreen(value);
      } catch (_) {}
    }
  }

  Future<void> _toggleFullscreen() => _setFullscreen(!_fullscreen);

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
    _reviewCtrl.dispose();
    _playerFocusNode.dispose();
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
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: _playerFocusNode.requestFocus,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _buildVideoSurface(),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _buildControlBar(compact: false),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (!_loading && _error == null && _detail != null) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            Positioned.fill(child: body),
            Positioned(
              top: 8,
              left: 8,
              child: _CircleOverlayButton(
                icon: Icons.arrow_back_rounded,
                tooltip: '返回',
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _CircleOverlayButton(
                    icon: Session.instance.isLoggedIn
                        ? Icons.account_circle_rounded
                        : Icons.person_outline_rounded,
                    tooltip: Session.instance.isLoggedIn ? '账号' : '登录',
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (_) => const PcAccountDialog(),
                      );
                    },
                  ),
                  const SizedBox(width: 8),
                  const PcWindowControls(),
                ],
              ),
            ),
          ],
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
              if (name.isNotEmpty) Share.share('我在世界羽联看《$name》');
            },
            icon: const Icon(Icons.share_outlined, color: PcColors.textSoft),
            tooltip: '分享',
          ),
          IconButton(
            onPressed: () {
              showDialog(
                context: context,
                builder: (_) => const PcAccountDialog(),
              );
            },
            icon: Icon(
              Session.instance.isLoggedIn
                  ? Icons.account_circle_rounded
                  : Icons.person_outline_rounded,
              color: Session.instance.isLoggedIn
                  ? PcColors.accent
                  : PcColors.textSoft,
            ),
            tooltip: Session.instance.isLoggedIn ? '账号' : '登录',
          ),
          const SizedBox(width: 8),
          const PcWindowControls(),
        ],
      ),
    );
  }

  Widget _buildContent(VideoDetail detail) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(flex: 173, child: _buildLeftPlayer()),
        Expanded(flex: 100, child: _buildRightPanel(detail)),
      ],
    );
  }

  Widget _buildLeftPlayer() {
    return Container(
      color: Colors.black,
      child: Column(
        children: [
          Container(height: 28, color: Colors.black), // 顶部黑色留白
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                _buildVideoSurface(),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _buildControlBar(compact: false),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  KeyEventResult _handlePlayerKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final primary = FocusManager.instance.primaryFocus;
    final primaryWidget = primary?.context?.widget;
    if (primaryWidget is EditableText) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.space) {
      if (event is! KeyDownEvent) return KeyEventResult.handled;
      _player.playOrPause();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      final target = _position - const Duration(seconds: 10);
      _player.seekTo(target < Duration.zero ? Duration.zero : target);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      final max = _duration;
      final target = _position + const Duration(seconds: 10);
      _player.seekTo(target > max ? max : target);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      final v = (_volume + 5).clamp(0.0, 100.0);
      _player.setVolume(v);
      setState(() => _volume = v);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      final v = (_volume - 5).clamp(0.0, 100.0);
      _player.setVolume(v);
      setState(() => _volume = v);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyF || key == LogicalKeyboardKey.enter) {
      _toggleFullscreen();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape && _fullscreen) {
      _toggleFullscreen();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _buildVideoSurface() {
    return Focus(
      focusNode: _playerFocusNode,
      autofocus: false,
      onKeyEvent: _handlePlayerKey,
      child: Container(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                _playerFocusNode.requestFocus();
                _player.playOrPause();
              },
              onDoubleTap: _toggleFullscreen,
              child: _player.buildView(fit: BoxFit.contain),
            ),
            if (_danmakuEnabled)
              PlayerDanmaku(
                key: _danmakuKey,
                vodId: widget.vodId,
                episodeIndex: _episodeIndex,
                position: _position,
                isPlaying: _playing,
                enabled: _danmakuEnabled,
              ),
            if (_resolving || _buffering)
              Center(
                child: Image.asset(
                  'assets/image/loading.gif',
                  width: 96,
                  height: 96,
                  fit: BoxFit.contain,
                ),
              ),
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
          ],
        ),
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
    final speedLabel = _speed == _speed.roundToDouble()
        ? '${_speed.toStringAsFixed(1)}x'
        : '${_speed}x';
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.black.withValues(alpha: 0.55),
            Colors.black.withValues(alpha: 0.85),
          ],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () {
                  _playerFocusNode.requestFocus();
                  _player.playOrPause();
                },
                icon: Icon(
                  _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 28,
                ),
                splashRadius: 20,
                tooltip: _playing ? '暂停' : '播放',
              ),
              const SizedBox(width: 8),
              Text(
                '${_fmt(_position)} / ${_fmt(_duration)}',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 14,
                    ),
                    activeTrackColor: Colors.white,
                    inactiveTrackColor: Colors.white24,
                    thumbColor: Colors.white,
                    overlayColor: Colors.white24,
                  ),
                  child: Slider(
                    value: value,
                    max: maxMs,
                    onChanged: (v) =>
                        _player.seekTo(Duration(milliseconds: v.toInt())),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              _VolumeHoverControl(
                volume: _volume,
                onChanged: (v) {
                  setState(() => _volume = v);
                  _player.setVolume(v);
                },
              ),
              const SizedBox(width: 16),
              IconButton(
                tooltip: _danmakuEnabled ? '关闭弹幕' : '开启弹幕',
                onPressed: () {
                  _playerFocusNode.requestFocus();
                  setState(() => _danmakuEnabled = !_danmakuEnabled);
                },
                icon: Icon(
                  _danmakuEnabled
                      ? Icons.subtitles_outlined
                      : Icons.subtitles_off_outlined,
                  color: _danmakuEnabled ? Colors.white : Colors.white54,
                  size: 22,
                ),
                splashRadius: 18,
              ),
              const SizedBox(width: 8),
              _SpeedButton(
                speed: _speed,
                label: speedLabel,
                onSelected: (v) async {
                  setState(() => _speed = v);
                  await _player.setPlaybackSpeed(v);
                  _playerFocusNode.requestFocus();
                },
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: _fullscreen ? '退出全屏' : '全屏',
                onPressed: () {
                  _playerFocusNode.requestFocus();
                  _toggleFullscreen();
                },
                icon: Icon(
                  _fullscreen
                      ? Icons.fullscreen_exit_rounded
                      : Icons.fullscreen_rounded,
                  color: Colors.white,
                  size: 26,
                ),
                splashRadius: 20,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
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
                      fillColor: Colors.white.withValues(alpha: 0.10),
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
    final ep = _episode;
    final metadata = [
      detail.year.isNotEmpty ? detail.year : item.year,
      typeName,
      detail.lang.isNotEmpty ? detail.lang : item.lang,
      detail.area.isNotEmpty ? detail.area : item.area,
    ].where((value) => value.trim().isNotEmpty).join(' · ');
    final credits = [
      detail.actor,
      detail.director,
    ].where((value) => value.trim().isNotEmpty).join(' · ');

    return Container(
      color: Colors.black,
      child: Column(
        children: [
          const SizedBox(
            height: 48,
            child: PcDragRegion(child: SizedBox.expand()),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 62,
                      height: 92,
                      child: cover.isNotEmpty
                          ? Image.network(
                              _api.imageUrl(cover),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => _coverFallback(),
                            )
                          : _coverFallback(),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 92,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 3),
                            Text(
                              item.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 7),
                            if (metadata.isNotEmpty)
                              Text(
                                metadata,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0x99FFFFFF),
                                  fontSize: 11,
                                  height: 1.35,
                                ),
                              ),
                            if (credits.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                credits,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0x99FFFFFF),
                                  fontSize: 11,
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                const Text(
                  '简介',
                  style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 12),
                ),
                const SizedBox(height: 4),
                Text(
                  intro.isNotEmpty ? intro : '暂无简介',
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xB3FFFFFF),
                    fontSize: 11.5,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  height: 28,
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  decoration: BoxDecoration(
                    color: const Color(0xFF242222),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 22,
                        height: 20,
                        decoration: BoxDecoration(
                          color: const Color(0xFF684226),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          size: 14,
                          color: Color(0xFFFFAD42),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          ep != null
                              ? '正在播放：${item.name} ${ep.name}'
                              : '正在播放：${item.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xE6FFFFFF),
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _tabBtn('详情', 0),
                    const SizedBox(width: 7),
                    _tabBtn('讨论', 1),
                    const SizedBox(width: 7),
                    _tabBtn('影评', 2),
                  ],
                ),
                const SizedBox(height: 8),
                if (_rightTab == 0)
                  _buildEpisodePanel(detail)
                else if (_rightTab == 1)
                  _buildDiscussionPanel()
                else
                  _buildReviewPanel(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _coverFallback() {
    return Container(
      color: const Color(0xFF151918),
      alignment: Alignment.center,
      child: const Icon(Icons.movie_rounded, color: Colors.white38, size: 25),
    );
  }

  Widget _tabBtn(String label, int index) {
    final selected = _rightTab == index;
    return GestureDetector(
      onTap: () => setState(() => _rightTab = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFF2E3B5) : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.black87 : Colors.white,
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }

  Widget _buildEpisodePanel(VideoDetail detail) {
    final sources = detail.playSources;
    final source = _source;
    final total = source?.episodes.length ?? 0;
    final updateText = detail.item.remarks.isNotEmpty
        ? detail.item.remarks
        : (total > 0 ? '更新至$total集' : '暂无剧集');

    if (sources.isEmpty) {
      return const Text('暂无播放源', style: TextStyle(color: Colors.white54));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 24,
          child: Row(
            children: [
              const Text(
                '选集',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$updateText · 此源共$total条数据',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0x80FFFFFF),
                    fontSize: 10.5,
                  ),
                ),
              ),
              PopupMenuButton<int>(
                tooltip: '切换播放源',
                padding: EdgeInsets.zero,
                color: const Color(0xFF151918),
                onSelected: _selectSource,
                itemBuilder: (_) => [
                  for (int i = 0; i < sources.length; i++)
                    PopupMenuItem<int>(
                      value: i,
                      child: Text(
                        sources[i].show.isEmpty
                            ? '播放源${i + 1}'
                            : sources[i].show,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    ),
                ],
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.play_circle_filled_rounded,
                      size: 17,
                      color: Color(0xFF82D5A4),
                    ),
                    const SizedBox(width: 3),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 76),
                      child: Text(
                        source?.show ?? '播放源',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xCCFFFFFF),
                          fontSize: 10.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        if (source == null || source.episodes.isEmpty)
          const Text('暂无剧集', style: TextStyle(color: Colors.white54))
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: source.episodes.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 8,
              crossAxisSpacing: 6,
              mainAxisSpacing: 6,
              childAspectRatio: 1,
            ),
            itemBuilder: (context, index) {
              final episode = source.episodes[index];
              var label = episode.name.trim();
              final number = RegExp(r'^(?:第)?\s*(\d+)\s*(?:集|话|期)?$')
                  .firstMatch(label);
              if (number != null) label = number.group(1)!;
              if (label.isEmpty) label = '${index + 1}';
              final selected = index == _episodeIndex;
              return InkWell(
                onTap: () => _selectEpisode(index),
                borderRadius: BorderRadius.circular(4),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? const Color(0xFF74788F)
                        : const Color(0xFF111817),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: selected
                          ? const Color(0xFF858AA3)
                          : const Color(0xFF26332F),
                    ),
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildReviewPanel() {
    final distMax = _reviewDist.values.fold<int>(0, (a, b) => a > b ? a : b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // summary
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF151A1D),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFF26332F)),
          ),
          child: Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _reviewAvg > 0 ? _reviewAvg.toStringAsFixed(1) : '0.0',
                    style: const TextStyle(
                      color: Colors.amber,
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      height: 1,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _buildStars(_reviewAvg / 2.0, size: 16),
                  const SizedBox(height: 4),
                  Text(
                    _reviewCount > 0 ? '$_reviewCount 人评分' : '暂无评分',
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  children: [
                    for (final star in [5, 4, 3, 2, 1])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 14,
                              child: Text(
                                '$star',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.star,
                              size: 10,
                              color: Colors.amber,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: LinearProgressIndicator(
                                  value: distMax > 0
                                      ? (_reviewDist[star] ?? 0) / distMax
                                      : 0,
                                  minHeight: 5,
                                  backgroundColor: const Color(0xFF2A3336),
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(
                                        Colors.amber,
                                      ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            SizedBox(
                              width: 20,
                              child: Text(
                                '${_reviewDist[star] ?? 0}',
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // input
        Text(
          '我的评分',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.85),
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: List.generate(5, (i) {
            final starValue = (i + 1) * 2;
            final filled = _myReviewScore >= starValue;
            final half = !filled && _myReviewScore >= starValue - 1;
            return InkWell(
              onTap: () => setState(() => _myReviewScore = starValue),
              onDoubleTap: () => setState(() => _myReviewScore = starValue - 1),
              child: Padding(
                padding: const EdgeInsets.only(right: 2),
                child: Icon(
                  half
                      ? Icons.star_half_rounded
                      : (filled
                            ? Icons.star_rounded
                            : Icons.star_border_rounded),
                  color: Colors.amber,
                  size: 24,
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 40,
                child: TextField(
                  controller: _reviewCtrl,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: '写下你的影评...',
                    hintStyle: const TextStyle(color: Colors.white38),
                    filled: true,
                    fillColor: const Color(0xFF151A1D),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Color(0xFF26332F)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Color(0xFF26332F)),
                    ),
                  ),
                  onSubmitted: (_) => _submitReview(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _reviewSending ? null : _submitReview,
              child: _reviewSending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('发布'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_reviewsLoading)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_reviews.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text(
              '暂无影评，快来写下第一条吧',
              style: TextStyle(color: Colors.white54),
            ),
          )
        else
          ..._reviews.asMap().entries.map((entry) {
            final index = entry.key;
            final item = entry.value;
            final name = (item['user_name'] ?? '匿名用户').toString();
            final score = int.tryParse(item['score']?.toString() ?? '') ?? 0;
            final content = (item['content'] ?? '').toString();
            final time = item['create_time'];
            final timeStr = time is num && time > 0
                ? DateTime.fromMillisecondsSinceEpoch(time.toInt() * 1000)
                      .toString()
                      .substring(0, 16)
                : '';
            final liked = item['liked'] == true;
            final reported = item['reported'] == true;
            final up = int.tryParse(item['up_count']?.toString() ?? '') ?? 0;
            return Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFF26332F))),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      Text(
                        timeStr,
                        style: const TextStyle(
                          color: Colors.white38,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  _buildStars(score / 2.0, size: 12),
                  if (content.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      content,
                      style: const TextStyle(
                        color: Color(0xD9FFFFFF),
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: () => _likeReview(item, index),
                        icon: Icon(
                          liked ? Icons.thumb_up : Icons.thumb_up_alt_outlined,
                          size: 14,
                          color: liked ? Colors.amber : Colors.white54,
                        ),
                        label: Text(
                          '$up',
                          style: TextStyle(
                            color: liked ? Colors.amber : Colors.white54,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => _reportReview(item, index),
                        icon: Icon(
                          reported ? Icons.flag : Icons.flag_outlined,
                          size: 14,
                          color: reported ? Colors.redAccent : Colors.white54,
                        ),
                        label: Text(
                          reported ? '已举报' : '举报',
                          style: TextStyle(
                            color: reported ? Colors.redAccent : Colors.white54,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildStars(double rating, {double size = 14}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final v = rating - i;
        final icon = v >= 1
            ? Icons.star_rounded
            : (v >= 0.5 ? Icons.star_half_rounded : Icons.star_border_rounded);
        return Icon(icon, size: size, color: Colors.amber);
      }),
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
}

class _CircleOverlayButton extends StatefulWidget {
  const _CircleOverlayButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  State<_CircleOverlayButton> createState() => _CircleOverlayButtonState();
}

class _CircleOverlayButtonState extends State<_CircleOverlayButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Tooltip(
        message: widget.tooltip,
        child: Material(
          color: _hover
              ? Colors.black.withValues(alpha: 0.65)
              : Colors.black.withValues(alpha: 0.35),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: widget.onPressed,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(widget.icon, color: Colors.white, size: 22),
            ),
          ),
        ),
      ),
    );
  }
}

class _SpeedButton extends StatelessWidget {
  const _SpeedButton({
    required this.speed,
    required this.label,
    required this.onSelected,
  });

  final double speed;
  final String label;
  final ValueChanged<double> onSelected;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<double>(
      tooltip: '倍速',
      initialValue: speed,
      onSelected: onSelected,
      itemBuilder: (context) => const [
        PopupMenuItem(value: 0.5, child: Text('0.5x')),
        PopupMenuItem(value: 0.75, child: Text('0.75x')),
        PopupMenuItem(value: 1.0, child: Text('1.0x')),
        PopupMenuItem(value: 1.25, child: Text('1.25x')),
        PopupMenuItem(value: 1.5, child: Text('1.5x')),
        PopupMenuItem(value: 2.0, child: Text('2.0x')),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _VolumeHoverControl extends StatefulWidget {
  const _VolumeHoverControl({required this.volume, required this.onChanged});

  final double volume;
  final ValueChanged<double> onChanged;

  @override
  State<_VolumeHoverControl> createState() => _VolumeHoverControlState();
}

class _VolumeHoverControlState extends State<_VolumeHoverControl> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final icon = widget.volume <= 0
        ? Icons.volume_off_rounded
        : (widget.volume < 50
              ? Icons.volume_down_rounded
              : Icons.volume_up_rounded);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: '音量',
            onPressed: () => widget.onChanged(widget.volume > 0 ? 0 : 100),
            icon: Icon(icon, color: Colors.white, size: 22),
            splashRadius: 18,
          ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: _hover ? 96 : 0,
            curve: Curves.easeOut,
            child: ClipRect(
              child: Align(
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  width: 96,
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 5,
                      ),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 10,
                      ),
                      activeTrackColor: Colors.white,
                      inactiveTrackColor: Colors.white24,
                      thumbColor: Colors.white,
                      overlayColor: Colors.white24,
                    ),
                    child: Slider(
                      value: widget.volume.clamp(0, 100),
                      min: 0,
                      max: 100,
                      onChanged: widget.onChanged,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
